-- Pond notification center popup (`notifications/{CenterWindow,Card,CloseButton,Style}.qml`)
-- with per-app grouping, Clear all, DND toggle, action buttons, and inline reply.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local displays = require("lib.displays")
local ui_state = require("lib.ui_state")
local notifications = require("lib.notifications")
local notif_state = require("lib.notification_state")
local scrim = require("components.scrim")
local notification_card = require("components.notification_card")

local KIND = "notifications"
local open = ui_state.popup_showing(KIND)
local list_hover = hover("pond_notif_center_list")

open:on_change(function(showing)
    if showing then
        notif_state.open_history()
    else
        notif_state.mark_popups_seen()
        mantle.notifications:hold_expiry(0)
    end
end)

local function feed_of(inbox)
    return (inbox and inbox.feed) or {}
end

local function clear_all()
    for _, n in ipairs(feed_of(mantle.notifications:get())) do
        mantle.notifications:dismiss(n.id)
    end
end

local function toggle_dnd()
    local inbox = mantle.notifications:get()
    if inbox then
        mantle.notifications:set_dnd(not inbox.dnd)
    end
end

action("notifications.dnd", toggle_dnd)
action("notifications.clear", clear_all)

-- Flattened grouped notification rows so per-app stacks expand cleanly inside one scrollable list.
local history_model = computed({ mantle.notifications, mantle.applications, notif_state.expanded_groups },
    function(inbox, apps, expanded_map)
        local groups = notifications.group_notifications(feed_of(inbox), apps, { history = true })
        local count = 0
        local rows = {}
        for g_idx, group in ipairs(groups) do
            count = count + #group.items
            local is_expanded = (expanded_map or {})[group.key] == true
            local limit = is_expanded and #group.items or 1
            for i = 1, limit do
                local n = group.items[i]
                local is_last_in_group = i == limit
                local is_last_overall = g_idx == #groups and is_last_in_group
                rows[#rows + 1] = {
                    slot = #rows + 1,
                    key = "nc:" .. tostring(n.id) .. ":" .. tostring(n.timestamp),
                    notification = n,
                    app_icon = group.app_icon,
                    app_name = group.app_name,
                    group_key = group.key,
                    more_count = (i == 1 and #group.items > 1) and (#group.items - 1) or 0,
                    expanded = is_expanded,
                    show_divider = not is_last_overall,
                }
            end
        end
        return { count = count, rows = rows, dnd = inbox and inbox.dnd == true or false }
    end, { count = 0, rows = {}, dnd = false })

-- The centre closes once its history empties, Clear all included (`State.qml:62-65`).
history_model:map(function(m) return m.count end):on_change(function(count)
    if count == 0 and open:get() then
        ui_state.close_popup()
    end
end)

local clear_hover = hover("pond_nc_clear_all")
local dnd_hover = hover("pond_nc_dnd")
local panel_anim = { duration = theme.notifications.panel_duration, easing = theme.notifications.ease }
local MAX_HEIGHT = 647
local screen_geo = geometry("pond_nc_screen")
local panel_geo = geometry("pond_nc_panel")
local list_geo = geometry("pond_nc_list")
local list_scroll = scroll("pond_notif_center_scroll")

-- Centred on the sidebar's notifications row, clamped to the screen, pinned at the top once full
-- height (`CenterWindow.qml:124-128`).
local card_margin = computed({ geometry("pond_notif_anchor"), screen_geo, panel_geo }, function(anchor, screen, panel)
    local margin = theme.sidebar.outer_margin
    local h = panel and panel.height or 0
    local top = margin
    if h < MAX_HEIGHT and anchor and anchor.height > 0 then
        top = math.max(margin, anchor.y + anchor.height / 2 - h / 2)
        if screen and screen.height > 0 then
            top = math.max(margin, math.min(top, screen.height - margin - h))
        end
    end
    return { left = margin, top = math.floor(top) }
end, { left = theme.sidebar.outer_margin, top = theme.sidebar.outer_margin })

-- One floating close for the hovered row, outside the list viewport so the first row's close
-- is not cut (`CenterWindow.qml:305-332`). It keeps its row while the pointer is on it.
local hovered_row = state("pond_nc_hovered_row", "")
local float_hover = hover("pond_nc_float_close")
local row_notification = {}
-- ponytail: rows past SLOTS get no floating close; raise it if the history cap grows.
local SLOTS = 64
local slot_geos = {}
for i = 1, SLOTS do
    slot_geos[i] = geometry("pond_nc_slot_" .. i)
end
local last_row = ""
local close_target = computed({ hovered_row, float_hover }, function(id, on_close)
    if id ~= "" then
        last_row = id
    end
    return (id ~= "" or on_close) and last_row or ""
end, "")

local center_card = rect {
    id = "pond_notif_center_card",
    width = 288,
    align_h = "start",
    align_v = "start",
    margin = card_margin,
    clip = "none",
    opacity = open:map(function(is_open) return is_open and 1 or 0 end),
    translate = open:map(function(is_open) return { x = is_open and 0 or -4, y = 0 } end),
    animate = {
        opacity = panel_anim,
        translate = panel_anim,
    },
    children = {
        -- 280px visual glass panel (8px narrower on right so floating 24x24 close buttons overhang cleanly).
        rect {
            width = 280,
            max_height = MAX_HEIGHT,
            geometry = panel_geo,
            radius = theme.panel.radius,
            clip = "none",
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
                    clip = "rounded",
                    background = theme.fill("panelGradient", "panelSurface"),
                    effect = theme.dither_for("panelGradient"),
                    hittable = false,
                },
                column {
                    width = 288,
                    clip = "none",
                    children = {
                        -- Header: "<N> Notifications" + DND toggle + "Clear all".
                        row {
                            width = 280,
                            height = 60,
                            padding = { left = 16, right = 16 },
                            spacing = 8,
                            align_v = "center",
                            children = {
                                text {
                                    content = history_model:map(function(m)
                                        return m.count > 0 and (tostring(m.count) .. " Notifications") or "Notifications"
                                    end),
                                    width = "fill",
                                    elide = "end",
                                    font = theme.font.title,
                                    font_size = theme.font.heading,
                                    font_weight = 400,
                                    foreground = theme.color("notificationTitle"),
                                    align_v = "center",
                                },
                                rect {
                                    width = 26,
                                    height = 26,
                                    radius = 6,
                                    align_v = "center",
                                    hover = dnd_hover,
                                    background = computed({ history_model, dnd_hover, theme.current },
                                        function(m, hovered, palette)
                                            if m.dnd then
                                                return theme.with_opacity(palette.accent, 0.2)
                                            end
                                            return hovered and palette.notificationHover or theme.transparent
                                        end),
                                    accessible_name = "Toggle Do Not Disturb",
                                    on_click = toggle_dnd,
                                    children = {
                                        text {
                                            content = history_model:map(function(m)
                                                return m.dnd and icons.bell_off or icons.bell
                                            end),
                                            font_size = 13,
                                            foreground = computed({ history_model, theme.current }, function(m, palette)
                                                return m.dnd and palette.accent or palette.notificationText
                                            end),
                                            opacity = history_model:map(function(m) return m.dnd and 1 or 0.6 end),
                                            align_h = "center",
                                            align_v = "center",
                                        },
                                    },
                                },
                                rect {
                                    height = 26,
                                    padding = { left = 6, right = 6 },
                                    radius = 6,
                                    align_v = "center",
                                    visible = history_model:map(function(m) return m.count > 0 end),
                                    hover = clear_hover,
                                    cursor = "pointer",
                                    accessible_name = "Clear all notifications",
                                    on_click = clear_all,
                                    children = {
                                        text {
                                            content = "Clear all",
                                            font = theme.font.body,
                                            font_size = theme.font.md,
                                            font_weight = 500,
                                            foreground = theme.color("notificationText"),
                                            opacity = clear_hover:map(function(h) return h and 1 or 0.5 end),
                                            align_v = "center",
                                            animate = { opacity = { duration = theme.sidebar.hover_duration, easing = "out_cubic" } },
                                        },
                                    },
                                },
                            },
                        },
                        rect {
                            width = 248,
                            height = 1,
                            margin = { left = 16 },
                            background = theme.notification_divider,
                        },
                        list {
                            width = 288,
                            max_height = 580,
                            geometry = list_geo,
                            scroll = list_scroll,
                            hover = list_hover,
                            on_hover = function(hovered)
                                mantle.notifications:hold_expiry(hovered and 300 or 0)
                            end,
                            items = history_model:map(function(m) return m.rows end),
                            key = function(entry) return entry.key end,
                            each = function(entry)
                                local n = entry.notification
                                row_notification[entry.key] = n.id
                                local card = notification_card {
                                    id = "nc_" .. tostring(n.id),
                                    notification = n,
                                    app_icon = entry.app_icon or "",
                                    app_name = entry.app_name or "",
                                    group_key = entry.group_key,
                                    more_count = entry.more_count,
                                    expanded = entry.expanded,
                                    show_divider = entry.show_divider,
                                    on_click = function()
                                        notif_state.activate(n)
                                    end,
                                    close_hover = computed({ close_target, float_hover }, function(id, on)
                                        return on and id == entry.key
                                    end),
                                    on_hover = function(on)
                                        if on then
                                            hovered_row:set(entry.key)
                                        elseif hovered_row:get() == entry.key then
                                            hovered_row:set("")
                                        end
                                    end,
                                }
                                return rect { geometry = slot_geos[entry.slot], children = { card } }
                            end,
                        },
                        text {
                            content = history_model:map(function(m)
                                return m.dnd and "Do not disturb is on" or "No notifications"
                            end),
                            visible = history_model:map(function(m) return m.count == 0 end),
                            width = 280,
                            padding = { top = 28, bottom = 28 },
                            text_align = "center",
                            font = theme.font.body,
                            font_size = theme.font.md,
                            foreground = theme.color("notificationText"),
                            opacity = 0.5,
                        },
                    },
                },
            },
        },
    },
}

