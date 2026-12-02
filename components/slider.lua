-- Pond pill slider (`Slider.qml`) with proven pending-hold drag, wheel, and keyboard stepping.
-- Variants: `"drawer"` (default, `drawerSliderTrack`) and `"sidebar"` (`sidebarSliderTrack`).
local theme = require("config.theme")
local icons = require("config.icons")

---@class PondSliderOpts
---@field name string Unique state/geometry/hover key.
---@field signal Signal<any>|Capability<any> Source signal or capability.
---@field read fun(payload: any): number? Value in `[0, max]`; `nil` ignores input.
---@field on_commit fun(value: number) Called on drag release, wheel step, or key step.
---@field max? number Default `1`.
---@field steps? number Quantize steps across `[0, max]`; `0` is continuous. Default `100` (1% steps).
---@field muted? boolean|Signal<boolean> Shows muted hollow track + mute icon inside handle.
---@field show_inline_value? boolean Show integer value inside resting handle (default `true`).
---@field variant? "drawer"|"sidebar" Track colour preset (default `"drawer"`).
---@field track_color? Color|Bound Explicit track colour override.
---@field width? Length|Bound Default `"fill"`.
---@field align_h? Align|Bound
---@field align_v? Align|Bound
---@field visible? boolean|Bound
---@field opacity? number|Bound
---@field hover? Signal<boolean>
---@field dragging? StateSignal<boolean>
---@field on_hover? fun(hovered: boolean)
---@field accessible_name? string

local function clamp(value, max)
    return math.max(0, math.min(max, value))
end

local function quantize(value, steps, max)
    if steps <= 0 then
        return clamp(value, max)
    end
    return clamp(math.floor(value / max * steps + 0.5) * max / steps, max)
end

local function value_of(read, payload, max)
    local ok, value = pcall(read, payload)
    if payload ~= nil and ok and type(value) == "number" then
        return clamp(value, max)
    end
end

local KEY_STEPS = { Left = -1, Down = -1, Right = 1, Up = 1 }

-- Per name for wheel remainder and the hold timer; one shared `on_change` per signal so dynamic
-- names (ephemeral PipeWire stream ids) never add permanent capability handlers.
local per_name = {}
local by_signal = setmetatable({}, { __mode = "k" })

local function clear_hold(entry, active, name, pending)
    if entry.timer then
        entry.timer:cancel()
        entry.timer = nil
    end
    if active then
        active[name] = nil
    end
    pending:set(-1)
end

local function signal_active(signal)
    local active = by_signal[signal]
    if active then
        return active
    end
    active = {}
    by_signal[signal] = active
    signal:on_change(function(current, previous)
        for name, held_item in pairs(active) do
            local held = held_item.pending:get()
            if held < 0 then
                active[name] = nil
            elseif not held_item.dragging:get() then
                -- Landed, or another writer moved away from `held`; our own writes move toward it.
                local now = value_of(held_item.read, current, held_item.max)
                local before = value_of(held_item.read, previous, held_item.max)
                if now ~= nil and before ~= nil then
                    local off = math.abs(now - held)
                    local was = math.abs(before - held)
                    if off <= held_item.tolerance or off > was + held_item.tolerance then
                        clear_hold(held_item.entry, active, name, held_item.pending)
                    end
                end
            end
        end
    end)
    return active
end

