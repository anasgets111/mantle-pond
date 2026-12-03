-- Pond `notifications/Card.qml` + `CloseButton.qml`, shared by the notification center rows and the
-- toast: header (icon, title, time), body, actions, reply, and a floating close button.
local theme = require("config.theme")
local icons = require("config.icons")
local store = require("lib.store")
local notifications = require("lib.notifications")
local notif_state = require("lib.notification_state")
local field = require("components.field")

local hover_anim = { duration = theme.sidebar.hover_duration, easing = "out_cubic" }

-- Pond `DateTime.time`: "h:mm AP", or "HH:mm" in 24-hour mode.
local function clock_label(timestamp, hour24)
    if hour24 then
        return os.date("%H:%M", timestamp)
    end
    local t = os.date("*t", timestamp)
    return string.format("%d:%02d %s", (t.hour - 1) % 12 + 1, t.min, t.hour < 12 and "AM" or "PM")
end

local function muted_text(content)
    return text {
        content = content,
        font = theme.font.body,
        font_size = theme.font.md,
        foreground = theme.color("notificationText"),
        opacity = 0.5,
        align_v = "center",
    }
end

---@class PondNotificationCardOpts
---@field id string Unique hover/field prefix for this instance.
---@field notification table
---@field app_icon string
---@field app_name string
---@field on_click fun(rect: Rect, button: string)
---@field toast? boolean Standalone glass card (`Card.qml` outside the center) instead of a panel row.
---@field show_divider? boolean
---@field more_count? integer "+N more" toggle for a collapsed group.
---@field group_key? string
---@field expanded? boolean
---@field close_hover? Signal<boolean> Hover of a caller's floating close; the card then shows none of its own.
---@field on_hover? fun(hovered: boolean)

-- `CloseButton.qml`: 24 px dismiss square, shown while its card is hovered.
---@param props { hover: Signal<boolean>, shown: Signal<boolean>, on_click: fun(), margin: table|Signal<table>, align_h?: string }
---@return Node
local function close_button(props)
    return rect {
        width = theme.notifications.close_size,
        height = theme.notifications.close_size,
        radius = theme.notifications.close_radius,
        align_h = props.align_h or "start",
        align_v = "start",
        margin = props.margin,
        z = 4,
        hover = props.hover,
        opacity = props.shown:map(function(on) return on and 1 or 0 end),
        hittable = props.shown,
        background = computed({ theme.current, props.hover }, function(palette, on)
            return on and palette.notificationCloseHover or palette.notificationCloseFill
        end),
        accessible_name = "Dismiss notification",
        animate = { opacity = hover_anim, background = hover_anim },
        on_click = props.on_click,
        children = {
            icon {
                name = icons.asset.close,
                size = theme.notifications.close_icon_size,
                foreground = computed({ theme.current, props.hover }, function(palette, on)
                    if not palette.translucent then
                        return theme.white
                    end
                    return on and palette.dismissHoverGlyph or palette.dismissGlyph
                end),
                align_h = "center",
                align_v = "center",
            },
        },
    }
end

