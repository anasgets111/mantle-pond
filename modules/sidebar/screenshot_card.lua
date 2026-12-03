-- Pond bottom-stack screenshot thumbnail card (`screenshot/Preview.qml`).
-- Left-click copies to clipboard (`wl-copy`); right-click edits in `satty`; hover reveals copy/dismiss buttons.
local theme = require("config.theme")
local icons = require("config.icons")
local ui_state = require("lib.ui_state")
local screenshot = require("lib.screenshot")
local displays = require("lib.displays")
local util = require("lib.util")

local function action_circle(opts)
    local btn_hover = hover(opts.hover_id)
    local pressed = state(opts.hover_id .. "_pressed", false)
    local visible = computed({ opts.card_hover, opts.expanded }, function(hovered, exp)
        return hovered and exp
    end)

    return rect {
        width = 30,
        height = 30,
        radius = 15,
        align_h = opts.align_h,
        align_v = "start",
        margin = opts.margin,
        z = 4,
        background = theme.screenshot_action_bg,
        opacity = visible:map(function(show)
            return show and 1 or 0
        end),
        scale = computed({ pressed, btn_hover }, function(down, hovered)
            return down and 0.94 or hovered and (34 / 30) or 1
        end),
        hittable = visible,
        hover = btn_hover,
        accessible_name = opts.label,
        on_click = opts.on_click,
        -- Press feedback only; the click still fires after "end" (`Preview.qml:105`).
        on_drag = function(_, _, phase)
            pressed:set(phase ~= "end")
        end,
        animate = {
            opacity = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
            scale = { duration = 90, easing = "out_cubic" },
        },
        children = {
            image {
                source = opts.icon,
                width = 14,
                height = 14,
                fit = "contain",
                align_h = "center",
                align_v = "center",
            },
        },
    }
end

---@param output string
---@return Node
return function(output)
    local expanded = ui_state.sidebar_half -- Preview.qml `collapsed` flips at progress 0.5
    local card_hover = hover("pond_screenshot_" .. output)

    -- On the sidebar of the captured output, else the first one (`Displays.sidebarFor`).
    local has_shot = computed({ screenshot.path, screenshot.output, displays.sidebars },
        function(path, shot_out, sidebars)
            if path == nil or path == "" then
                return false
            end
            local own = util.find(sidebars, function(name) return name == shot_out end)
            return shot_out == nil or shot_out == "" or (own or sidebars[1]) == output
        end)

    local card_width = ui_state.sidebar_expanded:map(function(exp)
        return exp and theme.sidebar.expanded_width or theme.sidebar.collapsed_width
    end)
    local card_height = expanded:map(function(exp)
        return exp and 112 or theme.sidebar.collapsed_width
    end)

    local show_copied_pill = computed({ screenshot.copied, expanded }, function(copied, exp)
        return copied and exp
    end)

    return rect {
        id = "pond_screenshot_host_" .. output,
        visible = has_shot,
        width = card_width,
        height = card_height,
        radius = 12,
        clip = "none",
        hover = card_hover,
        shadows = theme.screenshot_shadows,
        animate = {
            width = ui_state.sidebar_width_motion,
        },
        children = {
            -- Thumbnail frame (`radius = 12`, `1px` translucent border + hover scrim).
            rect {
                width = "fill",
                height = "fill",
                radius = 12,
                clip = "rounded",
                background = theme.screenshot_bg,
                border_width = 1,
                border_color = theme.screenshot_border,
                accessible_name = "Recent screenshot (click to copy, right-click to edit)",
                on_click = function(_, button)
                    if button == "right" then
                        screenshot.edit()
                    elseif button == "middle" then
                        screenshot.dismiss()
                    else
                        screenshot.copy()
                    end
                end,
                children = {
                    image {
                        id = "pond_screenshot_thumb_" .. output,
                        source = screenshot.path,
                        width = "fill",
                        height = "fill",
                        radius = 12,
                        fit = "cover",
                        async = true,
                        retain = true,
                    },
                    rect {
                        width = "fill",
                        height = "fill",
                        hittable = false,
                        background = card_hover:map(function(hovered)
                            return hovered and theme.screenshot_scrim_hover or theme.screenshot_scrim_rest
                        end),
                        animate = {
                            background = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
                        },
                    },
                },
            },
            action_circle {
                hover_id = "pond_shot_dismiss_" .. output,
                card_hover = card_hover,
                expanded = expanded,
                align_h = "start",
                margin = { left = 8, top = 8 },
                label = "Dismiss screenshot",
                icon = icons.asset.screenshot_close,
                on_click = screenshot.dismiss,
            },
            action_circle {
                hover_id = "pond_shot_copy_" .. output,
                card_hover = card_hover,
                expanded = expanded,
                align_h = "end",
                margin = { right = 8, top = 8 },
                label = "Copy screenshot",
                icon = icons.asset.screenshot_copy,
                on_click = screenshot.copy,
            },
            -- Floating `"Copy’d"` confirmation pill (`Preview.qml:142-156`).
            rect {
                width = 60,
                height = 25,
                radius = 13,
                align_h = "center",
                align_v = "start",
                margin = { top = -13 },
                z = 6,
                hittable = false,
                visible = show_copied_pill,
                background = theme.color("accent"),
                children = {
                    text {
                        content = "Copy’d",
                        font = theme.font.body,
                        font_size = theme.font.md,
                        font_weight = 500,
                        foreground = theme.screenshot_pill_fg,
                        align_h = "center",
                        align_v = "center",
                    },
                },
            },
        },
    }
end
