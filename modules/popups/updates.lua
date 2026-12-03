-- Pending updates popup, opened from the sidebar "N updates" badge. Pond has no list: its badge starts
-- `pm -u` and an installs card row shows progress. This keeps Pond's glass card and badge-tinted
-- action, and its Update starts the same run (`lib/updates.lua`), so the badge and toasts follow it.
local theme = require("config.theme")
local util = require("lib.util")
local displays = require("lib.displays")
local ui_state = require("lib.ui_state")
local updates = require("lib.updates")
local scrim = require("components.scrim")

local KIND = "updates"
local open = ui_state.popup_showing(KIND)
local button_hover = hover("pond_updates_install")
local screen_geo = geometry("pond_updates_screen")
local panel_geo = geometry("pond_updates_panel")
local panel_anim = { duration = theme.notifications.panel_duration, easing = theme.notifications.ease }
local MAX_LIST = 420

-- Nothing left to install (a check emptied the list, or a run started elsewhere): nothing to show.
updates.phase:on_change(function(phase)
    if phase ~= "pending" and open:get() then
        ui_state.close_popup()
    end
end)

local packages = mantle.updates:map(function(u)
    return (u and u.packages) or {}
end, {})

-- Centred on the badge, clamped to the screen (`notification_center.lua`).
local card_margin = computed({ geometry("pond_updates_anchor"), screen_geo, panel_geo }, function(anchor, screen, panel)
    local margin = theme.sidebar.outer_margin
    local h = panel and panel.height or 0
    local top = margin
    if anchor and anchor.height > 0 then
        top = anchor.y + anchor.height / 2 - h / 2
        if screen and screen.height > 0 then
            top = math.min(top, screen.height - margin - h)
        end
    end
    return { left = margin, top = math.floor(math.max(margin, top)) }
end, { left = theme.sidebar.outer_margin, top = theme.sidebar.outer_margin })

local function label(content, opts)
    opts.content, opts.font, opts.width = content, opts.font or theme.font.body, "fill"
    opts.elide = opts.elide or "end"
    opts.font_size = opts.font_size or theme.font.md
    opts.foreground = opts.foreground or theme.color("notificationText")
    return text(opts)
end

local card = rect {
    id = "pond_updates_card",
    width = 280,
    align_h = "start",
    align_v = "start",
    margin = card_margin,
    geometry = panel_geo,
    radius = theme.panel.radius,
    clip = "rounded",
    compositor_blur = theme.translucent,
    border_width = 1,
    border_color = theme.panel_border("panelBorder"),
    shadows = theme.front_shadows,
    opacity = open:map(function(is_open) return is_open and 1 or 0 end),
    translate = open:map(function(is_open) return { x = is_open and 0 or -4, y = 0 } end),
    cursor = "default",
    on_click = function() end,
    animate = { opacity = panel_anim, translate = panel_anim },
    children = {
        rect {
            width = "fill",
            height = "fill",
            background = theme.fill("panelGradient", "panelSurface"),
            effect = theme.dither_for("panelGradient"),
            hittable = false,
        },
        column {
            width = "fill",
            children = {
                column {
                    width = "fill",
                    padding = 16,
                    spacing = 4,
                    children = {
                        label(updates.look:map(function(l) return l.title end), {
                            font = theme.font.title,
                            font_size = theme.font.heading,
                            foreground = theme.color("notificationTitle"),
                        }),
                        label(updates.look:map(function(l) return l.detail end), {
                            visible = updates.look:map(function(l) return l.detail ~= "" end),
                            opacity = 0.5,
                        }),
                        label(updates.look:map(function(l) return l.warning end), {
                            visible = updates.look:map(function(l) return l.warning ~= "" end),
                            foreground = theme.status_peach,
                            elide = "none",
                            wrap = "word",
                        }),
                    },
                },
                rect { width = 248, height = 1, margin = { left = 16 }, background = theme.notification_divider },
                list {
                    width = "fill",
                    max_height = MAX_LIST,
                    scroll = scroll("pond_updates_list"),
                    items = packages,
                    key = function(p) return p.name end,
                    each = function(p)
                        return column {
                            width = "fill",
                            padding = { left = 16, right = 16, top = 6, bottom = 6 },
                            spacing = 2,
                            children = {
                                label(p.name, { font_weight = 500 }),
                                label(p.old_version .. " → " .. p.new_version, {
                                    font = theme.font.mono,
                                    font_size = theme.font.sm,
                                    opacity = 0.5,
                                }),
                            },
                        }
                    end,
                },
                -- Pond's badge as a button (`updates/Badge.qml`): accent text on a 10% accent fill.
                rect {
                    width = "fill",
                    height = 40,
                    margin = 16,
                    radius = 8,
                    visible = computed({ updates.phase, updates.busy }, function(phase, busy)
                        return phase == "pending" and not busy
                    end),
                    hover = button_hover,
                    cursor = "pointer",
                    background = button_hover:map(function(hovered)
                        return theme.with_opacity(theme.update_accent, hovered and 0.2 or 0.1)
                    end),
                    animate = { background = { duration = theme.sidebar.hover_duration, easing = "out_cubic" } },
                    accessible_name = "Update",
                    on_click = function()
                        ui_state.close_popup()
                        updates.install()
                    end,
                    children = {
                        text {
                            content = "Update",
                            align_h = "center",
                            align_v = "center",
                            font = theme.font.body,
                            font_size = theme.font.md,
                            font_weight = 500,
                            foreground = theme.update_accent,
                        },
                    },
                },
            },
        },
    },
}

local shown = util.linger(open, theme.notifications.panel_duration)

-- On the focused output's sidebar (`shell.qml:102`), one panel per output (`lib/displays.lua`).
return displays.each_output(function(name)
    return panel {
        id = name and "pond_updates_popup_" .. name or "pond_updates_popup",
        namespace = "mantle-pond-updates",
        layer = "overlay",
        output = name or "active",
        anchor = { top = true, bottom = true, left = true, right = true },
        exclusive_zone = false,
        -- Back over the sidebar's `window_gap`, so cards keep Pond's x.
        margin = { left = -theme.sidebar.window_gap },
        width = "fill",
        height = "fill",
        visible = displays.on_target(name, shown),
        keyboard_interactivity = "on_demand",
        on_escape = ui_state.close_popup,
        child = rect {
            width = "fill",
            height = "fill",
            geometry = screen_geo,
            children = {
                scrim { showing = open, transparent = true, on_dismiss = ui_state.close_popup },
                card,
            },
        },
    }
end)
