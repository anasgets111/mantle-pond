-- Pond sidebar notifications card (`notifications/SidebarCard.qml` + inline transient preview).
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local ui_state = require("lib.ui_state")
local notifications = require("lib.notifications")
local notif_state = require("lib.notification_state")
local card = require("components.card")

local MAX_RECENT_APPS = 3

local function resolve_app_icon(notification, apps)
    if notification.app_icon and notification.app_icon ~= "" then
        return notification.app_icon
    end
    local entry = util.app_entry(apps, notification.desktop_entry)
        or util.app_entry(apps, notification.app_name)
    return (entry and entry.icon) or ""
end

local function plain_body(notification)
    local parts = {}
    for _, span in ipairs(notification.body or {}) do
        if span.kind == "text" and span.text and span.text ~= "" then
            parts[#parts + 1] = span.text
        end
    end
    local joined = util.trim(table.concat(parts, ""))
    if joined ~= "" then
        return joined
    end
    return notification.summary or ""
end

local function relative_time(timestamp, min_tick)
    local now = min_tick * 60
    local minutes = math.max(0, math.floor((now - (timestamp or now)) / 60))
    if minutes < 1 then
        return "Now"
    elseif minutes < 60 then
        return tostring(minutes) .. "m"
    elseif minutes < 1440 then
        return tostring(math.floor(minutes / 60)) .. "h"
    end
    return tostring(math.floor(minutes / 1440)) .. "d"
end

-- Summary model: history count + up to `MAX_RECENT_APPS` unique app icons.
local summary_model = computed({ mantle.notifications, mantle.applications }, function(inbox, apps)
    local count = 0
    local recent = {}
    local seen = {}
    for _, n in ipairs((inbox and inbox.feed) or {}) do
        if notifications.kept_in_history(n) then
            count = count + 1
            if #recent < MAX_RECENT_APPS then
                local key = notifications.group_key(n)
                if not seen[key] then
                    seen[key] = true
                    local icon_name = resolve_app_icon(n, apps)
                    if icon_name ~= "" then
                        recent[#recent + 1] = { key = key, icon = icon_name, index = #recent + 1 }
                    end
                end
            end
        end
    end
    return { count = count, recent = recent }
end, { count = 0, recent = {} })

local transient_notif = notif_state.transient

---@param output string
---@return Node
return function(output)
    local expanded = ui_state.sidebar_expanded
    local preview_hover = hover("pond_notif_preview_" .. output)
    local close_hover = hover("pond_notif_close_" .. output)

    local is_empty = summary_model:map(function(model)
        return model.count == 0
    end)

    local count_text = summary_model:map(function(model)
        return model.count == 0 and "Notifications" or tostring(model.count)
    end)

    local show_inline = computed({ ui_state.sidebar_layout, transient_notif }, function(exp, item)
        return exp and item ~= false and item ~= nil
    end)
    -- Pond pops the preview in once the eased height passes 0.54, 65 ms in (SidebarCard.qml:15,109-115).
    local preview_shown = computed({ show_inline, delay(show_inline, 65) }, function(now, was)
        return now and was
    end)

    local recent_apps_list = summary_model:map(function(model)
        return model.recent
    end)

    local has_recent = summary_model:map(function(model)
        return model.count > 0 and #model.recent > 0
    end)

    local inline_hovered = computed({ preview_hover, close_hover }, function(p, c)
        return p or c
    end)

    local summary_row = row {
        width = "fill",
        height = theme.sidebar.simple_row_height,
        padding = expanded:map(function(exp)
            return exp and { left = theme.sidebar.row_h_padding, right = 12 } or { left = 0, right = 0 }
        end),
        align_h = expanded:map(function(exp)
            return exp and "start" or "center"
        end),
        align_v = "center",
        spacing = 8,
        -- The notification centre centres on this row, whatever opened it (`Sidebar.qml:23`).
        -- ponytail: one name for every output's sidebar, so the last laid out wins; per-output
        -- names once the `output = "active"` centre can tell which output it is on.
        geometry = geometry("pond_notif_anchor"),
        cursor = is_empty:map(function(empty)
            return empty and "default" or "pointer"
        end),
        accessible_name = "Notifications",
        on_click = function(r)
            if summary_model:get().count > 0 then
                if ui_state.active_popup:get() ~= "notifications" then
                    notif_state.open_history()
                end
                ui_state.toggle_popup("notifications", r)
            end
        end,
        children = {
            -- Bell + label/count.
            row {
                spacing = is_empty:map(function(empty)
                    return empty and 8 or 2
                end),
                align_v = "center",
                opacity = computed({ preview_shown, summary_model }, function(inline, model)
                    return (inline and model.count == 1) and 0.5 or 1
                end),
                children = {
                    image {
                        source = icons.asset.bell,
                        width = theme.notifications.summary_icon_size,
                        height = theme.notifications.summary_icon_size,
                        fit = "contain",
                        align_v = "center",
                        opacity = computed({ is_empty, theme.translucent }, function(empty, translucent)
                            return (empty and not translucent) and 0.88 or 1
                        end),
                    },
                    text {
                        content = count_text,
                        visible = computed({ is_empty, expanded }, function(empty, exp)
                            return (not empty) or exp
                        end),
                        min_width = 14,
                        text_align = "center",
                        font = theme.font.body,
                        font_size = theme.font.md,
                        font_weight = 500,
                        foreground = computed({ is_empty, theme.current }, function(empty, palette)
                            return empty and palette.notificationText or theme.notification_count
                        end),
                        opacity = computed({ is_empty, theme.translucent }, function(empty, translucent)
                            return (empty and not translucent) and 0.6 or 1
                        end),
                        align_v = "center",
                    },
                },
            },
            -- Divider + recent app icons (expanded & non-empty).
            row {
                visible = computed({ expanded, has_recent }, function(exp, has)
                    return exp and has
                end),
                spacing = 8,
                align_v = "center",
                children = {
                    rect {
                        width = 1,
                        height = theme.notifications.summary_icon_size,
                        background = theme.notification_divider,
                        align_v = "center",
                    },
                    list {
                        direction = "horizontal",
                        spacing = 8,
                        align_v = "center",
                        items = recent_apps_list,
                        key = function(item)
                            return item.key
                        end,
                        each = function(item)
                            return icon {
                                name = item.icon,
                                size = theme.notifications.summary_icon_size,
                                opacity = item.index == 1 and 1 or theme.notifications.secondary_icon_opacity,
                                align_v = "center",
                            }
                        end,
                    },
                },
            },
        },
    }

    -- Inline transient preview (`notifications/Card.qml` with `inlinePreview = true`).
    local inline_preview = rect {
        width = "fill",
        visible = show_inline,
        margin = { top = -1 },
        opacity = preview_shown:map(function(shown)
            return shown and 1 or 0
        end),
        padding = theme.notifications.inline_padding,
        radius = theme.sidebar.card_radius,
        hover = preview_hover,
        background = computed({ inline_hovered, theme.current }, function(hovered, palette)
            return hovered and palette.inlineHoverFill or palette.inlineFill
        end),
        accessible_name = "Notification preview",
        on_click = function(r)
            local item = transient_notif:get()
            if not item then
                return
            end
            if item.has_default_action then
                mantle.notifications:invoke_action(item.id, "default")
            else
                notif_state.hide_popup(item)
                ui_state.open_popup("notifications", r)
            end
        end,
        animate = {
            background = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
        },
        children = {
            column {
                width = "fill",
                spacing = 4,
                children = {
                    row {
                        width = "fill",
                        spacing = 6,
                        align_v = "center",
                        children = {
                            text {
                                content = transient_notif:map(function(item)
                                    if not item then
                                        return ""
                                    end
                                    return (item.summary ~= "" and item.summary) or item.app_name or ""
                                end),
                                width = "fill",
                                font = theme.font.body,
                                font_size = theme.font.md,
                                elide = "end",
                                foreground = theme.color("notificationText"),
                                opacity = 0.5,
                            },
                            text {
                                content = computed({ transient_notif, util.minute }, function(item, min_tick)
                                    if not item then
                                        return ""
                                    end
                                    return relative_time(item.timestamp, min_tick)
                                end),
                                font = theme.font.body,
                                font_size = theme.font.md,
                                foreground = theme.color("notificationText"),
                                opacity = 0.5,
                            },
                        },
                    },
                    text {
                        content = transient_notif:map(function(item)
                            return item and plain_body(item) or ""
                        end),
                        width = "fill",
                        font = theme.font.body,
                        font_size = theme.font.md,
                        font_weight = 500,
                        line_height = 1.4,
                        wrap = "word",
                        max_lines = 3,
                        elide = "end",
                        foreground = theme.color("notificationText"),
                    },
                },
            },
        },
    }

    -- Floating compact close button on the right edge of the inline preview
    -- (`notifications/CloseButton.qml` with `compact = true` + `SidebarCard.qml:130-140`).
    local inline_close = rect {
        width = theme.notifications.compact_close_size,
        height = theme.notifications.compact_close_size,
        radius = theme.notifications.close_radius,
        align_h = "end",
        align_v = "start",
        margin = { top = 60, right = -(theme.notifications.compact_close_size / 2) },
        z = 5,
        visible = show_inline,
        opacity = inline_hovered:map(function(hovered)
            return hovered and 1 or 0
        end),
        hittable = inline_hovered,
        hover = close_hover,
        background = theme.notifications.compact_close_fill,
        accessible_name = "Dismiss notification",
        on_click = function()
            local item = transient_notif:get()
            if item then
                mantle.notifications:dismiss(item.id)
            end
        end,
        animate = {
            opacity = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
        },
        children = {
            icon {
                name = icons.asset.close,
                size = theme.notifications.compact_close_icon_size,
                foreground = theme.white,
                align_h = "center",
                align_v = "center",
            },
        },
    }

    return rect {
        id = "pond_notif_host_" .. output,
        margin = { left = theme.sidebar.outer_margin },
        width = expanded:map(function(exp)
            return exp and theme.sidebar.expanded_width or theme.sidebar.collapsed_width
        end),
        clip = "none",
        animate = { width = ui_state.sidebar_width_motion },
        children = {
            card {
                id = "pond_notif_card_" .. output,
                width = "fill",
                radius = is_empty:map(function(empty)
                    return empty and 12 or theme.sidebar.card_radius
                end),
                clip = "rounded",
                -- Preview reveal: Motion.qml on `transientProgress` (SidebarCard.qml:17-18).
                animate = { height = ui_state.sidebar_height_motion({ duration = 300, easing = { 0.2, 0, 0, 1 } }) },
                child = column {
                    width = "fill",
                    children = { summary_row, inline_preview },
                },
            },
            inline_close,
        },
    }
end