local shown = util.linger(open, theme.notifications.panel_duration)

-- With 2+ notifications the close sits 8 px above its row's top, else 16 px below it; hidden once
-- it would leave the list viewport. Row rects include the scroll offset.
local function place_of(id, list, m, geos)
    for i, entry in ipairs(m.rows) do
        local geo = entry.key == id and geos[i]
        if geo and geo.height > 0 and list then
            local y = geo.y + (m.count >= 2 and -8 or 16)
            if y >= list.y - 8 and y <= list.y + list.height - theme.notifications.close_size then
                return { left = list.x + 264, top = y }
            end
        end
    end
end
local place_sources = { close_target, list_geo, history_model }
for i = 1, SLOTS do
    place_sources[#place_sources + 1] = slot_geos[i]
end
local float_place = computed(place_sources, function(id, list, m, ...)
    return place_of(id, list, m, { ... })
end)
-- Keep the last spot while the close fades out, never jumping to the corner.
local last_place = { left = 0, top = 0 }

local float_close = notification_card.close_button {
    hover = float_hover,
    shown = computed({ float_place, open }, function(place, is_open) return place ~= nil and is_open end),
    margin = float_place:map(function(place)
        last_place = place or last_place
        return last_place
    end),
    on_click = function()
        local id = row_notification[close_target:get()]
        if id then
            mantle.notifications:dismiss(id)
        end
    end,
}

-- On the focused output's sidebar (`shell.qml:102`), one panel per output (`lib/displays.lua`).
return displays.each_output(function(name)
    return panel {
        id = name and "pond_notification_center" .. "_" .. name or "pond_notification_center",
        namespace = "mantle-pond-notification-center",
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
                scrim {
                    showing = open,
                    transparent = true,
                    on_dismiss = ui_state.close_popup,
                },
                center_card,
                float_close,
            },
        },
    }
end)
