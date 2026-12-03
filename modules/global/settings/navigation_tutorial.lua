-- Pond's `NavigationTutorial.qml`: a strip of windows panned by Super+wheel (Shift for sideways) or by
-- three-finger swipes, in two looping demos. Every animated property walks one keyframe loop cut from
-- the same gesture table, so the loops stay in step (8240 ms keyboard, 8560 ms trackpad), and only
-- while `live` holds, as Pond's `active` does.
--
-- ponytail: a mode switch eases every property home on its own tween and starts the new loop 920 ms
-- later, standing in for Pond's one `switchMotion` sequence. Upgrade: an engine animation sequence.
local theme = require("config.theme")
local util = require("lib.util")

local T = theme.manual
local COLUMN, ROW = 313, 206
local SETTLE = 920
local mode = state("pond_manual_tutorial", "keyboard")

local function in_out_cubic(p)
    return p < 0.5 and 4 * p ^ 3 or 1 - (-2 * p + 2) ^ 3 / 2
end

-- One looping entry from `{ start, duration, value, easing }` events on the loop's clock.
local function loop(rest, events, period)
    for index, event in ipairs(events) do
        event.order = index
    end
    table.sort(events, function(a, b) return a[1] < b[1] or a[1] == b[1] and a.order < b.order end)
    local frames, now, value = { rest }, 0, rest
    for _, event in ipairs(events) do
        if event[1] > now then
            frames[#frames + 1] = { value = value, duration = event[1] - now }
        end
        frames[#frames + 1] = { value = event[3], duration = event[2], easing = event[4] or "out_cubic" }
        now, value = event[1] + event[2], event[3]
    end
    if period > now then
        frames[#frames + 1] = { value = value, duration = period - now }
    end
    return { duration = 1, keyframes = frames, loops = "infinite" }
end

-- `Gesture`: fill in, hold, a 720 ms move, then the trail and the fill fade out.
local GESTURE = {
    keyboard = { fill = 160, hold = 140, unfill = 240, period = 8240 },
    trackpad = { fill = 220, hold = 160, unfill = 280, period = 8560 },
}
local MOVE, TRAIL_FADE = 720, 450

-- Each gesture's start, the pan it ends on, and its own fields.
local KEYBOARD = {
    { at = 300,  pan = { x = 0, y = -ROW },    wheel = 1 },
    { at = 2220, pan = { x = 0, y = 0 },       wheel = 0 },
    { at = 4420, pan = { x = -COLUMN, y = 0 }, wheel = 1, shift = true },
    { at = 6340, pan = { x = 0, y = 0 },       wheel = 0, shift = true },
}
-- `trail` names the swipe's trail node; its length follows `swipeHead`, `reach` px behind the fingers.
local TRACKPAD = {
    { at = 150,  pan = { x = -COLUMN, y = 0 }, fingers = { x = 16, y = 42 }, trail = "swipe_left",  reach = 48 },
    { at = 2150, pan = { x = 0, y = 0 },       fingers = { x = 64, y = 42 }, trail = "swipe_right", reach = 48 },
    { at = 4430, pan = { x = 0, y = -ROW },    fingers = { x = 40, y = 16 }, trail = "swipe_up",    reach = 52 },
    { at = 6430, pan = { x = 0, y = 0 },       fingers = { x = 40, y = 68 }, trail = "swipe_down",  reach = 52 },
}
local FINGERS_HOME = { x = 64, y = 42 }

local function fill(accent, alpha)
    return theme.with_opacity(accent, alpha)
end

local function keyboard_plan(accent)
    local g = GESTURE.keyboard
    local ev = {
        pan = {},
        super = {},
        shift_fill = {},
        wheel_dot = {},
        trail_down = {},
        trail_up = {},
        trail_down_scale = {},
        trail_up_scale = {}
    }
    for index, step in ipairs(KEYBOARD) do
        local move = step.at + g.fill + g.hold
        for _, event in ipairs({ { step.at, g.fill, fill(accent, 1) }, { move + MOVE, g.unfill, fill(accent, 0) } }) do
            ev.super[#ev.super + 1] = event
            if step.shift then
                ev.shift_fill[#ev.shift_fill + 1] = event
            end
        end
        ev.pan[#ev.pan + 1] = { move, MOVE, step.pan, "in_out_cubic" }
        ev.wheel_dot[#ev.wheel_dot + 1] = { move, MOVE, { x = 0, y = 16 * step.wheel }, "in_out_cubic" }
        local trail = index % 2 == 1 and "trail_down" or "trail_up"
        table.insert(ev[trail], { move, 0, 1 })
        table.insert(ev[trail], { move + MOVE, TRAIL_FADE, 0 })
        -- `wheelHead` runs 1 to 17 px from the tail, linear in `wheelY`.
        table.insert(ev[trail .. "_scale"], { move, 0, { x = 1, y = 1 / 17 } })
        table.insert(ev[trail .. "_scale"], { move, MOVE, { x = 1, y = 1 }, "in_out_cubic" })
    end
    local P = g.period
    local function fills(events) return loop(fill(accent, 0), events, P) end
    return {
        pan = { translate = loop({ x = 0, y = 0 }, ev.pan, P) },
        super = { background = fills(ev.super) },
        shift = {
            background = fills(ev.shift_fill),
            border_color = loop(T.outline, { { 3840, 280, accent, "linear" }, { 7960, 280, T.outline, "linear" } }, P),
        },
        wheel_dot = { translate = loop({ x = 0, y = 0 }, ev.wheel_dot, P), background = fills(ev.super) },
        trail_down = { opacity = loop(0, ev.trail_down, P), scale = loop({ x = 1, y = 1 }, ev.trail_down_scale, P) },
        trail_up = { opacity = loop(0, ev.trail_up, P), scale = loop({ x = 1, y = 1 }, ev.trail_up_scale, P) },
    }
end

local function trackpad_plan(accent)
    local g = GESTURE.trackpad
    local P = g.period
    local pan, fills, fingers, plan = {}, {}, {}, {}
    for _, step in ipairs(TRACKPAD) do
        local move = step.at + g.fill + g.hold
        pan[#pan + 1] = { move, MOVE, step.pan, "in_out_cubic" }
        fills[#fills + 1] = { step.at, g.fill, fill(accent, 1) }
        fills[#fills + 1] = { move + MOVE, g.unfill, fill(accent, 0) }
        fingers[#fingers + 1] = { move, MOVE, step.fingers, "in_out_cubic" }
        -- `swipeHead` trails the fingers by 10 px, so the trail grows only once they pass its tail;
        -- sampled, as it is not one eased curve.
        local scale, axis = { { move, 0, { x = 0, y = 0 } } }, step.trail:find("left") or step.trail:find("right")
        for k = 1, 12 do
            local length = math.max(0, step.reach * in_out_cubic(k / 12) - 10) / (step.reach - 10)
            scale[#scale + 1] = { move + (k - 1) * MOVE / 12, MOVE / 12, axis and { x = length, y = 1 } or
            { x = 1, y = length }, "linear" }
        end
        plan[step.trail] = {
            opacity = loop(0, { { move, 0, 1 }, { move + MOVE, TRAIL_FADE, 0 } }, P),
            scale = loop({ x = 1, y = 1 }, scale, P),
        }
    end
    -- `MoveFingers`: fade out, jump to the next swipe's start, fade back in.
    fingers[#fingers + 1] = { 4000, 0, { x = 40, y = 68 } }
    fingers[#fingers + 1] = { 8280, 0, FINGERS_HOME }
    plan.pan = { translate = loop({ x = 0, y = 0 }, pan, P) }
    plan.fingers = {
        translate = loop(FINGERS_HOME, fingers, P),
        opacity = loop(1, {
            { 3800, 200, 0, "in_cubic" }, { 4000, 280, 1 }, { 8080, 200, 0, "in_cubic" }, { 8280, 280, 1 },
        }, P),
    }
    plan.finger = { background = loop(fill(accent, 0), fills, P) }
    return plan
end

-- `switchMotion`: the pan eases home over 720 ms, the fills over 300 and the trail over 220.
local function settle_plan(accent)
    local function home(value, ms, easing)
        return { duration = ms, easing = easing or "out_cubic", keyframes = { "current", value } }
    end
    local unfilled = home(fill(accent, 0), 300)
    return {
        pan = { translate = home({ x = 0, y = 0 }, MOVE, "in_out_cubic") },
        super = { background = unfilled },
        shift = { background = unfilled, border_color = home(T.outline, 300) },
        wheel_dot = { translate = home({ x = 0, y = 0 }, 300), background = unfilled },
        trail_down = { opacity = home(0, 220) },
        trail_up = { opacity = home(0, 220) },
        finger = { background = unfilled },
    }
end

local PLANS = { keyboard = keyboard_plan, trackpad = trackpad_plan, settle = settle_plan }

---@param live Signal<boolean> The tutorial is on screen.
---@return Node
return function(live)
    local settled = delay(mode, SETTLE)
    local phase = computed({ live, mode, settled }, function(on, now, was)
        return not on and "off" or now == was and now or "settle"
    end, "off")
    local plan = computed({ phase, theme.color("accent") }, function(name, accent)
        return PLANS[name] and PLANS[name](accent) or {}
    end, {})
    local function motion(name)
        return plan:map(function(entries) return entries[name] or {} end)
    end
    local accent = theme.color("accent")
    local unfilled = accent:map(function(colour) return fill(colour, 0) end)

    local function mini_window(x, y, width)
        local dots = {}
        for index = 0, 2 do
            dots[#dots + 1] = rect {
                margin = { left = width - 14 - 12 * index, top = 6 },
                width = 8,
                height = 8,
                radius = 4,
                border_width = 1,
                border_color = T.window_line,
            }
        end
        dots[#dots + 1] = rect { margin = { left = 6, top = 20 }, width = width - 12, height = 1, background = T.window_line }
        return rect {
            margin = { left = x, top = y },
            width = width,
            height = 200,
            radius = 8,
            background = T.window,
            children = dots,
        }
    end

    local viewport = rect {
        width = 440,
        height = 224,
        radius = 18.457,
        clip = "rounded",
        children = {
            rect {
                width = 741,
                height = 418,
                translate = { x = 0, y = 0 },
                animate = motion("pan"),
                children = {
                    mini_window(12, 12, 307),
                    mini_window(325, 12, 205),
                    mini_window(536, 12, 205),
                    mini_window(12, 218, 240),
                    mini_window(258, 218, 170),
                    mini_window(434, 218, 307),
                },
            },
        },
    }

    -- `select`: the tab pill snaps, its label eases.
    local function tab(key, label, x)
        local hovered = hover("pond_manual_tab_" .. key)
        local selected = mode:map(function(current) return current == key end)
        return rect {
            margin = { left = x, top = 4 },
            width = 106,
            height = 32,
            hover = hovered,
            cursor = "pointer",
            accessible_name = label,
            on_click = function() mode:set(key) end,
            children = {
                rect {
                    width = "fill",
                    height = "fill",
                    radius = 16,
                    background = T.tab_hover,
                    opacity = computed({ hovered, selected }, function(on, sel) return on and not sel and 1 or 0 end),
                    animate = { opacity = theme.modal.hover_duration },
                },
                text {
                    content = label,
                    align_h = "center",
                    align_v = "center",
                    font_size = theme.font.md,
                    font_weight = 500,
                    foreground = computed({ selected, accent, theme.color("text") }, function(sel, on, off)
                        return sel and on or off
                    end),
                    opacity = computed({ hovered, selected }, function(on, sel) return (on or sel) and 1 or 0.6 end),
                    animate = { foreground = 240, opacity = theme.modal.hover_duration },
                },
            },
        }
    end

    local selector = rect {
        margin = { left = 110, top = 204 },
        width = 220,
        height = 40,
        radius = 20,
        background = T.tab_track,
        border_width = 1,
        border_color = T.outline,
        children = {
            rect {
                margin = { left = 4, top = 4 },
                width = 106,
                height = 32,
                radius = 16,
                translate = util.choose(mode:map(function(m) return m == "keyboard" end), { x = 0, y = 0 }, { x = 106, y = 0 }),
                background = accent:map(function(colour) return fill(colour, 0.1) end),
            },
            tab("keyboard", "Keyboard", 4),
            tab("trackpad", "Trackpad", 110),
        },
    }

    -- `Fade`: in after 100 ms over 280, out over 150, rising 8 px as it shows.
    local function fading(key)
        local on = mode:map(function(current) return current == key end)
        local entry = on:map(function(shown)
            return shown and { duration = 280, delay = 100, easing = "out_cubic" } or
                { duration = 150, easing = "out_cubic" }
        end)
        return util.choose(on, 1, 0), util.choose(on, { x = 0, y = 0 }, { x = 0, y = 8 }),
            entry:map(function(e) return { opacity = e, translate = e } end)
    end

    -- `[x, y, width, role]`: the role rounds a corner or marks a demo key.
    local KEYS = {
        { 0,   0, 28, "tl" }, { 30, 0, 20 }, { 52, 0, 20 }, { 75, 0, 20 }, { 97, 0, 20 }, { 119, 0, 20 },
        { 141, 0, 20 }, { 163, 0, 20 }, { 185, 0, 24, "tr" },
        { 0,   22, 32 }, { 34, 22, 20 }, { 56, 22, 20 }, { 78, 22, 20 }, { 100, 22, 20 }, { 122, 22, 20 },
        { 144, 22, 20 }, { 166, 22, 20 }, { 188, 22, 21 },
        { 0,   44, 36, "shift" }, { 38, 44, 20 }, { 60, 44, 20 }, { 82, 44, 20 }, { 104, 44, 20 },
        { 126, 44, 20 }, { 148, 44, 20 }, { 170, 44, 39 },
        { 0,   66, 20, "bl" }, { 22, 66, 20, "super" }, { 45, 66, 20 }, { 67, 66, 76 }, { 145, 66, 20 },
        { 167, 66, 20 }, { 189, 66, 20, "br" },
    }
    local keys = {}
    for index, key in ipairs(KEYS) do
        local role = key[4]
        local demo = role == "super" or role == "shift"
        keys[index] = rect {
            margin = { left = 84 + key[1], top = key[2] },
            width = key[3],
            height = 20,
            radius = {
                top_left = role == "tl" and 8 or 2,
                top_right = role == "tr" and 8 or 2,
                bottom_right = role == "br" and 8 or 2,
                bottom_left = role == "bl" and 8 or 2,
            },
            background = demo and unfilled or nil,
            border_width = 1,
            border_color = role == "super" and accent or T.outline,
            animate = demo and motion(role) or nil,
        }
    end

    -- `Trail`: a gradient from the tail (clear) to the head (accent), grown from the tail by `scale`.
    local function trail(name, opts)
        local stops = accent:map(function(colour)
            local head, tail = colour, fill(colour, 0)
            return {
                gradient = "linear",
                angle = opts.angle,
                stops = { { 0, opts.head_first and head or tail }, { 1, opts.head_first and tail or head } },
            }
        end)
        return rect {
            margin = opts.margin,
            width = opts.width,
            height = opts.height,
            radius = math.min(opts.width, opts.height) / 2,
            background = stops,
            origin = opts.origin,
            scale = { x = 1, y = 1 },
            opacity = 0,
            animate = motion(name),
        }
    end

    local wheel = rect {
        margin = { left = 317 },
        width = 40,
        height = 56,
        radius = 12,
        border_width = 1,
        border_color = T.outline,
        children = {
            trail("trail_down", { margin = { left = 19, top = 4 }, width = 2, height = 17, angle = 180, origin = { x = 0.5, y = 0 } }),
            trail("trail_up", { margin = { left = 19, top = 15 }, width = 2, height = 17, angle = 180, origin = { x = 0.5, y = 1 }, head_first = true }),
            rect {
                margin = { left = 15, top = 5 },
                width = 10,
                height = 10,
                radius = 5,
                translate = { x = 0, y = 0 },
                background = unfilled,
                border_width = 1,
                border_color = accent,
                animate = motion("wheel_dot"),
            },
        },
    }

    local kb_opacity, kb_translate, kb_animate = fading("keyboard")
    local keyboard = rect {
        margin = { top = 274 },
        width = 440,
        height = 86,
        opacity = kb_opacity,
        translate = kb_translate,
        animate = kb_animate,
        hittable = false,
        children = util.concat(keys, { wheel }),
    }

    local fingers = {}
    for index, at in ipairs({ { 0, 6 }, { 16, 0 }, { 32, 6 } }) do
        fingers[index] = rect {
            margin = { left = at[1], top = at[2] },
            width = 12,
            height = 12,
            radius = 6,
            background = unfilled,
            border_width = 1,
            border_color = accent,
            animate = motion("finger"),
        }
    end

    local tp_opacity, tp_translate, tp_animate = fading("trackpad")
    local trackpad = rect {
        margin = { left = 158, top = 274 },
        width = 124,
        height = 102,
        radius = 12,
        border_width = 1,
        border_color = T.outline,
        opacity = tp_opacity,
        translate = tp_translate,
        animate = tp_animate,
        hittable = false,
        children = {
            trail("swipe_left", { margin = { left = 70, top = 51 }, width = 38, height = 1, angle = 90, origin = { x = 1, y = 0.5 }, head_first = true }),
            trail("swipe_right", { margin = { left = 16, top = 51 }, width = 38, height = 1, angle = 90, origin = { x = 0, y = 0.5 } }),
            trail("swipe_up", { margin = { left = 62, top = 44 }, width = 1, height = 42, angle = 180, origin = { x = 0.5, y = 1 }, head_first = true }),
            trail("swipe_down", { margin = { left = 62, top = 16 }, width = 1, height = 42, angle = 180, origin = { x = 0.5, y = 0 } }),
            rect {
                width = 44,
                height = 18,
                translate = FINGERS_HOME,
                opacity = 1,
                animate = motion("fingers"),
                children = fingers,
            },
        },
    }

    return rect {
        width = 440,
        height = 420,
        children = {
            viewport,
            rect { width = 440, height = 224, radius = 18.457, border_width = 1, border_color = T.outline, hittable = false },
            selector,
            keyboard,
            trackpad,
        },
    }
end
