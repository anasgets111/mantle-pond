-- Status notifier items along the top of the Settings hub (`settings/Tray.qml`). Left click
-- activates (or opens the menu of a menu-only item) and closes Settings; right click opens the
-- item's DBusMenu as a Pond dropdown under its icon; middle click is the secondary action. Escape
-- steps back one level.
local theme = require("config.theme")
local util = require("lib.util")
local ui_state = require("lib.ui_state")
local dropdown = require("components.dropdown")

local S = theme.settings

-- Tray item id whose menu is open, and the submenu ids walked into, outermost first.
local menu_item = state("pond_tray_menu_item", "")
local menu_path = state("pond_tray_menu_path", {})
-- The clicked icon's centre on the full-screen layer.
local menu_x = state("pond_tray_menu_x", 0)
local menu_open = menu_item:map(function(id)
    return id ~= ""
end)

local function close_menu()
    menu_item:set("")
    menu_path:set({})
end

-- `Tray.qml` `back`: up one level, or close from the top.
local function back()
    local path = { table.unpack(menu_path:get()) }
    if #path == 0 then
        return close_menu()
    end
    path[#path] = nil
    menu_path:set(path)
end

ui_state.settings_showing:on_change(close_menu)
ui_state.settings_pages:on_change(close_menu)

local items = mantle.tray:map(function(tray)
    return util.filter(tray.items, function(item)
        return item.status ~= "passive"
    end)
end, {})

-- Entries at the walked depth.
local entries = computed({ mantle.tray, menu_item, menu_path }, function(tray, id, path)
    local item = tray and util.find(tray.items, function(entry) return entry.id == id end)
    local level = item and item.menu or {}
    for _, sub in ipairs(path) do
        local parent = util.find(level, function(entry) return entry.id == sub end)
        level = parent and parent.children or {}
    end
    return level
end, {})

local options = computed({ entries, menu_path }, function(level, path)
    local out = {}
    if #path > 0 then
        out[1] = { value = "back", label = "Back" }
    end
    for _, entry in ipairs(level) do
        out[#out + 1] = {
            value = tostring(entry.id),
            label = (entry.label or ""):gsub("_(.)", "%1"),
            separator = entry.menu_type == "separator",
            disabled = not entry.enabled,
            checked = entry.toggle_state == 1,
            submenu = #entry.children > 0,
        }
    end
    return out
end, {})

local function open_menu(item, box)
    menu_x:set(box.x + box.width / 2)
    if not item.menu then
        return mantle.tray:context_menu(item.id, 0, 0)
    end
    mantle.tray:menu_will_show(item.id, 0)
    menu_path:set({})
    menu_item:set(item.id)
end

local function choose(option)
    local path = menu_path:get()
    if option.value == "back" then
        return back()
    end
    local id = tonumber(option.value)
    local entry = util.find(entries:get(), function(candidate) return candidate.id == id end)
    if not entry then
        return
    end
    if #entry.children > 0 then
        mantle.tray:menu_will_show(menu_item:get(), entry.id)
        local down = { table.unpack(path) }
        down[#down + 1] = entry.id
        return menu_path:set(down)
    end
    mantle.tray:activate_menu_item(menu_item:get(), entry.id)
    ui_state.active_modal:set("")
end

local function button(item)
    local button_hover = hover("pond_tray_" .. item.id)
    local highlighted = computed({ button_hover, menu_item }, function(hovered, open_id)
        return hovered or open_id == item.id
    end)
    local artwork = item.status == "needs_attention" and (item.attention_icon_name or item.attention_icon_path)
    local name = artwork or item.icon_name or item.icon_path or ""
    local glyph = (item.icon_path and not artwork and not item.icon_name)
        and image { source = item.icon_path, width = S.tray_icon, height = S.tray_icon, fit = "contain" }
        or icon { name = name, size = S.tray_icon }
    glyph.align_h = "center"
    glyph.align_v = "center"
    glyph.opacity = 0.7
    return rect {
        width = S.tray_button,
        height = S.tray_button,
        radius = S.tray_button_radius,
        background = computed({ theme.current, highlighted }, function(palette, on)
            return on and palette.trayHover or theme.with_opacity(palette.trayHover, 0)
        end),
        animate = { background = { duration = theme.modal.hover_duration, easing = "in_out_cubic" } },
        hover = button_hover,
        cursor = "pointer",
        accessible_name = item.tooltip or item.name,
        on_click = function(box, which)
            if which == "right" then
                return open_menu(item, box)
            elseif which == "middle" then
                mantle.tray:secondary_activate(item.id, 0, 0)
            elseif item.item_is_menu then
                return open_menu(item, box)
            else
                mantle.tray:activate(item.id, 0, 0)
            end
            ui_state.active_modal:set("")
        end,
        children = { glyph },
    }
end

local strip = rect {
    align_h = "center",
    margin = { top = S.tray_top },
    padding = S.tray_padding,
    radius = S.tray_radius,
    border_width = 1,
    border_color = theme.color("menuControl"),
    visible = items:map(function(list_items) return #list_items > 0 end),
    children = {
        list {
            direction = "horizontal",
            items = items,
            key = function(item)
                return item.id
            end,
            each = button,
        },
    },
}

return {
    strip = strip,
    menu_open = menu_open,
    back = back,
    menu = dropdown.menu {
        id = "pond_tray_menu",
        options = options,
        current_value = "",
        open = menu_open,
        width = S.tray_menu_width,
        align_v = "start",
        margin = menu_x:map(function(x)
            return { left = x - S.tray_menu_width / 2, top = S.tray_top + S.tray_button + 2 * S.tray_padding + 6 }
        end),
        z = 10,
        accessible_name = "Tray menu",
        on_select = choose,
        on_dismiss = back,
    },
}
