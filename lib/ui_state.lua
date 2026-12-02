-- Shared navigation state: sidebar collapse, stacked drawers, side popups, and modals.
local store = require("lib.store")
local disclosure = require("lib.disclosure")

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

-- Stacked bottom-control drawers: "wifi", "audio", "bluetooth", or "".
M.active_drawer = state("pond_drawer", "")
---@type StateSignal<DrawerEntry[]>
M.drawer_stack = state("pond_drawer_stack", {})

-- Side popups anchored to top sidebar cards: "calendar", "battery", "notifications", or "".
M.active_popup = state("pond_popup", "")
M.popup_anchor = state("pond_popup_anchor", { x = 0, y = 0, width = 156, height = 48 })

-- Centered modals: "launcher", "clipboard", "settings", "wallpaper_picker", or "".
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
    M.active_modal:set(M.active_modal:get() == kind and "" or kind)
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

return M
