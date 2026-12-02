-- Pond option switcher (`settings/Switcher.qml`): a segmented radio; the chosen segment fills.
local theme = require("config.theme")
local util = require("lib.util")

local S = theme.settings

---@class PondSwitcherOption
---@field key string
---@field label string

---@class PondSwitcherOpts
---@field id string
---@field options PondSwitcherOption[]|Signal<PondSwitcherOption[]> A signal rebuilds the segments.
---@field value string|Signal<string>
---@field on_select fun(key: string)
---@field framed? boolean Default `true`: outlined; `false` sits on a row with a control fill.
---@field align_v? Align

---@param opts PondSwitcherOpts
---@return Node
return function(opts)
    local framed = opts.framed ~= false
    local inset = framed and S.switch_inset or 0
    local outer = S.switch_radius - inset

    local function segments(options)
        local out = {}
        for index, option in ipairs(options or {}) do
            local segment_hover = hover("pond_switch_" .. opts.id .. "_" .. option.key)
            local chosen = util.lift(opts.value, function(value)
                return value == option.key
            end)
            local first, last = index == 1, index == #options
            out[index] = rect {
                height = S.switch_height,
                padding = { left = S.switch_padding, right = S.switch_padding },
                radius = {
                    top_left = first and outer or 2,
                    bottom_left = first and outer or 2,
                    top_right = last and outer or 2,
                    bottom_right = last and outer or 2,
                },
                background = computed({ theme.current, chosen, segment_hover }, function(palette, on, hovered)
                    return on and palette.controlHover or hovered and palette.rowHover or theme.transparent
                end),
                animate = { background = { duration = theme.modal.hover_duration, easing = "in_out_cubic" } },
                hover = segment_hover,
                cursor = "pointer",
                accessible_name = option.label,
                on_click = function()
                    opts.on_select(option.key)
                end,
                children = {
                    text {
                        content = option.label,
                        align_h = "center",
                        align_v = "center",
                        font_size = theme.font.md,
                        foreground = theme.color("text"),
                        opacity = computed({ segment_hover, chosen }, function(hovered, on)
                            return (hovered or on) and 1 or 0.7
                        end),
                    },
                },
            }
        end
        return out
    end

    return row {
        align_v = opts.align_v,
        padding = inset,
        radius = S.switch_radius,
        background = framed and theme.transparent or theme.color("controlFill"),
        border_width = framed and 1 or 0,
        border_color = theme.color("outline"),
        children = util.lift(opts.options, segments),
    }
end
