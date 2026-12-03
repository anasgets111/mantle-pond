-- Shared navigation state: sidebar collapse, stacked drawers, side popups, and modals.
local store = require("lib.store")
local disclosure = require("lib.disclosure")
local theme = require("config.theme")

local M = {}

---@class DrawerEntry
---@field page string
---@field selection table

M.sidebar_expanded = store.sidebar_expanded:map(function(expanded)
    return expanded ~= false
end)

function M.set_sidebar_expanded(expanded)
    store:set("sidebar_expanded", expanded == true)
end

function M.toggle_sidebar()
    store:set("sidebar_expanded", not (store.sidebar_expanded:get() ~= false))
end

action("sidebar.toggle", M.toggle_sidebar)

-- Sidebar collapse phases (`theme.sidebar.collapse`/`expand`). `sidebar_shown` is Pond's
-- `collapseProgress < 0.56`, the view that paints; `sidebar_layout` is the view that takes space, so a
-- card's height follows the swap on collapse and leads it on expand.
local collapse_swapped = delay(M.sidebar_expanded, theme.sidebar.collapse.swap)
local expand_swapped = delay(M.sidebar_expanded, theme.sidebar.expand.swap)
local settled = delay(M.sidebar_expanded, theme.sidebar.collapse.swap + theme.sidebar.collapse.height.duration)
M.sidebar_shown = computed({ M.sidebar_expanded, expand_swapped, collapse_swapped }, function(exp, e, c)
    if exp then
        return e
    end
    return c
end)
M.sidebar_layout = computed({ M.sidebar_expanded, collapse_swapped }, function(exp, c)
    return exp or c
end)
-- Pond's `collapseProgress < 0.5`, for what snaps at the halfway point.
M.sidebar_half = delay(M.sidebar_expanded, theme.sidebar.half_swap)
M.sidebar_width_motion = M.sidebar_expanded:map(function(exp)
    return exp and theme.sidebar.expand.width or theme.sidebar.collapse.width
end)

