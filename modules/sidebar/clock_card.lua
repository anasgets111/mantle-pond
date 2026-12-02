-- Pond sidebar clock card (`calendar/Clock.qml` + `battery/Indicator.qml`) with optional weather summary.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local store = require("lib.store")
local ui_state = require("lib.ui_state")
local weather = require("lib.weather")
local card = require("components.card")

local clock_24h = store.clock_24h:map(function(enabled)
    return enabled == true
end)

local function battery_info(battery, power)
    if battery == nil or not battery.present then
        return { present = false, percent = 0, charging = false, low = false, low_color = theme.battery_low_yellow }
    end
    local pct = math.max(0, math.min(100, math.floor((battery.percent or 0) + 0.5)))
    local charging = battery.state == "charging"
        or battery.state == "fully_charged"
        or (power ~= nil and power.on_battery == false)
    local low = not charging and pct <= 10
    local low_color = pct <= 3 and theme.battery_low_red
        or pct <= 5 and theme.battery_low_orange
        or theme.battery_low_yellow
    return {
        present = true,
        percent = pct,
        charging = charging,
        low = low,
        low_color = low_color,
    }
end

local battery_state = computed({ mantle.battery, mantle.power }, battery_info, {
    present = false,
    percent = 0,
    charging = false,
    low = false,
    low_color = theme.battery_low_yellow,
})

local battery_color = computed({ battery_state, theme.current }, function(bat, palette)
    if bat.charging then
        return theme.battery_charging
    end
    if bat.low then
        return bat.low_color
    end
    return palette.sidebarForeground
end)

local weather_summary = computed({ weather.code, weather.temperature }, function(code, temp)
    if code == nil or code < 0 then
        return nil
    end
    return {
        glyph = weather.glyph(code),
        temp = string.format("%d°", math.floor((temp or 0) + 0.5)),
    }
end)

local function format_expanded_time(min_tick, is_24h)
    local ts = min_tick * 60
    if is_24h then
        return os.date("%H:%M", ts)
    end
    local raw = os.date("%I:%M", ts)
    return (raw:gsub("^0", ""))
end

local function format_collapsed_hour(min_tick, is_24h)
    return os.date(is_24h and "%H" or "%I", min_tick * 60)
end

