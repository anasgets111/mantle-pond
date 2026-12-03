-- Collapsible left sidebar panel (`Sidebar.qml`):
-- Anchored left/top/bottom, `exclusive_zone` tracks expanded (166px) vs collapsed (58px) width plus `window_gap`,
-- automatic click-through gap between top and bottom stacks, and `compositor_blur` on translucent cards.
local theme = require("config.theme")
local ui_state = require("lib.ui_state")
local minimap = require("lib.minimap")
local displays = require("lib.displays")

local clock_card = require("modules.sidebar.clock_card")
local minimap_card = require("modules.sidebar.minimap_card")
local media_card = require("modules.sidebar.media_card")
local notifications_card = require("modules.sidebar.notifications_card")
local status_strip = require("modules.sidebar.status_strip")
local screenshot_card = require("modules.sidebar.screenshot_card")
local bottom_controls = require("modules.sidebar.bottom_controls")
local feedback = require("modules.osd.feedback")

-- Constant surface width keeps compositor resizes out of collapse transitions; transparent regions
-- outside cards remain click-through automatically. Extra right fade width gives room for floating
-- inline close buttons and shadow bleed.
local SURFACE_WIDTH = theme.sidebar.outer_margin + theme.sidebar.expanded_width + theme.sidebar.fade_width

local exclusive_zone = ui_state.sidebar_expanded:map(function(expanded)
    return theme.sidebar.outer_margin
        + theme.sidebar.window_gap
        + (expanded and theme.sidebar.expanded_width or theme.sidebar.collapsed_width)
end)

local keyboard_mode = minimap.is_dragging:map(function(dragging)
    return dragging and "exclusive" or "none"
end)

-- Only on the chosen outputs (`shell.qml:102`): hidden, a panel reserves no zone.
return displays.each_output(function(name)
    return panel {
        id = name and "pond_sidebar_" .. name or "pond_sidebar",
        namespace = "mantle-pond-sidebar",
        layer = "top",
        output = name or "all",
        visible = name and displays.has_sidebar(name) or true,
        anchor = { left = true, top = true, bottom = true },
        width = SURFACE_WIDTH,
        exclusive_zone = exclusive_zone,
        keyboard_interactivity = keyboard_mode,
        on_escape = minimap.cancel_drag,
        child = function(output)
            return rect {
                width = "fill",
                height = "fill",
                clip = "none",
                children = {
                    column {
                        width = "fill",
                        height = "fill",
                        padding = { top = theme.sidebar.outer_margin, bottom = theme.sidebar.outer_margin },
                        children = {
                            -- Top card stack.
                            column {
                                width = "fill",
                                spacing = theme.sidebar.card_gap,
                                -- The collapsed minimap fits between the stacks (`minimap_card.lua`).
                                geometry = geometry("pond_sidebar_top_" .. output),
                                children = {
                                    clock_card(output),
                                    minimap_card.card(output),
                                    media_card(output),
                                    notifications_card(output),
                                    status_strip(output),
                                    feedback.keyboard_inline(output),
                                },
                            },
                            -- Unpainted spacer: claims no input region, keeping desktop click-through.
                            rect { height = "fill" },
                            -- Bottom card stack.
                            column {
                                width = "fill",
                                margin = { left = theme.sidebar.outer_margin },
                                spacing = theme.sidebar.card_gap,
                                geometry = geometry("pond_sidebar_bottom_" .. output),
                                children = {
                                    screenshot_card(output),
                                    feedback.brightness_inline(output),
                                    bottom_controls(output),
                                },
                            },
                        },
                    },
                    minimap_card.drag_ghost(output),
                },
            }
        end,
    }
end)
