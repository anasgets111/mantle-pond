-- Pond text button on the control fill, matched to the settings switcher: Copy/Delete/Wipe in the
-- clipboard, Install/Check in System. An empty label hides it.
local theme = require("config.theme")
local util = require("lib.util")

local S = theme.settings

---@class PondTextButtonOpts
---@field id string
---@field label string|Signal<string>
---@field on_click fun()
---@field tint? Color|Bound Label colour; default the theme text.
---@field height? number Default the switcher's height.

---@param opts PondTextButtonOpts
---@return Node
return function(opts)
    local button_hover = hover("pond_text_button_" .. opts.id)
    return rect {
        height = opts.height or S.switch_height,
        align_v = "center",
        radius = S.switch_radius - S.switch_inset,
        padding = { left = S.switch_padding, right = S.switch_padding },
        visible = util.lift(opts.label, function(shown) return shown ~= "" end),
        background = computed({ theme.current, button_hover }, function(palette, hovered)
            return hovered and palette.controlHover or palette.controlFill
        end),
        animate = { background = { duration = theme.modal.hover_duration, easing = "out_cubic" } },
        hover = button_hover,
        cursor = "pointer",
        accessible_name = opts.label,
        on_click = opts.on_click,
        children = {
            text {
                content = opts.label,
                align_h = "center",
                align_v = "center",
                font_size = theme.font.md,
                foreground = opts.tint or theme.color("text"),
            },
        },
    }
end
