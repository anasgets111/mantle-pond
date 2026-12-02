-- Notification interaction state shared by sidebar inline preview, history popup, and toasts.
local M = {}

local notifications = require("lib.notifications")
local util = require("lib.util")
local store = require("lib.store")
local disclosure = require("lib.disclosure")
local ui_state = require("lib.ui_state")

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

-- ponytail: fold `idle.blanked` into quiet gating once Phase 5 wires idle management.
computed({ M.sharing, mantle.lock }, function(sharing, lock)
    return sharing or (lock ~= nil and lock.active)
end, false):on_change(function(quiet)
    mantle.notifications:set_quiet(quiet)
end)

-- Pond's one transient: the newest unseen, unexpired notification that DND or screen sharing does
-- not quiet (critical breaks through), hidden while the center is open. The expanded sidebar shows
-- it inline; the toast shows it while the sidebar is collapsed.
M.transient = computed({ mantle.notifications, M.popup_seen, M.sharing, ui_state.popup_showing("notifications") },
    function(inbox, seen, sharing, center_open)
        if center_open or inbox == nil then
            return false
        end
        local quiet = inbox.dnd or sharing
        for _, n in ipairs(inbox.feed or {}) do
            if not n.expired and not seen[notifications.notification_key(n)] and not (quiet and n.urgency ~= "critical") then
                return n
            end
        end
        return false
    end, false)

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

-- Tables keep dynamic notification IDs from growing the signal registry.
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

function M.toggle_group(key)
    toggle_key(M.expanded_groups, key)
end

function M.toggle_message(id)
    toggle_key(M.expanded_messages, tostring(id))
end

return M