---@param opts PondSliderOpts
---@return Node
return function(opts)
    local pending = state(opts.name .. "_pending", -1)
    local dragging = opts.dragging or state(opts.name .. "_dragging", false)
    local slider_hover = opts.hover or hover(opts.name .. "_hover")
    local slider_pointer = pointer(opts.name .. "_pointer")
    local track_geo = geometry(opts.name .. "_geo")

    local max = opts.max or 1
    local steps = opts.steps ~= nil and opts.steps or 100
    local tolerance = (steps > 0 and 0.5 / steps or 0.005) * max
    local active = opts.signal.on_change and signal_active(opts.signal) or nil
    local muted = opts.muted or false
    local show_inline = opts.show_inline_value ~= false

    local entry = per_name[opts.name]
    if not entry then
        entry = { rest = 0 }
        per_name[opts.name] = entry
    end

    local function hold(value)
        if not active then
            clear_hold(entry, nil, opts.name, pending)
            return
        end
        pending:set(value)
        active[opts.name] = {
            entry = entry,
            pending = pending,
            dragging = dragging,
            read = opts.read,
            max = max,
            tolerance = tolerance,
        }
        if entry.timer then
            entry.timer:cancel()
        end
        entry.timer = timer(1000, function()
            entry.timer = nil
            if not dragging:get() then
                clear_hold(entry, active, opts.name, pending)
            end
        end)
    end

    local function step(whole)
        local current = value_of(opts.read, opts.signal:get(), max)
        if whole == 0 or current == nil then
            return
        end
        local held = pending:get()
        current = held >= 0 and held or current
        local next_value = quantize(quantize(current, steps, max) + whole * max / steps, steps, max)
        hold(next_value)
        opts.on_commit(next_value)
    end

    local current_val = computed({ opts.signal, pending }, function(payload, held)
        if held >= 0 then
            return held
        end
        return value_of(opts.read, payload, max) or 0
    end, 0)

    local fallback_width = type(opts.width) == "number" and opts.width or theme.panel.field_width
    local track_key = opts.variant == "sidebar" and "sidebarSliderTrack" or "drawerSliderTrack"
    local track_token = opts.track_color or theme.color(track_key)
    local is_muted_sig = computed({ muted }, function(is_muted)
        return is_muted == true
    end)

    -- The handle centre travels the track's 1 px padding, overhanging both ends (`Slider.qml:18,26`).
    local function center_x_of(val, geo)
        local width = (geo and geo.width and geo.width > 0) and geo.width or fallback_width
        local frac = max > 0 and clamp(val / max, 1) or 0
        return 1 + frac * math.max(0, width - 2), frac
    end

    -- Within 13 px of the handle centre and on its rows, not anywhere on the track (`Slider.qml:27-29`).
    local handle_hover = computed({ slider_pointer, current_val, track_geo }, function(at, val, geo)
        return at ~= nil and math.abs(at.x - center_x_of(val, geo)) <= 13 and at.y >= 3 and at.y <= 31
    end)

    local handle_size = dragging:map(function(is_dragging)
        return is_dragging and 20 or 26
    end)

    -- Fixed 26x26 box so shrinking the inner circle from 26px to 20px stays centred with no jump.
    local handle_translate = computed({ current_val, track_geo }, function(val, geo)
        local cx = center_x_of(val, geo)
        return { x = cx - 13, y = 5 }
    end)

    local fill_width = computed({ current_val, track_geo, muted }, function(val, geo, is_muted)
        local cx, frac = center_x_of(val, geo)
        if frac <= 0 then
            return 0
        end
        local start_x = is_muted and 5 or 1
        return math.max(0, cx - start_x)
    end)

    local bubble_translate = computed({ current_val, track_geo }, function(val, geo)
        local cx = center_x_of(val, geo)
        return { x = cx - 13, y = -19 }
    end)

    -- ponytail: formats `val / max` as 0..100%; breaks when `max > 1` expects raw units (e.g. 150%
    -- audio overdrive). Upgrade: accept an optional `format` callback.
    local value_text = current_val:map(function(val)
        return tostring(math.floor((max > 0 and val / max or 0) * 100 + 0.5))
    end)

    local bubble_opacity = computed({ handle_hover, dragging }, function(hovered, is_dragging)
        return (hovered or is_dragging) and 1 or 0
    end)

    local inline_visible = computed({ muted, handle_hover, dragging }, function(is_muted, hovered, is_dragging)
        return show_inline and not is_muted and not hovered and not is_dragging
    end)

    local ctrl_anim = { duration = theme.panel.control_duration, easing = "out_cubic" }
    local mask_id = opts.name .. "_cutout"

    return rect {
        id = opts.name,
        width = opts.width or "fill",
        height = 32,
        align_h = opts.align_h,
        align_v = opts.align_v,
        visible = opts.visible,
        opacity = opts.opacity,
        clip = "none",
        hover = slider_hover,
        pointer = slider_pointer,
        on_hover = opts.on_hover,
        geometry = track_geo,
        cursor = dragging:map(function(is_dragging)
            return is_dragging and "grabbing" or "pointer"
        end),
        accessible_name = opts.accessible_name,
        on_drag = function(box, pointer, phase)
            if value_of(opts.read, opts.signal:get(), max) == nil then
                dragging:set(false)
                pending:set(-1)
                return
            end
            local usable = math.max(1, box.width - 2)
            local value = quantize((pointer.x - 1) / usable * max, steps, max)
            if phase ~= "end" then
                dragging:set(true)
                pending:set(value)
                return
            end
            dragging:set(false)
            hold(value)
            opts.on_commit(value)
        end,
        on_wheel = function(_, notches)
            if steps <= 0 or value_of(opts.read, opts.signal:get(), max) == nil then
                return
            end
            local total = (entry.rest * notches < 0 and 0 or entry.rest) + notches
            local whole = math.modf(total + (total < 0 and -1e-4 or 1e-4))
            entry.rest = total - whole
            step(whole)
        end,
        on_key = opts.accessible_name and function(key)
            local direction = KEY_STEPS[key.name]
            if direction == nil or steps <= 0 then
                return false
            end
            step(direction)
            return true
        end or nil,
        children = {
            -- Track + active fill layer; inverted handle cutout mask removes the track behind the
            -- translucent muted thumb (`Slider.qml:36-79`).
            rect {
                width = "fill",
                height = 32,
                hittable = false,
                mask = is_muted_sig:map(function(is_muted)
                    return is_muted and { node = mask_id, invert = true } or nil
                end),
                children = {
                    -- Track pill (`y = 12`, `height = 12`, `radius = 6`).
                    rect {
                        width = "fill",
                        height = 12,
                        radius = 6,
                        margin = { top = 12 },
                        background = computed({ is_muted_sig, track_token }, function(is_muted, color)
                            return is_muted and theme.transparent or color
                        end),
                        border_width = is_muted_sig:map(function(is_muted)
                            return is_muted and 1 or 0
                        end),
                        border_color = theme.slider_muted_track,
                    },
                    -- Active fill pill.
                    rect {
                        width = fill_width,
                        height = is_muted_sig:map(function(is_muted)
                            return is_muted and 2 or 10
                        end),
                        radius = is_muted_sig:map(function(is_muted)
                            return is_muted and 1 or 5
                        end),
                        margin = is_muted_sig:map(function(is_muted)
                            return { left = is_muted and 5 or 1, top = is_muted and 17 or 13 }
                        end),
                        background = computed({ is_muted_sig, theme.current }, function(is_muted, palette)
                            return is_muted and theme.slider_muted_track or palette.sliderFill
                        end),
                    },
                    -- Inverted mask shape matching the animated thumb circle.
                    rect {
                        id = mask_id,
                        visible = is_muted_sig,
                        width = 26,
                        height = 26,
                        translate = handle_translate,
                        children = {
                            rect {
                                width = handle_size,
                                height = handle_size,
                                radius = 999,
                                align_h = "center",
                                align_v = "center",
                                background = theme.mask_solid,
                                animate = {
                                    width = ctrl_anim,
                                    height = ctrl_anim,
                                },
                            },
                        },
                    },
                },
            },
            -- Fixed 26x26 thumb slot with animated 26px/20px circle centred inside.
            rect {
                width = 26,
                height = 26,
                translate = handle_translate,
                hittable = false,
                children = {
                    rect {
                        width = handle_size,
                        height = handle_size,
                        radius = 999,
                        align_h = "center",
                        align_v = "center",
                        background = computed({ dragging, is_muted_sig, theme.current },
                            function(is_dragging, is_muted, palette)
                                if is_dragging then
                                    return palette.accent
                                end
                                return is_muted and theme.slider_muted_handle or palette.sliderFill
                            end),
                        border_width = 1,
                        border_color = computed({ handle_hover, dragging, is_muted_sig, theme.current },
                            function(hovered, is_dragging, is_muted, palette)
                                if hovered and not is_dragging then
                                    return palette.accent
                                end
                                return is_muted and theme.slider_muted_border or palette.border
                            end),
                        animate = {
                            width = ctrl_anim,
                            height = ctrl_anim,
                        },
                        children = {
                            text {
                                content = value_text,
                                visible = inline_visible,
                                font = theme.font.body,
                                font_size = theme.font.md,
                                font_weight = 500,
                                foreground = theme.color("surface"),
                                align_h = "center",
                                align_v = "center",
                                translate = { x = 0, y = 1 },
                            },
                            image {
                                source = icons.asset.volume_mute,
                                visible = is_muted_sig,
                                width = 16,
                                height = 16,
                                fit = "contain",
                                align_h = "center",
                                align_v = "center",
                            },
                        },
                    },
                },
            },
            -- Floating hover/drag value bubble above handle.
            rect {
                width = 26,
                height = 22,
                radius = 4,
                z = 3,
                hittable = false,
                translate = bubble_translate,
                opacity = bubble_opacity,
                background = theme.color("sliderBubble"),
                shadows = theme.control_shadows,
                animate = { opacity = ctrl_anim },
                children = {
                    text {
                        content = value_text,
                        font = theme.font.body,
                        font_size = theme.font.md,
                        font_weight = 500,
                        foreground = theme.slider_bubble_text,
                        align_h = "center",
                        align_v = "center",
                    },
                },
            },
        },
    }
end
