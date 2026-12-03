-- Pond side calendar popup (`calendar/{Card,Window}.qml`) + weather summary & forecast.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local displays = require("lib.displays")
local ui_state = require("lib.ui_state")
local disclosure = require("lib.disclosure")
local weather = require("lib.weather")
local scrim = require("components.scrim")
local icon_button = require("components.icon_button")

local KIND = "calendar"
local open = ui_state.popup_showing(KIND)
local month_offset = disclosure.state("pond_calendar_month_offset", 0)

local DAY_NAMES = { "Mo", "Tu", "We", "Th", "Fr", "Sa", "Su" }

local function degrees(value)
    return string.format("%d°", math.floor((value or 0) + 0.5))
end

local function has_daily(daily)
    return type(daily) == "table" and type(daily.time) == "table" and #daily.time >= 2
end

-- Build a Monday-first month grid with leading/trailing days and current-week row index.
local function build_month(today_ts, offset)
    local today = os.date("*t", today_ts)
    local first_ts = os.time({ year = today.year, month = today.month + offset, day = 1, hour = 12 })
    local first = os.date("*t", first_ts)
    local lead = (first.wday + 5) % 7
    local days_in_month = os.date("*t", os.time({ year = first.year, month = first.month + 1, day = 0, hour = 12 })).day
    local prev_days = os.date("*t", os.time({ year = first.year, month = first.month, day = 0, hour = 12 })).day
    local weeks = math.ceil((lead + days_in_month) / 7)
    local is_current_month = first.year == today.year and first.month == today.month
    local current_week = is_current_month and math.floor((lead + today.day - 1) / 7) or -1

    local rows = {}
    for w = 0, weeks - 1 do
        local cells = {}
        for c = 1, 7 do
            local idx = w * 7 + c - lead
            local day_num, in_month
            if idx < 1 then
                day_num, in_month = prev_days + idx, false
            elseif idx > days_in_month then
                day_num, in_month = idx - days_in_month, false
            else
                day_num, in_month = idx, true
            end
            cells[c] = {
                day = day_num,
                in_month = in_month,
                is_today = is_current_month and in_month and day_num == today.day,
                key = tostring(w) .. "_" .. tostring(c),
            }
        end
        rows[w + 1] = {
            is_current_week = w == current_week,
            cells = cells,
        }
    end

    local title = tostring(os.date("%B, %Y", first_ts))
    return {
        title = title,
        is_current_month = is_current_month,
        rows = rows,
    }
end

local month_data = computed({ util.today, month_offset }, build_month)

local function nav_button(id, asset, size, label, visible_sig, on_click)
    local btn_hover = hover("pond_cal_nav_" .. id)
    return rect {
        width = 24,
        height = 24,
        radius = 4,
        visible = visible_sig,
        hover = btn_hover,
        cursor = "pointer",
        background = btn_hover:map(function(hovered)
            return hovered and theme.calendar_day_hover or theme.transparent
        end),
        animate = { background = { duration = theme.panel.control_duration, easing = "out_cubic" } },
        accessible_name = label,
        on_click = on_click,
        children = {
            image {
                source = asset,
                width = size,
                height = size,
                fit = "contain",
                align_h = "center",
                align_v = "center",
            },
        },
    }
end

-- Hover fill on every cell, today included: on at once, off over 150 ms OutCubic (`calendar/Card.qml:130-156`).
local function day_cell(cell)
    local cell_hover = hover("pond_cal_day_" .. cell.key)
    return rect {
        width = "fill",
        height = 36,
        radius = 8,
        hover = cell_hover,
        background = cell.is_today and theme.color("todayFill") or theme.transparent,
        children = {
            rect {
                width = "fill",
                height = "fill",
                radius = 8,
                hittable = false,
                background = theme.calendar_day_hover,
                opacity = util.choose(cell_hover, 1, 0),
                animate = cell_hover:map(function(hovered)
                    return not hovered and { opacity = { duration = 150, easing = "out_cubic" } } or {}
                end),
            },
            text {
                content = tostring(cell.day),
                font = theme.font.body,
                font_size = theme.font.md,
                font_weight = 400,
                foreground = cell.is_today and theme.calendar_today_fg or theme.color("text"),
                opacity = cell.in_month and 1 or 0.3,
                align_h = "center",
                align_v = "center",
            },
        },
    }
end

local weekday_header = {}
for i, name in ipairs(DAY_NAMES) do
    weekday_header[i] = text {
        content = name,
        width = "fill",
        text_align = "center",
        font = theme.font.body,
        font_size = theme.font.md,
        font_weight = 400,
        foreground = theme.color("text"),
        opacity = 0.5,
    }