-- Height entry for a card sized from `sidebar_layout`: the collapse phase while the sidebar moves,
-- `rest` (the card's own tween, or none) once it settles.
function M.sidebar_height_motion(rest)
    return computed({ M.sidebar_expanded, settled }, function(exp, was)
        if exp == was then
            return rest
        end
        return exp and theme.sidebar.expand.height or theme.sidebar.collapse.height
    end)
end

-- Stacked bottom-control drawers: "wifi", "audio", "bluetooth", or "".
M.active_drawer = state("pond_drawer", "")
---@type StateSignal<DrawerEntry[]>
M.drawer_stack = state("pond_drawer_stack", {})

-- Side popups anchored to top sidebar cards: "calendar", "battery", "notifications", "updates", or "".
M.active_popup = state("pond_popup", "")
M.popup_anchor = state("pond_popup_anchor", { x = 0, y = 0, width = 156, height = 48 })

-- Centered modals: "launcher", "clipboard", "settings" (also as "wallpaper_picker" and
-- "idle_settings", the old shell's keybind names, which open Settings on Wallpaper and System), or "".
-- Kept as `"modal"` for `mantle toggle modal <kind>` keybind parity.
M.active_modal = state("modal", "")

-- The drawer whose pages `drawer_stack` holds; whoever seeds the root sets it.
local seeded = ""
local ROOT = { page = "drawer", selection = {} }

function M.close_drawer()
    M.active_drawer:set("")
end

-- Active first: the outgoing drawer's `drawer_stack_for` must not see the new root.
---@param kind string
function M.open_drawer(kind)
    if M.active_drawer:get() == kind then
        return
    end
    M.active_drawer:set(kind)
    seeded = kind
    M.drawer_stack:set({ ROOT })
end

---@param kind string
function M.toggle_drawer(kind)
    if M.active_drawer:get() == kind then
        M.close_drawer()
        return
    end
    M.open_drawer(kind)
end

---@param page string
---@param selection? table
function M.push_drawer_page(page, selection)
    local next_stack = {}
    for i, entry in ipairs(M.drawer_stack:get() or {}) do
        next_stack[i] = entry
    end
    -- Re-pushing the top page replaces its selection: a duplicate would leave an empty back card.
    local top = #next_stack > 0 and next_stack[#next_stack].page == page and #next_stack or #next_stack + 1
    next_stack[top] = { page = page, selection = selection or {} }
    M.drawer_stack:set(next_stack)
end

function M.pop_drawer_page()
    local current = M.drawer_stack:get() or {}
    if #current <= 1 then
        M.close_drawer()
        return
    end
    local next_stack = {}
    for i = 1, #current - 1 do
        next_stack[i] = current[i]
    end
    M.drawer_stack:set(next_stack)
end

---@param kind string
---@return Signal<boolean>
function M.drawer_showing(kind)
    return M.active_drawer:map(function(current)
        return current == kind
    end)
end

function M.close_popup()
    M.active_popup:set("")
end

---@param kind string
---@param rect? Rect
function M.open_popup(kind, rect)
    if rect then
        M.popup_anchor:set(rect)
    end
    M.active_popup:set(kind)
end

---@param kind string
---@param rect? Rect
function M.toggle_popup(kind, rect)
    if M.active_popup:get() == kind then
        M.close_popup()
        return
    end
    M.open_popup(kind, rect)
end

---@param kind string
---@return Signal<boolean>
function M.popup_showing(kind)
    return M.active_popup:map(function(current)
        return current == kind
    end)
end

---@param kind string
---@return Signal<boolean>
function M.modal_showing(kind)
    return M.active_modal:map(function(current)
        return current == kind
    end)
end

---@param kind string
function M.open_modal(kind)
    M.active_modal:set(kind)
end

---@param kind string
function M.close_modal(kind)
    if M.active_modal:get() == kind then
        M.active_modal:set("")
    end
end

---@param kind string
function M.toggle_modal(kind)
    -- Settings under any of its kinds closes from every Settings entry point.
    local open = M.active_modal:get() == kind or (kind == "settings" and M.settings_showing:get())
    M.active_modal:set(open and "" or kind)
end

-- Closing includes Escape, scrim click, `mantle toggle`, and replacement by another modal.
---@param kind string
---@param fn fun()
function M.on_modal_close(kind, fn)
    M.active_modal:on_change(function(_, before)
        if before == kind then
            fn()
        end
    end)
end

M.active_modal:on_change(function(kind)
    if kind ~= "" then
        M.close_drawer()
        M.close_popup()
    end
end)

-- Opening runs here too, so `mantle set pond_drawer <kind>` / `pond_popup <kind>` behave like a click.
M.active_drawer:on_change(function(kind)
    if kind == "" then
        seeded = ""
        return
    end
    disclosure.reset()
    M.close_popup()
    M.active_modal:set("")
    if seeded ~= kind then
        seeded = kind
        M.drawer_stack:set({ ROOT })
    end
end)

M.active_popup:on_change(function(kind)
    if kind ~= "" then
        disclosure.reset()
        M.close_drawer()
        M.active_modal:set("")
    end
end)

-- Returns a held stack signal scoped to one drawer so switching drawers keeps the outgoing
-- drawer's last page intact through its exit tween.
---@param kind string
---@return Signal<DrawerEntry[]>
function M.drawer_stack_for(kind)
    local last = { ROOT }
    return computed({ M.active_drawer, M.drawer_stack }, function(active, stack)
        if active == kind and type(stack) == "table" and #stack > 0 then
            last = stack
        end
        return last
    end, last)
end

-- Reactive selection for a named page in one drawer's stack (keeps cached CardStack pages live).
---@param kind string
---@param page_name string
---@return Signal<table?>
function M.drawer_selection(kind, page_name)
    local last = {}
    return computed({ M.active_drawer, M.drawer_stack }, function(active, stack)
        if active == kind and type(stack) == "table" then
            for i = #stack, 1, -1 do
                if stack[i].page == page_name then
                    last = stack[i].selection or {}
                    return last
                end
            end
        end
        return last
    end, last)
end

-- Settings pages above the hub, last on top; each settings kind opens on its own root.
local SETTINGS_ROOTS = { settings = {}, wallpaper_picker = { "appearance", "wallpaper" }, idle_settings = { "system" } }
---@type StateSignal<string[]>
M.settings_pages = state("pond_settings_pages", {})
M.settings_showing = M.active_modal:map(function(kind)
    return SETTINGS_ROOTS[kind] ~= nil
end)

-- A page `open_settings` asked for, seeded once the modal change's handler runs.
local pending_page = nil

M.active_modal:on_change(function(kind)
    local root = SETTINGS_ROOTS[kind]
    if root then
        M.settings_pages:set(pending_page and { pending_page } or { table.unpack(root) })
    end
    pending_page = nil
end)

-- Settings on one page over the hub, whichever Settings kind is showing.
---@param page? string
function M.open_settings(page)
    if SETTINGS_ROOTS[M.active_modal:get()] then
        return M.settings_pages:set({ page })
    end
    pending_page = page
    M.active_modal:set("settings")
end

---@param page string
function M.push_settings_page(page)
    local pages = { table.unpack(M.settings_pages:get()) }
    pages[#pages + 1] = page
    M.settings_pages:set(pages)
end

-- Back one page; from the hub, close.
function M.pop_settings_page()
    local pages = { table.unpack(M.settings_pages:get()) }
    if #pages == 0 then
        return M.active_modal:set("")
    end
    pages[#pages] = nil
    M.settings_pages:set(pages)
end

function M.dismiss_all()
    M.close_drawer()
    M.close_popup()
    M.active_modal:set("")
end

action("drawer.wifi", function() M.toggle_drawer("wifi") end)
action("drawer.audio", function() M.toggle_drawer("audio") end)
action("drawer.bluetooth", function() M.toggle_drawer("bluetooth") end)
action("drawer.pop", M.pop_drawer_page)
action("drawer.close", M.close_drawer)

action("popup.calendar", function() M.toggle_popup("calendar") end)
action("popup.battery", function() M.toggle_popup("battery") end)
action("popup.notifications", function() M.toggle_popup("notifications") end)
action("popup.close", M.close_popup)
action("overlay.dismiss", M.dismiss_all)

action("modal.launcher", function() M.toggle_modal("launcher") end)
action("modal.clipboard", function() M.toggle_modal("clipboard") end)
action("modal.settings", function() M.toggle_modal("settings") end)
action("modal.close", function() M.active_modal:set("") end)
action("manual.open", function() M.open_settings("manual") end)
-- Pond's `settings open <page>`: no page is the hub. ponytail: an unknown page shows the last one
-- (`settings/init.lua` holds the page set); Pond ignores it.
action("settings.open", function(page)
    M.open_settings(page ~= "" and page or nil)
end)

return M
