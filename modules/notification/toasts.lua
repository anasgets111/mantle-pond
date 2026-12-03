-- Pond transient toast (`notifications/ToastWindow.qml`): the one `notification_state.transient`,
-- shown only while the sidebar is collapsed; expanded, the sidebar card previews it inline.
local theme = require("config.theme")
local util = require("lib.util")
local displays = require("lib.displays")
local ui_state = require("lib.ui_state")
local notifications = require("lib.notifications")
local notif_state = require("lib.notification_state")
local notification_card = require("components.notification_card")

local CRITICAL_POPUP_SECONDS = 60
local SHADOW_PAD = 55
local stack_hover = hover("pond_toast_stack")

local lock_active = mantle.lock:map(function(lock)
    return lock.active == true
end, false)

-- Retire unread critical toasts into history after 60s when not hovered.
mantle.clock:on_change(function(system)
    if stack_hover:get() then
        return
    end
    local seen = notif_state.popup_seen:get()
    for _, n in ipairs((mantle.notifications:get() or {}).feed or {}) do
        if n.urgency == "critical" and not seen[notifications.notification_key(n)]
            and system.time - (n.timestamp or system.time) >= CRITICAL_POPUP_SECONDS then
            notif_state.hide_popup(n)
        end
    end
end)

local visible_toasts = computed({ notif_state.transient, ui_state.sidebar_expanded, lock_active, mantle.applications },
    function(n, expanded, locked, apps)
        if not n or expanded or locked then
            return {}
        end
        local entry = util.app_entry(apps, n.desktop_entry) or util.app_entry(apps, n.app_name)
        return {
            {
                key = notifications.notification_key(n),
                notification = n,
                app_name = (entry and entry.name) or n.app_name or "",
                app_icon = (entry and entry.icon) or n.app_icon or "",
            },
        }
    end, {})

local function toast_card(item)
    local n = item.notification
    return rect {
        width = 288,
        clip = "none",
        -- `ToastWindow.qml:56,73,77`: fade and slide from -4 px, both ways.
        animate = {
            opacity = { duration = theme.notifications.panel_duration, easing = theme.notifications.ease, from = 0 },
            translate = { duration = theme.notifications.panel_duration, easing = theme.notifications.ease, from = { x = -4, y = 0 } },
            exit = { duration = theme.notifications.panel_duration, easing = theme.notifications.ease, opacity = 0, translate = { x = -4, y = 0 } },
        },
        opacity = 1,
        translate = { x = 0, y = 0 },
        children = {
            notification_card {
                id = "toast_" .. tostring(n.id),
                notification = n,
                app_icon = item.app_icon,
                app_name = item.app_name,
                toast = true,
                on_click = function(_, button)
                    if button == "right" then
                        notif_state.hide_popup(n)
                    else
                        notif_state.activate(n)
                    end
                end,
            },
        },
    }
end

local has_toasts = util.linger(visible_toasts:map(function(items)
    return #items > 0
end), theme.notifications.panel_duration)

-- On the focused output's sidebar (`shell.qml:102`), one panel per output (`lib/displays.lua`).
return displays.each_output(function(name)
    return panel {
        id = name and "pond_notification_toasts" .. "_" .. name or "pond_notification_toasts",
        namespace = "mantle-pond-notification-toast",
        layer = "overlay",
        output = name or "active",
        anchor = { left = true, top = true },
        exclusive_zone = "ignore",
        -- Pad 55 px for the card shadow without moving the card (`ToastWindow.qml:25,37-49`).
        margin = ui_state.sidebar_expanded:map(function(expanded)
            local sidebar = expanded and theme.sidebar.expanded_width or theme.sidebar.collapsed_width
            return { left = 2 * theme.sidebar.outer_margin + sidebar - SHADOW_PAD, top = 0 }
        end),
        padding = { left = SHADOW_PAD, right = SHADOW_PAD, top = theme.sidebar.outer_margin, bottom = SHADOW_PAD },
        visible = displays.on_target(name, has_toasts),
        -- Bound, never stealing keyboard focus on arrival; only takes on_demand while hovered or typing a reply.
        keyboard_interactivity = computed({ stack_hover, notif_state.reply_pending }, function(hovered, pending)
            return (hovered or pending) and "on_demand" or "none"
        end, "none"),
        child = column {
            width = 296,
            clip = "none",
            hover = stack_hover,
            on_hover = function(hovered)
                mantle.notifications:hold_expiry(hovered and 300 or 0)
            end,
            children = {
                list {
                    width = 288,
                    items = visible_toasts,
                    key = function(item) return item.key end,
                    each = toast_card,
                },
            },
        },
    }
end)
