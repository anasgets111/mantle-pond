-- Notification interaction state shared by sidebar inline preview, history popup, and toasts.
local M = {}

local notifications = require("lib.notifications")
local util = require("lib.util")
local store = require("lib.store")
local disclosure = require("lib.disclosure")
local ui_state = require("lib.ui_state")
local idle = require("lib.idle")

-- The Supervisor is silent until a tier is set.
local SOUNDS = "/usr/share/sounds/freedesktop/stereo/"
mantle.notifications:set_sound("low", SOUNDS .. "message.oga")
mantle.notifications:set_sound("normal", SOUNDS .. "message.oga")
mantle.notifications:set_sound("critical", SOUNDS .. "bell.oga")
-- Discord plays its own message sound; ours on top doubles it.
mantle.notifications:set_app_muted("vesktop", true)

-- Key by id + timestamp so replaced content pops again. Dismiss also removes history.
M.popup_seen = state("notification_popup_seen", {})

function M.mark_popups_seen()
    local seen = {}
    for _, notification in ipairs((mantle.notifications:get() or {}).feed or {}) do
        seen[notifications.notification_key(notification)] = true
    end
    M.popup_seen:set(seen)
end

local function screencast(privacy, wanted)
    -- `~= false`: the store reads nil before its first push, and the default is on.
    return wanted ~= false and privacy ~= nil and #privacy.screencast_users > 0
end

M.sharing = computed({ mantle.privacy, store.notifications_dnd_while_sharing }, screencast, false)

computed({ M.sharing, idle.blanked, mantle.lock }, function(sharing, blanked, lock)
    return sharing or blanked or (lock ~= nil and lock.active)
end, false):on_change(function(quiet)
    mantle.notifications:set_quiet(quiet)
end)

-- Retire the popup while retaining its history entry.
function M.hide_popup(notification)
    M.popup_seen:set(util.with(M.popup_seen:get(), notifications.notification_key(notification), true))
end

-- Opening is the moment to prune: a day-old normal entry is noise by then.
function M.open_history()
    local now = os.time()
    for _, notification in ipairs((mantle.notifications:get() or {}).feed or {}) do
        if notifications.stale(notification, now) then
            mantle.notifications:dismiss(notification.id)
        end
    end
    M.mark_popups_seen()
end

-- Tables keep dynamic group keys and notification IDs from growing the signal registry.
M.expanded_groups = disclosure.state("notification_expanded_groups", {})
M.expanded_messages = disclosure.state("notification_expanded_messages", {})

-- One native field buffer; the ID keeps Send on A from sending B's draft.
local reply_draft_id = state("notification_reply_draft_id", 0)
local reply_draft = state("notification_reply_draft", "")
M.reply_active_id = computed({ reply_draft_id, reply_draft }, function(id, text)
    return text ~= "" and id or 0
end)
M.reply_ready_id = computed({ reply_draft_id, reply_draft }, function(id, text)
    return text:find("%S") and id or 0
end)

local function toggle_key(signal, key)
    signal:set(util.with(signal:get(), key, not signal:get()[key]))
end

-- Prune departed notifications without writing unchanged maps.
local function prune(signal, live)
    local kept, changed = {}, false
    for key, value in pairs(signal:get()) do
        if live[key] then
            kept[key] = value
        else
            changed = true
        end
    end
    if changed then
        signal:set(kept)
    end
end

mantle.notifications:on_change(function(inbox)
    local ids, keys, groups = {}, {}, {}
    for _, notification in ipairs((inbox and inbox.feed) or {}) do
        ids[tostring(notification.id)] = true
        keys[notifications.notification_key(notification)] = true
        groups[notifications.group_key(notification)] = true
    end
    prune(M.expanded_messages, ids)
    prune(M.popup_seen, keys)
    prune(M.expanded_groups, groups)
end)

function M.set_reply_draft(id, text)
    reply_draft_id:set(id)
    reply_draft:set(text or "")
end

function M.clear_reply(id)
    if reply_draft_id:get() == id then
        reply_draft_id:set(0)
        reply_draft:set("")
    end
end

-- Keep keyboard focus while a live notification has a draft, even after the pointer leaves.
M.reply_pending = computed({ M.reply_active_id, mantle.notifications }, function(id, inbox)
    return id ~= 0 and inbox ~= nil and inbox.feed ~= nil
        and util.find(inbox.feed, function(notification) return notification.id == id end) ~= nil
end, false)

-- Blank is a no-op: `reply` removes the notification either way.
function M.send_reply(id)
    if id == 0 or M.reply_ready_id:get() ~= id then
        return
    end
    mantle.notifications:reply(id, reply_draft:get())
    M.clear_reply(id)
end

local function normalize(value)
    return (tostring(value or ""):lower():gsub("%.desktop$", ""):gsub("[^%w]+", ""))
end

-- `NiriMsg.appMatches`: one desktop entry for both, else a normalized id or name match.
local function sender_window(n)
    local wanted = n.desktop_entry or n.app_name
    if wanted == "" then
        return nil
    end
    local apps = mantle.applications:get()
    local target = util.app_entry(apps, wanted)
    return util.find((mantle.windows:get() or {}).windows or {}, function(window)
        local entry = util.app_entry(apps, window.app_id)
        if entry and target then
            return entry.id == target.id
        end
        return window.app_id ~= "" and
            util.find({ window.app_id, entry and entry.id, entry and entry.name }, function(value)
                return normalize(value) == normalize(wanted)
            end) ~= nil
    end)
end

-- A click on any card (`State.qml:252-261`): the default action, else focus the sender's window;
-- either way the notification goes and the centre closes.
function M.activate(n)
    if n.has_default_action then
        mantle.notifications:invoke_action(n.id, "default")
    else
        local window = sender_window(n)
        if window then
            mantle.windows:focus(window.id)
        end
    end
    mantle.notifications:dismiss(n.id)
    if ui_state.active_popup:get() == "notifications" then
        ui_state.close_popup()
    end
end

function M.toggle_group(key)
    toggle_key(M.expanded_groups, key)
end

function M.toggle_message(id)
    toggle_key(M.expanded_messages, tostring(id))
end

-- Pond's one transient: the newest unseen notification younger than its urgency's timeout
-- (`State.qml:122`, not the sender's) that DND or screen sharing does not quiet (critical breaks
-- through), hidden while the center is open. A hovered toast or a reply draft holds the one shown.
-- The expanded sidebar shows it inline; the toast shows it while the sidebar is collapsed.
local TIMEOUT = { low = 3, normal = 8, critical = 15 }
---@type string|false
local shown_key = false
M.transient = computed({ mantle.notifications, M.popup_seen, M.sharing, ui_state.popup_showing("notifications"),
        mantle.clock, hover("pond_toast_stack"), M.reply_pending },
    function(inbox, seen, sharing, center_open, clock, held, replying)
        local quiet = inbox and (inbox.dnd or sharing)
        for _, n in ipairs((not center_open and inbox and inbox.feed) or {}) do
            local key = notifications.notification_key(n)
            local fresh = ((held or replying) and key == shown_key)
                or (clock and clock.time - (n.timestamp or 0) < (TIMEOUT[n.urgency] or 8))
                or (clock == nil and not n.expired)
            if fresh and not seen[key] and not (quiet and n.urgency ~= "critical") then
                shown_key = key
                return n
            end
        end
        shown_key = false
        return false
    end, false)

return M
