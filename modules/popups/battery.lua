-- Pond side battery & power profile popup (`battery/{Card,Window,PowerProfileButton,State}.qml`).
local theme = require("config.theme")
local icons = require("config.icons")
local displays = require("lib.displays")
local ui_state = require("lib.ui_state")
local disclosure = require("lib.disclosure")
local scrim = require("components.scrim")

local KIND = "battery"
local open = ui_state.popup_showing(KIND)
local hovered_profile = disclosure.state("pond_battery_hovered_profile", "")

local PROFILES = {
    {
        id = "power-saver",
        name = "Eco",
        icon = icons.asset.battery_eco,
        active_icon = icons.asset.battery_eco_active,
        accent = theme.profile_eco,
    },
    {
        id = "balanced",
        name = "Balanced",
        icon = icons.asset.battery_balanced,
        active_icon = icons.asset.battery_balanced_active,
        accent = theme.profile_balanced,
    },
    {
        id = "performance",
        name = "Performance",
        icon = icons.asset.battery_performance,
        active_icon = icons.asset.battery_performance_active,
        accent = theme.profile_performance,
    },
}

local function format_duration(seconds)
    if not seconds or seconds <= 0 then
        return ""
    end
    local minutes = math.floor(seconds / 60 + 0.5)
    local hours = math.floor(minutes / 60)
    local rem = minutes % 60
    if hours > 0 then
        return string.format("%dh %dm", hours, rem)
    end
    return string.format("%dm", minutes)
end

local power_model = computed({ mantle.battery, mantle.power }, function(bat, pwr)
    local present = bat ~= nil and bat.present == true
    local percent = present and math.max(0, math.min(100, math.floor((bat.percent or 0) + 0.5))) or 100
    local is_charging = present and bat.state == "charging"
    local on_mains = (pwr ~= nil and pwr.on_battery == false)
        or (present and (bat.state == "charging" or bat.state == "fully_charged" or bat.state == "pending_charge"))
    local rate = pwr and pwr.energy_rate or 0
    local remaining = ""
    if present then
        if is_charging and bat.time_to_full and bat.time_to_full > 0 then
            remaining = format_duration(bat.time_to_full) .. " to full"
        elseif not is_charging and bat.time_to_empty and bat.time_to_empty > 0 then
            remaining = format_duration(bat.time_to_empty) .. " left"
        elseif bat.health ~= nil then
            remaining = string.format("Health %d%%", bat.health)
        end
    end
    local available = {}
    for _, name in ipairs((pwr and pwr.profiles) or {}) do
        available[name] = true
    end
    local active_profile = pwr and pwr.active_profile or ""
    local active_label = ""
    for _, p in ipairs(PROFILES) do
        if p.id == active_profile then
            active_label = p.name
            break
        end
    end
    return {
        present = present,
        percent = percent,
        charging = is_charging,
        on_mains = on_mains,
        status = not present and "On AC"
            or is_charging and "Charging"
            or (bat.state == "pending_charge" and "Plugged in" or "Charged"),
        rate = rate,
        remaining = remaining,
        health = present and bat.health or nil,
        peripherals = (bat and bat.peripherals) or {},
        available = available,
        active_profile = active_profile,
        active_label = active_label,
    }
end, {
    present = false,
    percent = 100,
    charging = false,
    on_mains = true,
    status = "On AC",
    rate = 0,
    remaining = "",
    peripherals = {},
    available = {},
    active_profile = "",
    active_label = "",
})