---@param output string
---@return Node
return function(output)
    local expanded = ui_state.sidebar_expanded
    local time_hover = hover("pond_clock_time_" .. output)
    local battery_hover = hover("pond_clock_battery_" .. output)
    local card_hover = hover("pond_clock_card_" .. output)

    local time_text = computed({ util.minute, clock_24h }, format_expanded_time)
    local period_text = util.minute:map(function(min_tick)
        return os.date("%p", min_tick * 60)
    end)
    local weekday_short = util.minute:map(function(min_tick)
        return os.date("%a", min_tick * 60)
    end)
    local weekday_two = util.minute:map(function(min_tick)
        return string.upper(os.date("%a", min_tick * 60):sub(1, 2))
    end)
    local day_unpadded = util.minute:map(function(min_tick)
        return tostring(tonumber(os.date("%d", min_tick * 60)))
    end)
    local day_padded = util.minute:map(function(min_tick)
        return os.date("%d", min_tick * 60)
    end)
    local hour_text = computed({ util.minute, clock_24h }, format_collapsed_hour)
    local min_text = util.minute:map(function(min_tick)
        return os.date("%M", min_tick * 60)
    end)

    local is_12h = clock_24h:map(function(is_24)
        return not is_24
    end)

    local has_battery = battery_state:map(function(bat)
        return bat.present
    end)
    local is_low = battery_state:map(function(bat)
        return bat.low
    end)
    local has_weather = weather_summary:map(function(info)
        return info ~= nil
    end)

    -- Expanded layout (156px wide).
    local expanded_view = column {
        width = theme.sidebar.expanded_width,
        visible = ui_state.sidebar_layout,
        opacity = ui_state.sidebar_shown:map(function(shown)
            return shown and 1 or 0
        end),
        children = {
            -- Time + date chip header (opens calendar popup).
            rect {
                width = "fill",
                height = theme.sidebar.time_expanded_height,
                hover = time_hover,
                accessible_name = "Open calendar",
                on_click = function(r)
                    ui_state.toggle_popup("calendar", r)
                end,
                children = {
                    -- Subtle split hover highlight when battery sits underneath.
                    rect {
                        width = theme.sidebar.expanded_width - 8,
                        height = 50,
                        margin = { left = 4, top = 4 },
                        radius = { top_left = 8, top_right = 8, bottom_left = 2, bottom_right = 2 },
                        visible = has_battery,
                        background = time_hover:map(function(hovered)
                            return hovered and theme.subtle_hover or theme.transparent
                        end),
                        hittable = false,
                        animate = {
                            background = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
                        },
                    },
                    -- Time + optional AM/PM on the left.
                    row {
                        margin = { left = 12, top = 8 },
                        height = 42,
                        spacing = 4,
                        hittable = false,
                        children = {
                            text {
                                content = time_text,
                                font = theme.font.clock,
                                font_variations = theme.font.clock_variations,
                                font_size = 39,
                                font_weight = 400,
                                letter_spacing = -1.17,
                                line_height = 1.0,
                                foreground = theme.color("sidebarForeground"),
                                align_v = "center",
                            },
                            text {
                                content = period_text,
                                visible = is_12h,
                                font = theme.font.body,
                                font_size = theme.font.xs,
                                font_weight = 500,
                                letter_spacing = 0.11,
                                foreground = theme.color("sidebarForeground"),
                                opacity = 0.7,
                                align_v = "end",
                                margin = { bottom = 6 },
                            },
                        },
                    },
                    -- 40x40 date chip on the right (`x = 104, y = 9`). Outer `rect` pins `(104, 9)`
                    -- in the stacking parent so the inner column's `align_v` only centres its lines.
                    rect {
                        width = 40,
                        height = 40,
                        margin = { left = 104, top = 9 },
                        radius = 6,
                        border_width = 1,
                        border_color = theme.color("clockChipBorder"),
                        hittable = false,
                        children = {
                            column {
                                width = "fill",
                                height = "fill",
                                align_v = "center",
                                children = {
                                    text {
                                        content = weekday_short,
                                        font = theme.font.body,
                                        font_size = theme.font.md,
                                        font_weight = 400,
                                        line_height = 1.05,
                                        foreground = theme.color("sidebarForeground"),
                                        align_h = "center",
                                    },
                                    text {
                                        content = day_unpadded,
                                        font = theme.font.body,
                                        font_size = theme.font.md,
                                        font_weight = 400,
                                        line_height = 1.05,
                                        foreground = theme.color("sidebarForeground"),
                                        align_h = "center",
                                    },
                                },
                            },
                        },
                    },
                },
            },
            -- Optional compact weather pill row (when weather data is available).
            row {
                width = "fill",
                visible = has_weather,
                padding = { left = 12, right = 12, bottom = 6 },
                spacing = 6,
                align_v = "center",
                accessible_name = "Weather",
                on_click = function(r)
                    ui_state.toggle_popup("calendar", r)
                end,
                children = {
                    text {
                        content = weather_summary:map(function(info)
                            return info and info.glyph or ""
                        end),
                        font_size = theme.font.sm,
                        foreground = theme.color("sidebarForeground"),
                        opacity = 0.75,
                        align_v = "center",
                    },
                    text {
                        content = weather_summary:map(function(info)
                            return info and info.temp or ""
                        end),
                        font = theme.font.body,
                        font_size = theme.font.xs,
                        font_weight = 500,
                        foreground = theme.color("sidebarForeground"),
                        opacity = 0.75,
                        align_v = "center",
                    },
                },
            },
            -- Compact battery bar + hover % pill + low-battery banner (opens battery popup).
            column {
                width = "fill",
                visible = has_battery,
                padding = { left = 4, right = 4, bottom = 4 },
                hover = battery_hover,
                accessible_name = "Open battery",
                on_click = function(r)
                    ui_state.toggle_popup("battery", r)
                end,
                children = {
                    rect {
                        width = "fill",
                        padding = { left = 8, right = 8, top = 6, bottom = 6 },
                        radius = { top_left = 2, top_right = 2, bottom_left = 8, bottom_right = 8 },
                        background = computed({ battery_hover, battery_state }, function(hovered, bat)
                            if not hovered then
                                return theme.transparent
                            end
                            return bat.low and theme.with_opacity(bat.low_color, 0.08) or theme.subtle_hover
                        end),
                        animate = {
                            background = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
                        },
                        children = {
                            column {
                                width = "fill",
                                spacing = 8,
                                children = {
                                    -- Track + fill + hover % badge.
                                    rect {
                                        width = 132,
                                        height = 13,
                                        children = {
                                            rect {
                                                width = 132,
                                                height = 2,
                                                radius = 1,
                                                align_v = "center",
                                                background = computed({ battery_state, theme.current },
                                                    function(bat, palette)
                                                        return bat.low and bat.low_color or palette.sidebarForeground
                                                    end),
                                                opacity = 0.2,
                                            },
                                            rect {
                                                width = battery_state:map(function(bat)
                                                    return math.floor(132 * bat.percent / 100 + 0.5)
                                                end),
                                                height = 2,
                                                radius = 1,
                                                align_v = "center",
                                                background = battery_color,
                                                opacity = computed({ battery_state, battery_hover },
                                                    function(bat, hovered)
                                                        return (bat.low or bat.charging or hovered) and 1 or 0.7
                                                    end),
                                            },
                                            rect {
                                                visible = battery_hover,
                                                height = 13,
                                                padding = { left = 4, right = 4 },
                                                radius = 7,
                                                align_v = "center",
                                                translate = battery_state:map(function(bat)
                                                    local fill_w = 132 * bat.percent / 100
                                                    local badge_w = bat.percent >= 100 and 32 or 26
                                                    local x = math.max(0, math.min(132 - badge_w, fill_w - badge_w))
                                                    return { x = x, y = 0 }
                                                end),
                                                background = battery_color,
                                                children = {
                                                    text {
                                                        content = battery_state:map(function(bat)
                                                            return bat.percent .. "%"
                                                        end),
                                                        font = theme.font.body,
                                                        font_size = theme.font.xs,
                                                        font_weight = 700,
                                                        foreground = theme.battery_badge_fg,
                                                        align_v = "center",
                                                    },
                                                },
                                            },
                                        },
                                    },
                                    -- Low battery warning banner (`<= 10%` and discharging).
                                    rect {
                                        width = 132,
                                        height = 32,
                                        radius = 4,
                                        visible = is_low,
                                        background = battery_state:map(function(bat)
                                            return theme.with_opacity(bat.low_color, 0.1)
                                        end),
                                        children = {
                                            text {
                                                content = battery_state:map(function(bat)
                                                    return "Battery at " .. bat.percent .. "%"
                                                end),
                                                font = theme.font.body,
                                                font_size = theme.font.md,
                                                font_weight = 500,
                                                foreground = battery_state:map(function(bat)
                                                    return bat.low_color
                                                end),
                                                align_h = "center",
                                                align_v = "center",
                                            },
                                        },
                                    },
                                },
                            },
                        },
                    },
                },
            },
        },
    }

    -- Collapsed layout (48px wide, IBM Plex Mono stacked time + date + battery indicator).
    local collapsed_view = column {
        width = theme.sidebar.collapsed_width,
        visible = ui_state.sidebar_layout:map(function(exp)
            return not exp
        end),
        padding = { top = 12, bottom = 10 },
        spacing = 2,
        accessible_name = "Open calendar",
        on_click = function(r)
            ui_state.toggle_popup("calendar", r)
        end,
        children = {
            text {
                content = hour_text,
                font = theme.font.mono,
                font_size = theme.font.md,
                line_height = 1.0,
                foreground = theme.color("sidebarForeground"),
                align_h = "center",
            },
            text {
                content = min_text,
                font = theme.font.mono,
                font_size = theme.font.md,
                line_height = 1.0,
                foreground = theme.color("sidebarForeground"),
                align_h = "center",
            },
            text {
                content = period_text,
                visible = is_12h,
                font = theme.font.mono,
                font_size = theme.font.md,
                line_height = 1.0,
                foreground = theme.color("sidebarForeground"),
                opacity = 0.3,
                align_h = "center",
            },
            rect {
                width = 16,
                height = 1,
                margin = { top = 6, bottom = 6 },
                align_h = "center",
                background = theme.color("sidebarDivider"),
            },
            text {
                content = weekday_two,
                font = theme.font.mono,
                font_size = theme.font.md,
                line_height = 1.0,
                foreground = theme.color("sidebarForeground"),
                opacity = 0.5,
                align_h = "center",
            },
            text {
                content = day_padded,
                font = theme.font.mono,
                font_size = theme.font.md,
                line_height = 1.0,
                foreground = theme.color("sidebarForeground"),
                align_h = "center",
            },
            rect {
                width = 16,
                height = 1,
                margin = { top = 6, bottom = 4 },
                align_h = "center",
                visible = has_weather,
                background = theme.color("sidebarDivider"),
            },
            text {
                content = weather_summary:map(function(info)
                    return info and info.temp or ""
                end),
                visible = has_weather,
                font = theme.font.mono,
                font_size = theme.font.xs,
                foreground = theme.color("sidebarForeground"),
                opacity = 0.75,
                align_h = "center",
            },
            rect {
                width = 16,
                height = 1,
                margin = { top = 6, bottom = 4 },
                align_h = "center",
                visible = has_battery,
                background = theme.color("sidebarDivider"),
            },
            -- 32x32 battery indicator tile (`battery/Indicator.qml`).
            rect {
                width = 32,
                height = 32,
                radius = 8,
                visible = has_battery,
                align_h = "center",
                background = battery_state:map(function(bat)
                    return bat.low and theme.with_opacity(bat.low_color, 0.1) or theme.transparent
                end),
                accessible_name = "Open battery",
                on_click = function(r)
                    ui_state.toggle_popup("battery", r)
                end,
                children = {
                    rect {
                        width = 16,
                        height = 16,
                        align_h = "center",
                        align_v = "center",
                        children = {
                            icon {
                                name = icons.asset.battery_outline,
                                size = 16,
                                foreground = computed({ battery_state, battery_color, theme.current },
                                    function(bat, col, palette)
                                        return (bat.low or bat.charging) and col or palette.text
                                    end),
                            },
                            -- Continuous vertical fill inside the 16x16 battery outline.
                            rect {
                                width = 4,
                                height = battery_state:map(function(bat)
                                    return math.max(0, math.floor(9 * bat.percent / 100 + 0.5))
                                end),
                                align_v = "end",
                                margin = { left = 6, bottom = 3 },
                                background = battery_color,
                            },
                            image {
                                source = icons.asset.battery_bolt,
                                width = 5,
                                height = 10,
                                fit = "contain",
                                visible = battery_state:map(function(bat)
                                    return bat.charging
                                end),
                                margin = { left = 12, top = 1 },
                            },
                        },
                    },
                },
            },
        },
    }

    return card {
        id = "pond_clock_" .. output,
        margin = { left = theme.sidebar.outer_margin },
        width = expanded:map(function(exp)
            return exp and theme.sidebar.expanded_width or theme.sidebar.collapsed_width
        end),
        radius = expanded:map(function(exp)
            return exp and 12 or theme.sidebar.card_radius
        end),
        hover = card_hover,
        hoverable = has_battery:map(function(present)
            return not present
        end),
        animate = {
            width = ui_state.sidebar_width_motion,
            height = ui_state.sidebar_height_motion(),
            radius = ui_state.sidebar_width_motion,
        },
        children = { expanded_view, collapsed_view },
    }
end
