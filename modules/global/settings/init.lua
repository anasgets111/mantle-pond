-- Settings hub (`settings/Window.qml`): the tray strip over four 264 px category cards; a card opens
-- its page as a Pond modal whose corner X steps back. `ui_state.settings_pages` is the back stack,
-- and Escape pops it like the X. Bluetooth opens the sidebar drawer, as in Pond.
--
-- ponytail: no session column (lock, sleep, restart, power off) or battery profile selector beside
-- the cards; the sidebar's own controls cover those.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local ui_state = require("lib.ui_state")
local modal = require("components.modal")
local appearance = require("modules.global.settings.appearance")
local system = require("modules.global.settings.system")
local information = require("modules.global.settings.information")
local tray = require("modules.global.settings.tray")

local S = theme.settings

local PAGES = {
    appearance = appearance,
    system = system,
    keybinds = system.keybinds,
    information = information,
}

local CATEGORIES = {
    { label = "Appearance",  icon = icons.asset.settings_appearance,  page = "appearance" },
    { label = "Bluetooth",   icon = icons.asset.settings_bluetooth,   icon_width = 30,     box_width = 30 },
    { label = "System",      icon = icons.asset.settings_system,      page = "system",     icon_width = 42, icon_height = 36 },
    { label = "Information", icon = icons.asset.settings_information, page = "information" },
}

-- Gradients snap (`animation.md`), so the rest and hover looks cross-fade as two layers over
-- 250 ms (`CategoryButton.qml`). Pond's `PanelBorder`: translucent themes only, fading downwards.
local FADE = { duration = theme.modal.category_hover_duration, easing = "in_out_cubic" }
local hover_fill = theme.current:map(function(palette)
    return palette.menuCardHoverGradient or palette.menuCardHover
end)
local function layer(fill, border, opacity)
    return rect {
        width = "fill",
        height = "fill",
        radius = theme.modal.category_radius,
        background = fill,
        border_width = theme.translucent:map(function(on) return on and 1 or 0 end),
        border_color = border,
        opacity = opacity,
        animate = { opacity = FADE },
        hittable = false,
    }
end

local function category(entry)
    local card_hover = hover("pond_settings_" .. entry.label)
    return rect {
        width = S.category,
        height = S.category,
        radius = theme.modal.category_radius,
        clip = "rounded",
        compositor_blur = theme.translucent,
        hover = card_hover,
        cursor = "pointer",
        accessible_name = entry.label,
        on_click = function()
            if entry.page then
                ui_state.push_settings_page(entry.page)
            else
                ui_state.open_drawer("bluetooth")
            end
        end,
        children = {
            layer(theme.color("menuCard"), theme.panel_border("menuCardBorder"), util.choose(card_hover, 0, 1)),
            layer(hover_fill, theme.panel_border("menuCardHoverBorder"), util.choose(card_hover, 1, 0)),
            rect {
                width = entry.box_width or S.category_icon,
                height = S.category_icon,
                margin = { left = S.inset, top = S.inset },
                children = {
                    image {
                        source = entry.icon,
                        width = entry.icon_width or S.category_icon,
                        height = entry.icon_height or S.category_icon,
                        fit = "contain",
                        align_h = "center",
                        align_v = "center",
                    },
                },
            },
            text {
                content = entry.label,
                align_v = "end",
                margin = { left = S.inset, bottom = S.inset - 4 },
                font = theme.font.title,
                font_size = theme.modal.title_size,
                letter_spacing = theme.modal.title_letter_spacing,
                foreground = theme.color("text"),
            },
        },
    }
end

local cells = {}
for index, entry in ipairs(CATEGORIES) do
    cells[index] = category(entry)
end

local function back()
    ui_state.pop_settings_page()
end

local hub = column {
    spacing = S.category_gap,
    children = {
        row { spacing = S.category_gap, children = { cells[1], cells[2] } },
        row { spacing = S.category_gap, children = { cells[3], cells[4] } },
    },
}

-- Pages are built once; the top of the stack picks which one shows.
local page_nodes = {}
local page_scrolls = {}
for name, page in pairs(PAGES) do
    page_nodes[name] = modal.card {
        id = "pond_settings_" .. name,
        title = page.title,
        max_height = S.page_max,
        close_label = "Back",
        on_close = back,
        shadow = false,
        body_top = page.body_top,
        body = page.body,
    }
    page_scrolls[#page_scrolls + 1] = page.scroll
end

local settings = modal {
    kind = "settings",
    showing = ui_state.settings_showing,
    reset_on_close = page_scrolls,
    -- The tray strip hangs from the screen top over the hub only (`Tray.qml` `cardsOpen`).
    overlay = rect {
        width = "fill",
        height = "fill",
        children = ui_state.settings_pages:map(function(pages)
            return page_nodes[pages[#pages]] and {} or { tray.strip, tray.menu }
        end),
    },
    card = rect {
        children = ui_state.settings_pages:map(function(pages)
            return { page_nodes[pages[#pages]] or hub }
        end),
    },
}
-- A click in the tray menu leaves no field to take Escape: close the menu before stepping back.
settings.on_escape = function()
    if tray.menu_open:get() then
        return tray.close_menu()
    end
    back()
end

return settings
