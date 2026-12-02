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

function M.close_drawer()
    if M.active_drawer:get() ~= "" then
        M.active_drawer:set("")
    end
end

---@param kind string
---@param root_page? string
function M.open_drawer(kind, root_page)
    if M.active_drawer:get() == kind then
        return
    end
    disclosure.reset()
    M.active_popup:set("")
    M.active_modal:set("")
    M.drawer_stack:set({ { page = root_page or "drawer", selection = {} } })
    M.active_drawer:set(kind)
end

---@param kind string
---@param root_page? string
function M.toggle_drawer(kind, root_page)
    if M.active_drawer:get() == kind then
        M.close_drawer()
        return
    end
    M.open_drawer(kind, root_page)
end

---@param page string
---@param selection? table
function M.push_drawer_page(page, selection)
    local current = M.drawer_stack:get() or {}
    local next_stack = {}
    for i, entry in ipairs(current) do
        next_stack[i] = entry
    end
    next_stack[#next_stack + 1] = { page = page, selection = selection or {} }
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
    if M.active_popup:get() ~= "" then
        M.active_popup:set("")
    end
end

---@param kind string
---@param rect? Rect
function M.open_popup(kind, rect)
    if M.active_popup:get() == kind then
        if rect then
            M.popup_anchor:set(rect)
        end
        return
    end
    disclosure.reset()
    M.close_drawer()
    M.active_modal:set("")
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

M.any_overlay_open = computed({ M.active_drawer, M.active_popup }, function(drawer, popup)
    return drawer ~= "" or popup ~= ""
end)

function M.dismiss_all()
    M.close_drawer()
    M.close_popup()
    M.active_modal:set("")
end

return M