local function profile_button(spec)
    local btn_hover = hover("pond_bat_profile_" .. spec.id)

    local is_selected = power_model:map(function(m)
        return m.active_profile == spec.id
    end)
    local is_available = power_model:map(function(m)
        return m.available[spec.id] == true
    end)

    -- Fixed white fills, no fade (`battery/Card.qml:146-150`).
    local bg = computed({ is_selected, is_available, btn_hover }, function(sel, avail, hovered)
        if sel then
            return theme.with_opacity(spec.accent, 0.1)
        end
        return theme.rgba_hex(1, 1, 1, (avail and hovered) and 0.12 or 0.08)
    end)

    local glyph_opacity = computed({ is_selected, is_available, btn_hover }, function(sel, avail, hovered)
        if not avail then
            return 0.2
        end
        return (sel or hovered) and 1 or 0.6
    end)

    return rect {
        width = 76,
        height = 40,
        radius = 8,
        hover = btn_hover,
        on_hover = function(hovered)
            if hovered and is_available:get() then
                hovered_profile:set(spec.name)
            elseif hovered_profile:get() == spec.name then
                hovered_profile:set("")
            end
        end,
        background = bg,
        cursor = is_available:map(function(avail) return avail and "pointer" or "default" end),
        accessible_name = spec.name .. " power profile",
        on_click = function()
            if is_available:get() then
                mantle.power:set_profile(spec.id)
            end
        end,
        children = {
            image {
                source = is_selected:map(function(sel)
                    return sel and spec.active_icon or spec.icon
                end),
                width = 20,
                height = 20,
                fit = "contain",
                opacity = glyph_opacity,
                align_h = "center",
                align_v = "center",
            },
        },
    }
end

local profile_buttons = {}
for i, spec in ipairs(PROFILES) do
    profile_buttons[i] = profile_button(spec)
end

local has_peripherals = power_model:map(function(m)
    return #m.peripherals > 0
end)

