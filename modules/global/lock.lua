-- Pond's lock screen (lockscreen/frontend/Layout.qml): the Daylight sky and moon, the user's nameplate,
-- Wi-Fi and battery, date and time either side of the password field, reveal and power at the edges.
-- Declared, not open: `mantle.lock:lock()` (logind's `Lock`, a suspend) creates one surface per output.
-- ponytail: Pond's 21-cell glyph grid draws per keystroke, which a `secure_submit` field never exposes
-- (engine boundary), so one masked field stands in. Upgrade: a non-leaking visual mask mode upstream.
local theme = require("config.theme")
local icons = require("config.icons")
local store = require("lib.store")
local util = require("lib.util")
local wallpaper = require("lib.wallpaper")
local sky_state = require("lib.sky_state")
local identity = require("lib.identity")

local L = theme.lock

mantle.lock:set_unlock_animation(L.unlock_ms)
util.auto_english_layout(mantle.lock)

-- The subtree survives unlock; both entry and exit need an explicit target.
local up = mantle.lock:map(function(lock)
    return lock.active and not lock.unlocking
end, false)
local locked = mantle.lock:map(function(lock)
    return lock.active
end, false)

-- Pond's reveal toggle. Every lock starts masked, and each attempt's end masks again; the engine
-- scrubs typed text only when the field unmasks, never when it masks.
local revealed = state("pond_lock_revealed", false)
mantle.lock:on_change(function(lock, previous)
    local attempt_ended = previous ~= nil and previous.authenticating and not lock.authenticating
    if (not lock.active or attempt_ended) and revealed:get() then
        revealed:set(false)
    end
end)
local masked = computed({ mantle.lock, revealed }, function(lock, shown)
    return not (shown or (lock ~= nil and lock.prompt ~= nil and lock.prompt.echo))
end, true)

local failed = mantle.lock:map(function(lock)
    return lock.active and not lock.authenticating and not lock.unlocking and lock.error ~= ""
end, false)
-- Each failure ends an attempt, so the falling edge of `authenticating` refills the field red.
local flashing = computed({
    pulse(mantle.lock:map(function(lock)
        return lock.authenticating
    end, false), L.error_hold_ms),
    failed,
}, function(fresh, error_shown)
    return fresh and error_shown
end)

-- Only a non-password PAM question (a verification code) shows; Pond's "Enter Password" is greeter-only.
local prompt_label = mantle.lock:map(function(lock)
    local asked = lock.prompt and util.trim((lock.prompt.text:gsub(":%s*$", ""))) or ""
    return (asked ~= "" and not asked:lower():find("password")) and asked or ""
end, "")

-- PAM's lines, then a wrong password's error, then the fingerprint hint.
local status = mantle.lock:map(function(lock)
    if lock.unlocking then
        return { text = "Welcome back", color = L.success }
    elseif lock.authenticating then
        return { text = "Checking…", color = L.lavender }
    end
    local last = lock.messages[#lock.messages]
    if last then
        return { text = last.text, color = last.kind == "error" and L.error or L.lavender }
    end
    if lock.error ~= "" then
        local reason = util.pam_error(lock.error)
        return { text = lock.attempts > 1 and string.format("%s (%d)", reason, lock.attempts) or reason, color = L.error }
    end
    local finger = lock.fingerprint and lock.fingerprint.messages or {}
    if #finger > 0 then
        return { text = finger[#finger].text, color = L.lavender }
    end
    return { text = "", color = L.lavender }
end, { text = "", color = L.lavender })

local caps = mantle.keyboard:map(function(keyboard)
    return keyboard.caps_lock == true
end, false)

local function clock_text(time, hour24)
    if hour24 then
        return os.date("%H:%M", time)
    end
    local now = os.date("*t", time)
    local hour = now.hour % 12
    return string.format("%d:%02d %s", hour == 0 and 12 or hour, now.min, now.hour < 12 and "AM" or "PM")
end
local time_label = computed({ mantle.clock, store.clock_24h }, function(clock, hour24)
    return clock and clock_text(clock.time, hour24) or ""
end, "")
-- Lua rejects `%-d`; read the unpadded day from the date table.
local date_label = mantle.clock:map(function(clock)
    return os.date("%a, %b ", clock.time) .. os.date("*t", clock.time).day
end, "")

local function serif(content, color, props)
    props = props or {}
    props.content = content
    props.font = theme.font.title
    props.font_size = L.label_size
    props.foreground = color or theme.white
    return text(props)
end

local function power_off(verb)
    return function()
        process.detach("systemctl", { verb })
    end
end

-- An 80 px Pond control: the SVG swaps to its hover variant; `label` shows to its left on hover.
local function edge_button(key, opts)
    local hovered = hover(key)
    local children = {
        image {
            source = opts.source(hovered),
            width = L.button,
            height = L.button,
            fit = "contain",
        },
    }
    if opts.label then
        children[2] = serif(opts.label, L.power_label, {
            align_h = "end",
            align_v = "center",
            margin = { right = L.button + L.edge },
            opacity = util.choose(hovered, 1, 0),
            animate = { opacity = theme.panel.control_duration },
        })
    end
    return rect {
        width = L.button,
        height = L.button,
        clip = "none",
        hover = hovered,
        on_hover = opts.on_hover,
        on_click = opts.on_click,
        accessible_name = opts.name,
        opacity = opts.opacity,
        animate = { opacity = theme.panel.control_duration },
        hittable = opts.hittable,
        children = children,
    }
end

local function swap(rest, hovered_source)
    return function(hovered)
        return util.choose(hovered, hovered_source, rest)
    end
end

-- Shut down, with Restart below once it is hovered; leaving the whole menu folds it.
-- Mouse-only like Pond: an unnamed button stays out of Tab, so the keyboard can't power off a locked session.
local function power_menu(output)
    local open = state("pond_lock_power_open_" .. output, false)
    local menu_hover = hover("pond_lock_power_menu_" .. output)
    local restart_shown = computed({ open, up }, function(is_open, is_up)
        return is_open and is_up
    end)
    return column {
        align_h = "end",
        align_v = "center",
        -- Two buttons tall, so Shut down's top meets the middle row's top.
        margin = { top = 2 * (L.row_offset + L.button / 2) },
        hittable = up,
        hover = menu_hover,
        on_hover = function(hovered)
            if not hovered then
                open:set(false)
            end
        end,
        children = {
            edge_button("pond_lock_shutdown_" .. output, {
                source = swap(icons.asset.lock_power, icons.asset.lock_power_hover),
                label = "Shut down",
                on_hover = function(hovered)
                    if hovered then
                        open:set(true)
                    end
                end,
                on_click = power_off("poweroff"),
            }),
            edge_button("pond_lock_restart_" .. output, {
                source = swap(icons.asset.lock_restart, icons.asset.lock_restart_hover),
                label = "Restart",
                opacity = util.choose(restart_shown, 1, 0),
                hittable = restart_shown,
                on_click = power_off("reboot"),
            }),
        },
    }
end

local function reveal_button(output)
    return edge_button("pond_lock_reveal_" .. output, {
        source = function(hovered)
            return computed({ hovered, revealed }, function(is_hovered, shown)
                if is_hovered then
                    return icons.asset.lock_reveal_hover
                end
                return shown and icons.asset.lock_reveal_open or icons.asset.lock_reveal
            end)
        end,
        name = "Show password",
        hittable = up,
        on_click = function()
            revealed:set(not revealed:get())
        end,
    })
end

-- CAPS and LOCK float above the field's left and right ends (Layout.qml `capsLock*`).
local function caps_row()
    return rect {
        width = L.caps_span,
        align_h = "center",
        align_v = "start",
        margin = { top = L.caps_top },
        opacity = util.choose(caps, 1, 0),
        hittable = false,
        children = {
            rect { width = L.caps_width, children = { serif("CAPS", L.lavender, { align_h = "center" }) } },
            serif("LOCK", L.lavender, { align_h = "end" }),
        },
    }
end

-- The lock's one secure field: it must stay shown, or `lock()` refuses and a reload while locked is.
local function password_field()
    return row {
        align_v = "center",
        children = {
            rect {
                width = L.field_width,
                height = L.cell,
                -- Pond's cells pop red one by one, then clear cell by cell (`GridState.js`).
                background = util.choose(flashing, L.error, theme.with_opacity(L.error, 0)),
                border_width = 1,
                border_color = computed({ failed, mantle.lock }, function(error_shown, lock)
                    if lock and lock.unlocking then
                        return L.success
                    end
                    return error_shown and L.error or L.grid
                end),
                animate = {
                    border_color = theme.panel.control_duration,
                    background = flashing:map(function(on)
                        return { duration = on and L.error_fill_ms or L.error_clear_ms, easing = "linear" }
                    end),
                },
                children = {
                    -- Passwords stay in the native buffer: never attach `on_change` or `on_submit`.
                    textfield {
                        width = "fill",
                        height = "fill",
                        padding = { left = L.cell / 4, right = L.cell / 4 },
                        font = theme.font.body,
                        font_size = theme.font.lg,
                        foreground = L.lavender,
                        text_align = "center",
                        mask_character = "■",
                        masked = masked,
                        secure_submit = { capability = "lock", action = "authenticate" },
                        accessible_name = "Password",
                    },
                },
            },
            -- Pond's orange cell submits like Enter.
            rect {
                width = L.cell,
                height = L.cell,
                background = L.orange,
                submits_secure = true,
                accessible_name = "Unlock",
                children = {
                    image {
                        source = icons.asset.lock_enter,
                        width = L.enter_size,
                        height = L.enter_size,
                        align_h = "center",
                        align_v = "center",
                    },
                },
            },
        },
    }
end

local function battery_meter()
    local percent = mantle.battery:map(function(battery)
        return math.floor((battery.percent or 0) + 0.5)
    end, 0)
    return rect {
        width = L.battery_width,
        height = L.battery_height,
        align_h = "end",
        align_v = "start",
        margin = { top = L.edge + (L.battery_height - L.battery_line) / 2, right = L.edge },
        visible = mantle.battery:map(function(battery)
            return battery.present
        end, false),
        children = {
            rect { width = "fill", height = L.battery_line, radius = L.battery_line / 2, align_v = "center", background = L.battery_track },
            rect {
                width = percent:map(function(value)
                    return math.max(L.battery_pill_min, L.battery_width * value / 100)
                end),
                height = "fill",
                clip = "none",
                children = {
                    rect { width = "fill", height = L.battery_line, radius = L.battery_line / 2, align_v = "center", background = L.lavender },
                    rect {
                        height = "fill",
                        align_h = "end",
                        padding = { left = L.battery_pill_padding, right = L.battery_pill_padding },
                        radius = L.battery_height / 2,
                        background = L.lavender,
                        children = {
                            text {
                                content = percent:map(function(value)
                                    return value .. "%"
                                end),
                                font = theme.font.body,
                                font_size = theme.font.xs,
                                font_weight = 700,
                                foreground = L.battery_text,
                                align_v = "center",
                            },
                        },
                    },
                },
            },
        },
    }
end

-- Pond's `layoutScale`: the canvas spans the output's width, scaled by min(h / 1080, w / 960) from
-- its top-left corner and centred vertically. Paint-only, so hit-testing follows the painted controls.
local function canvas_of(output)
    return mantle.screens:map(function(screens)
        local screen = util.find(screens or {}, function(entry) return entry.name == output end)
        if not screen or screen.width <= 0 or screen.height <= 0 then
            return { scale = 1, width = "fill", height = "fill", y = 0 }
        end
        local scale = math.min(screen.height / L.canvas_height, screen.width / L.canvas_width)
        return {
            scale = scale,
            width = screen.width / scale,
            height = L.canvas_height,
            y = (screen.height - L.canvas_height * scale) / 2,
        }
    end)
end

-- A box laid out on `canvas`, scaled onto the output.
local function on_canvas(canvas, props)
    props.width = canvas:map(function(c) return c.width end)
    props.height = canvas:map(function(c) return c.height end)
    props.origin = { x = 0, y = 0 }
    props.scale = canvas:map(function(c) return c.scale end)
    props.translate = canvas:map(function(c) return { x = 0, y = c.y } end)
    return rect(props)
end

local function moon()
    return image {
        source = icons.asset.lock_moon,
        width = L.moon_width,
        height = L.moon_height,
        fit = "contain",
        align_h = "center",
        align_v = "end",
    }
end

local function content(output)
    local canvas = canvas_of(output)
    -- Fades in on lock; it stays through the success hold, and the reveal overlay takes over at release.
    return on_canvas(canvas, {
        opacity = util.choose(locked, 1, 0),
        animate = { opacity = { duration = L.enter_ms, easing = "out_cubic", from = 0 } },
        children = {
            moon(),
            rect {
                height = L.nameplate_height,
                align_h = "center",
                align_v = "start",
                padding = { left = L.nameplate_padding, right = L.nameplate_padding },
                background = L.lavender,
                children = {
                    serif(identity.full_name, L.glyph, {
                        align_v = "center",
                        elide = "end",
                        -- `UserHeader.qml`: the plate stops at 0.4 of the canvas width.
                        max_width = canvas:map(function(c)
                            return type(c.width) == "number" and 0.4 * c.width - 2 * L.nameplate_padding or 8192
                        end),
                    }),
                },
            },
            image {
                source = icons.asset.lock_wifi,
                width = L.wifi_size,
                height = L.wifi_size,
                margin = L.edge,
                -- Wi-Fi only, never Ethernet (`NetworkStatus.h:38-44`).
                visible = mantle.network:map(function(network)
                    return network.wifi_enabled and util.find(network.wifi_devices or {}, function(device)
                        return device.connected
                    end) ~= nil
                end, false),
            },
            battery_meter(),
            -- Label, field row and status: equal lines above and below keep the row on Pond's centre.
            column {
                width = "fill",
                align_v = "center",
                margin = { bottom = -2 * L.row_offset },
                children = {
                    serif(prompt_label, nil, { width = "fill", height = L.line, text_align = "center" }),
                    row {
                        width = "fill",
                        height = L.button,
                        children = {
                            reveal_button(output),
                            rect {
                                width = "fill",
                                height = "fill",
                                -- Pond nudges the date 19 px and the time 24 px left of their gaps' centres.
                                children = { serif(date_label, nil, { align_h = "center", align_v = "center", translate = { x = -19, y = 0 } }) },
                            },
                            password_field(),
                            rect {
                                width = "fill",
                                height = "fill",
                                children = { serif(time_label, nil, { align_h = "center", align_v = "center", translate = { x = -24, y = 0 } }) },
                            },
                            -- The power menu's slot; the menu itself floats so Restart can unfold below.
                            rect { width = L.button },
                        },
                    },
                    serif(status:map(function(line)
                        return line.text
                    end), status:map(function(line)
                        return line.color
                    end), { width = "fill", height = L.line, text_align = "center" }),
                },
            },
            caps_row(),
            power_menu(output),
        },
    })
end

local function sky(props)
    props.source = wallpaper.SKY_SHADER
    props.params = sky_state.params
    return shader(props)
end

-- Pond's unlock reveal (`session/Transition.qml`): the session lock hides every client until it is
-- released, so a click-through overlay maps beneath the lock while it unlocks and, once released,
-- drops its sky quadrants top left, bottom left, bottom right, top right. Shown only for the
-- unlock window plus the reveal, so it cannot outstay it.
local unlocking = mantle.lock:map(function(lock)
    return lock.unlocking
end, false)
local revealing = pulse(locked, 4 * L.reveal_step_ms)
-- Only the drop waits its step: a cover kept from the last unlock returns at once.
local function drop_after(ms, duration)
    return locked:map(function(on)
        return { opacity = { duration = duration, delay = on and 0 or ms } }
    end)
end
local QUADRANTS = { { "start", "start" }, { "start", "end" }, { "end", "end" }, { "end", "start" } }

local function percent(fraction)
    return string.format("%.4f%%", fraction * 100)
end

-- Each quadrant clips a whole-output sky pinned to its own corner of the output.
local function quadrant(step, h, v)
    local w = h == "start" and L.split_x or 1 - L.split_x
    local tall = v == "start" and L.split_y or 1 - L.split_y
    return rect {
        width = percent(w),
        height = percent(tall),
        align_h = h,
        align_v = v,
        clip = "box",
        opacity = util.choose(locked, 1, 0),
        animate = drop_after((step - 1) * L.reveal_step_ms, 1),
        children = { sky { width = percent(1 / w), height = percent(1 / tall), align_h = h, align_v = v } },
    }
end

local reveal = panel {
    id = "pond_lock_reveal",
    namespace = "mantle-pond-lock-reveal",
    layer = "overlay",
    anchor = { top = true, bottom = true, left = true, right = true },
    exclusive_zone = "ignore",
    width = "fill",
    height = "fill",
    visible = computed({ unlocking, locked, revealing }, function(exiting, up_now, fresh)
        return exiting or (not up_now and fresh)
    end),
    child = function(output)
        local children = {}
        for step, corner in ipairs(QUADRANTS) do
            children[step] = quadrant(step, corner[1], corner[2])
        end
        children[#children + 1] = on_canvas(canvas_of(output), {
            opacity = util.choose(locked, 1, 0),
            animate = drop_after(2 * L.reveal_step_ms, L.moon_fade_ms),
            children = { moon() },
        })
        return rect { width = "fill", height = "fill", hittable = false, children = children }
    end,
}

local screen = lock {
    id = "pond_lock",
    -- Opaque through the exit: `ext_session_lock_v1` hides every client and niri paints red beneath.
    background = theme.wallpaper.ground,
    child = function(output)
        return rect {
            width = "fill",
            height = "fill",
            background = theme.wallpaper.ground,
            children = {
                sky { width = "fill", height = "fill" },
                content(output),
            },
        }
    end,
}

return { screen = screen, reveal = reveal }