end

local calendar_grid = column {
    width = "fill",
    spacing = 2,
    children = month_data:map(function(model)
        local out = {}
        for i, week in ipairs(model.rows) do
            local cells = {}
            for c, cell in ipairs(week.cells) do
                cells[c] = day_cell(cell)
            end
            out[i] = row {
                width = "fill",
                height = 36,
                spacing = 2,
                radius = 8,
                background = week.is_current_week and theme.color("weekFill") or theme.transparent,
                children = cells,
            }
        end
        return out
    end),
}

-- Weather summary & 3-day outlook below the calendar grid.
local weather_ready = weather.daily:map(has_daily)

local forecast_strip = weather.daily:map(function(daily)
    if not has_daily(daily) then
        return {}
    end
    local count = #daily.time
    local indices = {}
    -- `past_days=1` puts Today at index 2; show Today + next 2 days.
    for idx = 2, math.min(4, count) do
        indices[#indices + 1] = idx
    end
    local tiles = {}
    for pos, idx in ipairs(indices) do
        local code = math.floor((daily.weathercode or {})[idx] or -1)
        local label = pos == 1 and "Today" or weather.weekday((daily.time or {})[idx])
        local hi = degrees((daily.temperature_2m_max or {})[idx])
        local lo = degrees((daily.temperature_2m_min or {})[idx])
        tiles[pos] = column {
            width = "fill",
            padding = { top = 6, bottom = 6, left = 4, right = 4 },
            spacing = 2,
            radius = 8,
            background = pos == 1 and theme.color("weekFill") or theme.color("controlFill"),
            children = {
                text {
                    content = label,
                    font = theme.font.body,
                    font_size = theme.font.xs,
                    font_weight = 500,
                    foreground = theme.color("text"),
                    opacity = pos == 1 and 0.9 or 0.6,
                    align_h = "center",
                },
                text {
                    content = weather.glyph(code),
                    font_size = theme.font.label,
                    foreground = theme.color("text"),
                    align_h = "center",
                },
                row {
                    spacing = 4,
                    align_h = "center",
                    children = {
                        text {
                            content = hi,
                            font = theme.font.body,
                            font_size = theme.font.xs,
                            font_weight = 600,
                            foreground = theme.color("text"),
                        },
                        text {
                            content = lo,
                            font = theme.font.body,
                            font_size = theme.font.xs,
                            foreground = theme.color("text"),
                            opacity = 0.5,
                        },
                    },
                },
            },
        }
    end
    return tiles
end)

local weather_section = column {
    width = "fill",
    spacing = 8,
    padding = { left = 14, right = 14, top = 10, bottom = 12 },
    children = {
        row {
            width = "fill",
            spacing = 8,
            align_v = "center",
            children = {
                text {
                    content = weather.code:map(function(code)
                        return code >= 0 and weather.glyph(code) or icons.weather_cloud
                    end),
                    font_size = 18,
                    foreground = theme.color("text"),
                    align_v = "center",
                },
                column {
                    width = "fill",
                    spacing = 1,
                    children = {
                        row {
                            spacing = 6,
                            align_v = "center",
                            children = {
                                text {
                                    content = computed({ weather_ready, weather.failed, weather.temperature },
                                        function(ready, failed, temp)
                                            if not ready then
                                                return failed and "Weather unavailable" or "Loading weather…"
                                            end
                                            return degrees(temp)
                                        end),
                                    font = theme.font.body,
                                    font_size = theme.font.md,
                                    font_weight = 600,
                                    foreground = theme.color("text"),
                                    align_v = "center",
                                },
                                text {
                                    content = computed({ weather_ready, weather.code }, function(ready, code)
                                        return ready and weather.info(code).desc or ""
                                    end),
                                    width = "fill",
                                    elide = "end",
                                    font = theme.font.body,
                                    font_size = theme.font.xs,
                                    foreground = theme.color("text"),
                                    opacity = 0.65,
                                    align_v = "center",
                                },
                            },
                        },
                        text {
                            content = computed({ weather_ready, weather.location, weather.updated_at, util.minute },
                                function(ready, loc, at, min_tick)
                                    if not ready then
                                        return ""
                                    end
                                    local place = loc and loc.place_name or ""
                                    local ago = weather.time_ago(at, min_tick * 60)
                                    if place ~= "" and ago ~= "" then
                                        return place .. " · " .. ago
                                    end
                                    return place ~= "" and place or ago
                                end),
                            visible = weather_ready,
                            width = "fill",
                            elide = "end",
                            font = theme.font.body,
                            font_size = theme.font.xs,
                            foreground = theme.color("text"),
                            opacity = 0.45,
                        },
                    },
                },
                icon_button {
                    id = "cal_weather_refresh",
                    width = 24,
                    height = 24,
                    radius = 6,
                    icon = icons.asset.rotate,
                    icon_size = 13,
                    resting_opacity = 0.6,
                    accessible_name = "Refresh weather",
                    on_click = weather.refresh,
                },
            },
        },
        row {
            width = "fill",
            spacing = 6,
            visible = weather_ready,
            children = forecast_strip,
        },
    },
}

local calendar_card = rect {
    id = "pond_calendar_card",
    width = 264,
    align_h = "start",
    align_v = "start",
    margin = { left = theme.sidebar.outer_margin, top = theme.sidebar.outer_margin },
    radius = theme.panel.radius,
    clip = "rounded",
    compositor_blur = theme.translucent,
    border_width = 1,
    border_color = theme.panel_border("panelBorder"),
    shadows = theme.front_shadows,
    cursor = "default",
    on_click = function() end,
    accessible_name = "Calendar",
    autofocus = true,
    focus_ring = false,
    on_key = function(key)
        if key.name == "Page_Up" then
            month_offset:set(month_offset:get() - 1)
            return true
        elseif key.name == "Page_Down" then
            month_offset:set(month_offset:get() + 1)
            return true
        elseif key.name == "Home" then
            month_offset:set(0)
            return true
        end
        return false
    end,
    children = {
        rect {
            width = "fill",
            height = "fill",
            radius = theme.panel.radius,
            background = theme.fill("calendarGradient", "panelSurface"),
            effect = theme.dither_for("calendarGradient"),
            hittable = false,
        },
        column {
            width = "fill",
            children = {
                -- Header row: Month, Year + Return / Prev / Next buttons at y 13-37 (`calendar/Card.qml:49-80`).
                row {
                    width = "fill",
                    height = 37,
                    padding = { left = 18, right = 12, top = 13 },
                    align_v = "center",
                    children = {
                        text {
                            content = month_data:map(function(m) return m.title end),
                            margin = { top = 2 },
                            font = theme.font.body,
                            font_size = theme.font.md,
                            font_weight = 500,
                            foreground = theme.color("text"),
                            align_v = "center",
                        },
                        rect { width = "fill" },
                        row {
                            spacing = 0,
                            align_v = "center",
                            children = {
                                nav_button("today", icons.asset.nav_return, 14, "Return to today",
                                    month_data:map(function(m) return not m.is_current_month end),
                                    function() month_offset:set(0) end),
                                nav_button("prev", icons.asset.nav_chevron_up, 24, "Previous month",
                                    true, function() month_offset:set(month_offset:get() - 1) end),
                                nav_button("next", icons.asset.nav_chevron_down, 24, "Next month",
                                    true, function() month_offset:set(month_offset:get() + 1) end),
                            },
                        },
                    },
                },
                -- Weekday column headings; the grid starts at y 76 (`calendar/Card.qml:88,118`).
                row {
                    width = "fill",
                    height = 39,
                    padding = { left = 10, right = 10, top = 16 },
                    spacing = 2,
                    children = weekday_header,
                },
                -- Month grid.
                rect {
                    width = "fill",
                    padding = { left = 10, right = 10, bottom = 10 },
                    children = { calendar_grid },
                },
                -- Divider + weather block.
                rect {
                    width = 236,
                    height = 1,
                    margin = { left = 14 },
                    background = theme.color("outline"),
                },
                weather_section,
            },
        },
    },
}

-- On the focused output's sidebar (`shell.qml:102`), one panel per output (`lib/displays.lua`).
return displays.each_output(function(name)
    return panel {
        id = name and "pond_calendar_popup_" .. name or "pond_calendar_popup",
        namespace = "mantle-pond-calendar",
        layer = "overlay",
        output = name or "active",
        anchor = { top = true, bottom = true, left = true, right = true },
        exclusive_zone = false,
        -- Back over the sidebar's `window_gap`, so cards keep Pond's x.
        margin = { left = -theme.sidebar.window_gap },
        width = "fill",
        height = "fill",
        -- Shown and hidden at once, as Pond's window (`calendar/Window.qml:14`).
        visible = displays.on_target(name, open),
        keyboard_interactivity = "on_demand",
        on_escape = ui_state.close_popup,
        child = rect {
            width = "fill",
            height = "fill",
            children = {
                scrim {
                    showing = open,
                    transparent = true,
                    on_dismiss = ui_state.close_popup,
                },
                calendar_card,
            },
        },
    }
end)