local battery_card = rect {
    id = "pond_battery_card",
    width = 280,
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
    children = {
        rect {
            width = "fill",
            height = "fill",
            radius = theme.panel.radius,
            background = theme.fill("panelGradient", "panelSurface"),
            effect = theme.dither_for("panelGradient"),
            hittable = false,
        },
        column {
            width = "fill",
            padding = 20,
            spacing = 12,
            children = {
                -- Header row: "Battery" / "Power" + charging status badge.
                row {
                    width = "fill",
                    align_v = "center",
                    children = {
                        text {
                            content = power_model:map(function(m)
                                return m.present and "Battery" or "Power"
                            end),
                            font = theme.font.body,
                            font_size = theme.font.md,
                            font_weight = 500,
                            foreground = theme.color("sidebarForeground"),
                            opacity = 0.7,
                        },
                        rect { width = "fill" },
                        row {
                            visible = power_model:map(function(m) return m.on_mains end),
                            spacing = 6,
                            align_v = "center",
                            children = {
                                image {
                                    source = icons.asset.battery_bolt,
                                    width = 6,
                                    height = 12,
                                    fit = "contain",
                                    align_v = "center",
                                },
                                text {
                                    content = power_model:map(function(m) return m.status end),
                                    font = theme.font.body,
                                    font_size = theme.font.md,
                                    font_weight = 500,
                                    foreground = theme.battery_charging,
                                    align_v = "center",
                                },
                            },
                        },
                    },
                },
                -- Big percent + wattage/time-remaining (shown when a system battery is present).
                row {
                    width = "fill",
                    visible = power_model:map(function(m) return m.present end),
                    align_v = "center",
                    children = {
                        text {
                            content = power_model:map(function(m) return tostring(m.percent) .. "%" end),
                            font = theme.font.title,
                            font_size = 39,
                            font_weight = 400,
                            letter_spacing = -1.17,
                            line_height = 1.0,
                            foreground = theme.color("sidebarForeground"),
                        },
                        rect { width = "fill" },
                        column {
                            spacing = 4,
                            children = {
                                row {
                                    visible = power_model:map(function(m) return math.abs(m.rate or 0) >= 0.1 end),
                                    spacing = 4,
                                    align_h = "end",
                                    align_v = "center",
                                    children = {
                                        image {
                                            source = icons.asset.battery_plus,
                                            visible = power_model:map(function(m) return m.charging end),
                                            width = 9,
                                            height = 9,
                                            fit = "contain",
                                            align_v = "center",
                                        },
                                        text {
                                            content = power_model:map(function(m)
                                                return string.format("%dW", math.floor(math.abs(m.rate or 0) + 0.5))
                                            end),
                                            font = theme.font.body,
                                            font_size = theme.font.md,
                                            font_weight = 500,
                                            foreground = computed({ power_model, theme.current }, function(m, palette)
                                                return m.charging and theme.battery_charging or palette
                                                    .sidebarForeground
                                            end),
                                            opacity = power_model:map(function(m) return m.charging and 1 or 0.4 end),
                                        },
                                    },
                                },
                                text {
                                    content = power_model:map(function(m) return m.remaining end),
                                    visible = power_model:map(function(m) return m.remaining ~= "" end),
                                    font = theme.font.body,
                                    font_size = theme.font.md,
                                    font_weight = 500,
                                    foreground = theme.color("sidebarForeground"),
                                    opacity = 0.7,
                                    align_h = "end",
                                },
                            },
                        },
                    },
                },
                -- Charge bar (`240x20`, radius 6).
                rect {
                    width = 240,
                    height = 20,
                    radius = 6,
                    visible = power_model:map(function(m) return m.present end),
                    background = theme.surface_track,
                    children = {
                        rect {
                            width = power_model:map(function(m)
                                return math.floor(240 * m.percent / 100 + 0.5)
                            end),
                            height = "fill",
                            radius = 6,
                            background = computed({ power_model, theme.current }, function(m, palette)
                                return m.on_mains and theme.battery_charge_gradient or palette.sidebarForeground
                            end),
                        },
                    },
                },
                -- Power profile label + active/hovered name.
                row {
                    width = "fill",
                    margin = { top = 4 },
                    align_v = "center",
                    children = {
                        text {
                            content = "Power profile",
                            font = theme.font.body,
                            font_size = theme.font.md,
                            font_weight = 500,
                            foreground = theme.color("sidebarForeground"),
                            opacity = 0.7,
                        },
                        rect { width = "fill" },
                        text {
                            content = computed({ hovered_profile, power_model }, function(hov, m)
                                if hov ~= "" then
                                    return hov
                                end
                                return m.active_label ~= "" and m.active_label or "Unavailable"
                            end),
                            font = theme.font.body,
                            font_size = theme.font.md,
                            font_weight = 500,
                            foreground = theme.color("text"),
                        },
                    },
                },
                -- 3-button profile selector (`Eco` / `Balanced` / `Performance`), 21 px below the
                -- label's cap top (`battery/Card.qml:118,131`).
                row {
                    width = 240,
                    margin = { top = -4 },
                    spacing = 6,
                    children = profile_buttons,
                },
                -- Peripheral batteries (mice, keyboards, headsets) when reported by UPower.
                rect {
                    width = 240,
                    height = 1,
                    visible = has_peripherals,
                    background = theme.color("outline"),
                },
                column {
                    width = "fill",
                    visible = has_peripherals,
                    spacing = 6,
                    children = power_model:map(function(m)
                        local out = {}
                        for i, dev in ipairs(m.peripherals) do
                            local reading = dev.percent ~= nil and string.format("%d%%", dev.percent)
                                or (dev.level or "—")
                            out[i] = row {
                                width = "fill",
                                spacing = 8,
                                align_v = "center",
                                children = {
                                    text {
                                        content = dev.name ~= "" and dev.name or dev.kind,
                                        width = "fill",
                                        elide = "end",
                                        font = theme.font.body,
                                        font_size = theme.font.sm,
                                        foreground = theme.color("text"),
                                        opacity = 0.75,
                                    },
                                    text {
                                        content = reading,
                                        font = theme.font.body,
                                        font_size = theme.font.sm,
                                        font_weight = 600,
                                        foreground = theme.color("text"),
                                    },
                                },
                            }
                        end
                        return out
                    end),
                },
            },
        },
    },
}

-- On the focused output's sidebar (`shell.qml:102`), one panel per output (`lib/displays.lua`).
return displays.each_output(function(name)
    return panel {
        id = name and "pond_battery_popup_" .. name or "pond_battery_popup",
        namespace = "mantle-pond-battery",
        layer = "overlay",
        output = name or "active",
        anchor = { top = true, bottom = true, left = true, right = true },
        exclusive_zone = false,
        -- Back over the sidebar's `window_gap`, so cards keep Pond's x.
        margin = { left = -theme.sidebar.window_gap },
        width = "fill",
        height = "fill",
        -- Pond's `battery/Window.qml` maps and unmaps with no motion.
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
                battery_card,
            },
        },
    }
end)
