-- The hub's update badge (`updates/Badge.qml`), centred 15 px above the screen's bottom edge.
-- Hovering "Restart recommended" lights it and the hub's Restart card; a click restarts.
local theme = require("config.theme")
local icons = require("config.icons")
local ui_state = require("lib.ui_state")
local updates = require("lib.updates")
local updating_dots = require("components.updating_dots")

local LABELS = {
    available = "Update available",
    updating = "Updating",
    complete = "Update complete",
    restart = "Restart recommended",
}

local badge = updates.badge
local badge_hover = hover("pond_settings_update_badge")
local restart_hovered = computed({ badge, badge_hover }, function(state, over)
    return state.kind == "restart" and over
end, false)
local foreground = computed({ badge, restart_hovered }, function(state, lit)
    return lit and theme.update_restart_fg or state.accent
end)

local function is(kind)
    return badge:map(function(state) return state.kind == kind end)
end

local function glyph(name, kind)
    return icon { name = name, size = 16, foreground = foreground, visible = is(kind), align_v = "center" }
end

---@param on_restart fun() Pond's `requestSessionAction("reboot")`.
---@return Node node, Signal<boolean> restart_hovered
return function(on_restart)
    local node = rect {
        height = 40,
        align_h = "center",
        align_v = "end",
        margin = { bottom = 15 },
        padding = { left = 12, right = 12 },
        radius = 8,
        visible = badge:map(function(state) return state.visible end),
        background = computed({ badge, restart_hovered }, function(state, lit)
            return lit and state.accent or theme.with_opacity(state.accent, 0.1)
        end),
        hover = badge_hover,
        cursor = badge:map(function(state) return state.kind ~= "updating" and "pointer" or "default" end),
        accessible_name = badge:map(function(state) return LABELS[state.kind] or state.label end),
        on_click = function(_, button)
            if button ~= "left" then
                return
            end
            local kind = badge:get().kind
            if kind == "available" then
                ui_state.active_modal:set("")
                updates.install()
            elseif kind == "complete" then
                updates.read()
            elseif kind == "restart" then
                on_restart()
            elseif kind == "failed" then
                ui_state.push_settings_page("system")
            end
        end,
        children = {
            row {
                height = "fill",
                spacing = 6,
                children = {
                    glyph(icons.asset.updates_complete, "complete"),
                    glyph(icons.asset.updates_restart, "restart"),
                    updating_dots(is("updating")),
                    text {
                        content = icons.warning,
                        font_size = theme.font.sm,
                        foreground = foreground,
                        visible = is("failed"),
                        align_v = "center",
                    },
                    text {
                        content = badge:map(function(state) return LABELS[state.kind] or state.label end),
                        align_v = "center",
                        font = theme.font.body,
                        font_size = theme.font.md,
                        font_weight = 500,
                        foreground = foreground,
                    },
                    glyph(icons.asset.updates_available, "available"),
                },
            },
            -- Paint-only: "Click to restart" hangs above the badge.
            text {
                content = "Click to restart",
                align_h = "center",
                translate = { y = -30 },
                visible = restart_hovered,
                font = theme.font.body,
                font_size = theme.font.md,
                font_weight = 500,
                foreground = theme.update_accent,
                hittable = false,
            },
        },
    }
    return node, restart_hovered
end
