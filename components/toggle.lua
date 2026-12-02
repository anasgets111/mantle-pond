-- Pond 54x28 rolling pill toggle (`Toggle.qml`): `#B0FF4F`/`#0C3723` on, `#FB9B89`/`#613129` off.
local theme = require("config.theme")

local seq = 0
local function next_hover(id)
    seq = seq + 1
    return hover("pond_toggle_" .. (id or tostring(seq)))
end

local DURATION = 200

---@class PondToggleOpts
---@field id? string
---@field checked boolean|Signal<boolean>
---@field busy? boolean|Signal<boolean>
---@field disabled? boolean|Signal<boolean>
---@field track_alpha? number Default the palette's `drawerToggleAlpha`; `Toggle.qml`'s own default is 0.06.
---@field on_toggle fun(checked: boolean)
---@field accessible_name? string|Bound
---@field align_h? Align|Bound
---@field align_v? Align|Bound
---@field margin? number|Edges|Bound

local function read_flag(value)
    if type(value) == "userdata" then
        ---@cast value Signal<boolean>
        return value:get() == true
    end
    return value == true
end

---@param opts PondToggleOpts
---@return Node
return function(opts)
    local toggle_hover = next_hover(opts.id)
    local checked = opts.checked
    local busy = opts.busy or false
    local disabled = opts.disabled or false

    local track_bg = computed({
        theme.current,
        toggle_hover,
        disabled,
    }, function(palette, hovered, is_disabled)
        local base_alpha = opts.track_alpha or palette.drawerToggleAlpha or 0.06
        local alpha = base_alpha + ((hovered and not is_disabled) and 0.06 or 0)
        return theme.rgba_hex(1, 1, 1, alpha)
    end)

    local knob_translate = computed({ checked }, function(on)
        return { x = on and 26 or 0, y = 0 }
    end)

    -- ponytail: rotates 0..90 deg across the full 26px travel instead of Pond's delayed roll over
    -- the final `radius * pi / 2` (~19px); upgrade with a multi-stop `keyframes` curve on `rotate`.
    local knob_rotate = computed({ checked }, function(on)
        return on and 90 or 0
    end)

    local knob_bg = computed({ checked }, function(on)
        return on and theme.enabled_mark or theme.disabled_mark
    end)

    local mark_bg = computed({ checked }, function(on)
        return on and theme.enabled_surface or theme.disabled_surface
    end)

    local knob_anim = { duration = DURATION, easing = theme.panel.ease_toggle }

    return rect {
        id = opts.id,
        width = 54,
        height = 28,
        radius = 14,
        align_h = opts.align_h,
        align_v = opts.align_v,
        margin = opts.margin,
        background = track_bg,
        hover = toggle_hover,
        opacity = computed({ disabled }, function(is_disabled)
            return is_disabled and 0.5 or 1
        end),
        cursor = computed({ disabled }, function(is_disabled)
            return is_disabled and "not-allowed" or "pointer"
        end),
        accessible_name = opts.accessible_name or "Toggle",
        animate = {
            background = { duration = theme.panel.control_duration, easing = "out_cubic" },
        },
        on_click = function()
            if read_flag(busy) or read_flag(disabled) then
                return
            end
            opts.on_toggle(not read_flag(checked))
        end,
        children = {
            -- Stationary off-state horizontal slot outline.
            rect {
                width = 13,
                height = 5,
                radius = 2.5,
                align_h = "start",
                align_v = "center",
                margin = { left = 7.5 },
                border_width = 1,
                border_color = theme.toggle_outline,
            },
            -- Stationary on-state vertical slot outline.
            rect {
                width = 5,
                height = 13,
                radius = 2.5,
                align_h = "end",
                align_v = "center",
                margin = { right = 11.5 },
                border_width = 1,
                border_color = theme.toggle_outline,
            },
            -- Rolling knob: translates 26px and rotates 90 deg so the inner dash stands upright.
            rect {
                width = 24,
                height = 24,
                radius = 12,
                align_h = "start",
                align_v = "center",
                margin = { left = 2 },
                translate = knob_translate,
                rotate = knob_rotate,
                background = knob_bg,
                animate = {
                    translate = knob_anim,
                    rotate = knob_anim,
                    background = knob_anim,
                },
                children = {
                    rect {
                        width = 12,
                        height = 4,
                        radius = 2,
                        align_h = "center",
                        align_v = "center",
                        background = mark_bg,
                        animate = { background = knob_anim },
                    },
                },
            },
        },
    }
end