---@param opts PondNotificationCardOpts
---@return Node
local function card(opts)
    local n = opts.notification
    local key = opts.id
    local card_hover = hover("pond_notif_card_" .. key)
    -- A caller's floating close replaces the card's own (`Card.qml` `closeEnabled`, `extraHovered`).
    local close_hover = opts.close_hover or hover("pond_notif_card_close_" .. key)
    local hovered = computed({ card_hover, close_hover }, function(c, x) return c or x end)
    -- `State.message`: the body, else the summary (so a summary-only notification shows it twice).
    local runs = notifications.notification_body(n.body, theme.current:get().accent)
    local message = #runs > 0 and runs or n.summary or ""
    local critical = n.urgency == "critical"

    local body = {
        row {
            width = "fill",
            height = 16,
            spacing = 4,
            align_v = "center",
            children = {
                opts.app_icon ~= "" and icon { name = opts.app_icon, size = 16, align_v = "center" } or image {
                    source = icons.asset.bell,
                    width = 16,
                    height = 16,
                    fit = "contain",
                    align_v = "center",
                },
                text {
                    content = (n.summary ~= "" and n.summary) or opts.app_name,
                    width = "fill",
                    elide = "end",
                    font = theme.font.body,
                    font_size = theme.font.md,
                    foreground = theme.color("notificationText"),
                    opacity = 0.5,
                    align_v = "center",
                },
                muted_text(store.clock_24h:map(function(hour24) return clock_label(n.timestamp or 0, hour24 == true) end)),
            },
        },
    }

    if message ~= "" then
        -- `Card.qml` caps the body at 3 lines; the muted toggle under it shows the rest without activating.
        local expanded = notif_state.expanded_messages:map(function(open) return open[tostring(n.id)] == true end)
        local clipped = elided("pond_notif_body_" .. key)
        local toggle_hover = hover("pond_notif_card_more_" .. key)
        local label = expanded:map(function(open) return open and "Show less" or "Show more" end)
        local toggle = text {
            content = label,
            visible = computed({ expanded, clipped }, function(open, cut) return open or cut end),
            hover = toggle_hover,
            accessible_name = label,
            on_click = function() notif_state.toggle_message(n.id) end,
            font = theme.font.body,
            font_size = theme.font.sm,
            font_weight = 500,
            foreground = theme.color("notificationText"),
            opacity = toggle_hover:map(function(on) return on and 0.8 or 0.5 end),
            animate = { opacity = hover_anim },
        }
        body[#body + 1] = column { width = "fill", spacing = 4, children = { text {
            content = message,
            width = "fill",
            wrap = "word",
            max_lines = expanded:map(function(open) return open and 0 or 3 end),
            elided = clipped,
            elide = "end",
            font = theme.font.body,
            font_size = theme.font.md,
            font_weight = 500,
            line_height = 16 / 13,
            foreground = theme.color("notificationText"),
            on_link = function(href)
                mantle.applications:open_url(href)
            end,
        }, toggle } }
    end

    if n.image_path and n.image_path ~= "" then
        body[#body + 1] = image { source = n.image_path, width = "fill", height = 110, radius = 8, fit = "cover" }
    end

    -- An action button, or the smaller accent "+N more" toggle.
    local function pill(id, label, small, on_click)
        local pill_hover = hover("pond_notif_card_pill_" .. key .. "_" .. id)
        return rect {
            height = small and 22 or 28,
            padding = { left = small and 8 or 10, right = small and 8 or 10 },
            radius = small and 6 or 8,
            hover = pill_hover,
            background = computed({ theme.current, pill_hover }, function(palette, on)
                return on and palette.drawerHover or palette.drawerFill
            end),
            accessible_name = label,
            on_click = on_click,
            children = {
                text {
                    content = label,
                    font = theme.font.body,
                    font_size = small and theme.font.xs or theme.font.sm,
                    font_weight = 500,
                    foreground = theme.color(small and "accent" or "notificationText"),
                    align_v = "center",
                },
            },
        }
    end

    if #(n.actions or {}) > 0 then
        local action_nodes = {}
        for idx, act in ipairs(n.actions) do
            if idx <= 3 then
                action_nodes[idx] = pill(tostring(idx), act.label, false, function()
                    mantle.notifications:invoke_action(n.id, act.key)
                end)
            end
        end
        body[#body + 1] = row { width = "fill", spacing = 6, children = action_nodes }
    end

    if n.has_reply then
        body[#body + 1] = field {
            id = "notif_reply_" .. key,
            height = 34,
            placeholder = n.reply_placeholder or "Reply…",
            on_change = function(typed)
                notif_state.set_reply_draft(n.id, typed)
            end,
            on_submit = function()
                notif_state.send_reply(n.id)
            end,
            on_cancel = function()
                notif_state.clear_reply(n.id)
            end,
        }
    end

    if (opts.more_count or 0) > 0 then
        body[#body + 1] = row {
            width = "fill",
            padding = { top = 2 },
            children = {
                pill("more", opts.expanded and "Show less"
                    or string.format("+%d more from %s", opts.more_count, opts.app_name ~= "" and opts.app_name or "app"),
                    true, function() notif_state.toggle_group(opts.group_key) end),
            },
        }
    end

    local surface_children = {
        rect {
            width = "fill",
            padding = 4,
            children = {
                rect {
                    width = "fill",
                    padding = 12,
                    min_height = 68,
                    radius = 10,
                    background = computed({ theme.current, hovered }, function(palette, on)
                        return on and palette.notificationHover or theme.transparent
                    end),
                    border_width = (critical and not opts.toast) and 1 or 0,
                    border_color = theme.status_red,
                    animate = { background = hover_anim },
                    -- Body at y = 44, card at least 76 tall (`Card.qml`).
                    children = { column { width = "fill", spacing = 12, children = body } },
                },
            },
        },
    }
    if opts.toast then
        table.insert(surface_children, 1, rect {
            width = "fill",
            height = "fill",
            radius = theme.panel.radius,
            -- Flat, never the panel gradient (`notifications/Card.qml:35-37`).
            background = theme.color("panelSurface"),
            hittable = false,
        })
    end

    local children = {
        rect {
            width = 280,
            radius = opts.toast and theme.panel.radius or nil,
            clip = opts.toast and "rounded" or nil,
            compositor_blur = opts.toast and theme.translucent or nil,
            border_width = opts.toast and 1 or nil,
            border_color = opts.toast and (critical and theme.status_red or theme.panel_border("panelBorder")) or nil,
            shadows = opts.toast and theme.front_shadows or nil,
            hover = card_hover,
            on_hover = opts.on_hover,
            on_click = opts.on_click,
            children = surface_children,
        },
    }
    if not opts.close_hover then
        children[2] = close_button {
            hover = close_hover,
            shown = hovered,
            margin = { top = 16 },
            align_h = "end",
            on_click = function()
                mantle.notifications:dismiss(n.id)
            end,
        }
    end
    if opts.show_divider then
        children[#children + 1] = rect {
            width = 248,
            height = 1,
            margin = { left = 16 },
            align_v = "end",
            hittable = false,
            background = theme.notification_divider,
        }
    end

    return rect { width = 288, clip = "none", children = children }
end

---@class PondNotificationCard
---@field close_button fun(props: table): Node
---@overload fun(opts: PondNotificationCardOpts): Node

---@type PondNotificationCard
local M = setmetatable({ close_button = close_button }, { __call = function(_, opts) return card(opts) end })
return M
