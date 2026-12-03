-- Conditional sidebar status strip: rescue error, screen recording, privacy dots, and updates badge.
-- Each card hides cleanly when inactive so the strip takes zero height at idle.
local theme = require("config.theme")
local icons = require("config.icons")
local ui_state = require("lib.ui_state")
local rescue = require("lib.rescue")
local recorder = require("lib.screen_recording")
local audio_lib = require("lib.audio")
local updates = require("lib.updates")
local card = require("components.card")

-- Pond 5-dot updating indicator (`updates/Indicator.qml`): one lit dot, stepping every 500 ms.
local DOT_POSITIONS = {
    { x = 6,  y = 0 },
    { x = 12, y = 6 },
    { x = 6,  y = 12 },
    { x = 0,  y = 6 },
    { x = 6,  y = 6 },
}

local function updating_dots(visible_sig)
    local dots = {}
    for index, pos in ipairs(DOT_POSITIONS) do
        -- Frame k holds for 500 ms, then jumps to k + 1; the sixth closes the loop.
        local frames = {}
        for frame = 1, 6 do
            frames[frame] = (frame - 1) % 5 + 1 == index and theme.update_dots[index] or theme.update_dot_dim
        end
        dots[index] = rect {
            width = 4,
            height = 4,
            radius = 2,
            margin = { left = pos.x, top = pos.y },
            background = theme.update_dot_dim,
            animate = {
                background = { duration = 500, easing = { steps = 1 }, keyframes = frames, loops = "infinite" },
            },
        }
    end
    return rect {
        width = 16,
        height = 16,
        visible = visible_sig,
        align_v = "center",
        children = dots,
    }
end

local mic_muted = mantle.audio:map(function(audio)
    local source = audio_lib.active_device(audio.sources)
    return source ~= nil and source.muted == true
end, false)

local privacy_state = computed({ mantle.privacy, mic_muted }, function(privacy, muted)
    local cam = privacy ~= nil and #(privacy.camera_users or {}) > 0
    local mic_live = privacy ~= nil and #(privacy.microphone_users or {}) > 0
    local share = privacy ~= nil and #(privacy.screencast_users or {}) > 0
    local mic_shown = mic_live or muted
    return {
        any = cam or mic_shown or share,
        camera = cam,
        mic = mic_shown,
        mic_muted = muted,
        screenshare = share,
    }
end, { any = false, camera = false, mic = false, mic_muted = false, screenshare = false })

local update_badge_state = computed({ updates.phase, mantle.updates }, function(phase, raw)
    if raw == nil or raw.package_manager == nil then
        return { visible = false, kind = "", label = "", accent = theme.update_accent }
    end
    if phase == "running" then
        return { visible = true, kind = "updating", label = "Updating", accent = theme.update_accent }
    elseif phase == "done" then
        if raw.reboot_required then
            return { visible = true, kind = "restart", label = "Restart", accent = theme.update_accent }
        end
        return { visible = true, kind = "complete", label = "Update complete", accent = theme.update_complete }
    elseif phase == "failed" or phase == "issues" then
        return {
            visible = true,
            kind = "failed",
            label = phase == "failed" and "Update failed" or "Tool issues",
            accent = phase == "failed" and theme.status_red or theme.status_peach,
        }
    elseif phase == "pending" then
        local n = #(raw.packages or {})
        local label = n == 1 and "1 update" or string.format("%d updates", n)
        return { visible = true, kind = "available", label = label, accent = theme.update_accent }
    elseif raw.reboot_required then
        return { visible = true, kind = "restart", label = "Restart", accent = theme.update_accent }
    end
    return { visible = false, kind = "", label = "", accent = theme.update_accent }
end, { visible = false, kind = "", label = "", accent = theme.update_accent })

local function privacy_pill(glyph, color, visible_sig, name, on_click)
    return rect {
        width = 26,
        height = 26,
        radius = 8,
        align_h = "center",
        align_v = "center",
        visible = visible_sig,
        background = color:map(function(c)
            return theme.with_opacity(c, 0.2)
        end),
        border_width = 1,
        border_color = color:map(function(c)
            return theme.with_opacity(c, 0.45)
        end),
        accessible_name = name,
        on_click = on_click,
        children = {
            text {
                content = glyph,
                font_size = theme.font.sm,
                foreground = color,
                align_h = "center",
                align_v = "center",
            },
        },
    }
end

---@param output string
---@return Node
return function(output)
    local expanded = ui_state.sidebar_shown -- content swaps at Pond's progress 0.56
    local update_hover = hover("pond_updates_badge_" .. output)

    local card_width = ui_state.sidebar_expanded:map(function(exp)
        return exp and theme.sidebar.expanded_width or theme.sidebar.collapsed_width
    end)
    -- Pond's `SidebarCard.qml`: 12 expanded, `sidebarCardRadius` collapsed.
    local card_radius = expanded:map(function(exp)
        return exp and 12 or theme.sidebar.card_radius
    end)

    -- 1. Rescue error badge.
    local has_rescue = rescue:map(function(err)
        return err ~= ""
    end)
    local rescue_card = card {
        id = "pond_status_rescue_" .. output,
        width = card_width,
        visible = has_rescue,
        padding = { top = 8, bottom = 8, left = 10, right = 10 },
        radius = card_radius,
        accessible_name = "Configuration error",
        on_click = function()
            ui_state.toggle_modal("rescue")
        end,
        animate = {
            width = ui_state.sidebar_width_motion,
            height = ui_state.sidebar_height_motion(),
        },
        child = row {
            width = "fill",
            align_h = expanded:map(function(exp)
                return exp and "start" or "center"
            end),
            align_v = "center",
            spacing = 8,
            children = {
                text {
                    content = icons.warning,
                    font_size = theme.font.md,
                    foreground = theme.status_red,
                    align_v = "center",
                },
                text {
                    content = "Config error",
                    visible = expanded,
                    font = theme.font.body,
                    font_size = theme.font.sm,
                    font_weight = 500,
                    foreground = theme.status_red,
                    align_v = "center",
                },
            },
        },
    }

    -- 2. Screen recording badge.
    local rec_color = recorder.paused:map(function(is_paused)
        return is_paused and theme.status_peach or theme.status_red
    end)
    local rec_card = card {
        id = "pond_status_rec_" .. output,
        width = card_width,
        visible = recorder.recording,
        padding = { top = 8, bottom = 8, left = 10, right = 10 },
        radius = card_radius,
        accessible_name = "Screen recording",
        on_click = function(_, button)
            if button == "right" then
                recorder.toggle_pause()
            else
                recorder.stop()
            end
        end,
        animate = {
            width = ui_state.sidebar_width_motion,
            height = ui_state.sidebar_height_motion(),
        },
        child = row {
            width = "fill",
            align_h = expanded:map(function(exp)
                return exp and "start" or "center"
            end),
            align_v = "center",
            spacing = 8,
            children = {
                rect {
                    width = 8,
                    height = 8,
                    radius = 4,
                    align_v = "center",
                    background = rec_color,
                },
                text {
                    content = recorder.elapsed_text,
                    visible = expanded,
                    width = "fill",
                    font = theme.font.mono,
                    font_size = theme.font.sm,
                    font_weight = 500,
                    foreground = rec_color,
                    align_v = "center",
                },
                text {
                    content = recorder.paused:map(function(is_paused)
                        return is_paused and icons.play or icons.pause
                    end),
                    visible = expanded,
                    font_size = theme.font.sm,
                    foreground = theme.color("sidebarForeground"),
                    opacity = 0.75,
                    align_v = "center",
                    accessible_name = "Pause or resume recording",
                    on_click = function()
                        recorder.toggle_pause()
                    end,
                },
                text {
                    content = icons.stop,
                    visible = expanded,
                    font_size = theme.font.sm,
                    foreground = theme.status_red,
                    align_v = "center",
                    accessible_name = "Stop recording",
                    on_click = function()
                        recorder.stop()
                    end,
                },
            },
        },
    }

    -- 3. Privacy indicators card (camera / microphone / screenshare).
    local cam_visible = privacy_state:map(function(p) return p.camera end)
    local mic_visible = privacy_state:map(function(p) return p.mic end)
    local share_visible = privacy_state:map(function(p) return p.screenshare end)
    local mic_color = privacy_state:map(function(p)
        return p.mic_muted and theme.status_peach or theme.status_red
    end)
    local mic_glyph = privacy_state:map(function(p)
        return p.mic_muted and icons.mic_off or icons.mic_on
    end)
    local red_sig = theme.current:map(function()
        return theme.status_red
    end)

    local function toggle_mic()
        local source = audio_lib.active_device((mantle.audio:get() or {}).sources)
        if source then
            mantle.audio:toggle_mute(source.id)
        end
    end

    local privacy_card = card {
        id = "pond_status_privacy_" .. output,
        width = card_width,
        visible = privacy_state:map(function(p) return p.any end),
        padding = { top = 8, bottom = 8, left = 10, right = 10 },
        radius = card_radius,
        hoverable = false,
        animate = {
            width = ui_state.sidebar_width_motion,
            height = ui_state.sidebar_height_motion(),
        },
        children = {
            row {
                width = "fill",
                visible = expanded,
                spacing = 8,
                align_h = "center",
                align_v = "center",
                children = {
                    privacy_pill(icons.camera, red_sig, cam_visible, "Camera active"),
                    privacy_pill(mic_glyph, mic_color, mic_visible, "Toggle microphone mute", toggle_mic),
                    privacy_pill(icons.screenshare, red_sig, share_visible, "Screen sharing active"),
                },
            },
            column {
                width = "fill",
                visible = expanded:map(function(exp) return not exp end),
                spacing = 6,
                children = {
                    privacy_pill(icons.camera, red_sig, cam_visible, "Camera active"),
                    privacy_pill(mic_glyph, mic_color, mic_visible, "Toggle microphone mute", toggle_mic),
                    privacy_pill(icons.screenshare, red_sig, share_visible, "Screen sharing active"),
                },
            },
        },
    }

    -- 4. Updates badge card (`updates/Badge.qml` + `updates/Indicator.qml`).
    local is_updating = update_badge_state:map(function(u) return u.kind == "updating" end)
    local is_complete = update_badge_state:map(function(u) return u.kind == "complete" end)
    local is_restart = update_badge_state:map(function(u) return u.kind == "restart" end)
    local is_available = update_badge_state:map(function(u) return u.kind == "available" end)
    local is_failed = update_badge_state:map(function(u) return u.kind == "failed" end)

    local restart_hovered = computed({ is_restart, update_hover }, function(restart, hovered)
        return restart and hovered
    end)

    local update_fg = computed({ update_badge_state, restart_hovered }, function(u, r_hov)
        return r_hov and theme.update_restart_fg or u.accent
    end)

    local update_bg = computed({ update_badge_state, restart_hovered }, function(u, r_hov)
        return r_hov and u.accent or theme.with_opacity(u.accent, 0.1)
    end)

    local updates_card = card {
        id = "pond_status_updates_" .. output,
        width = card_width,
        visible = update_badge_state:map(function(u) return u.visible end),
        padding = 4,
        radius = card_radius,
        -- ponytail: one anchor for every output; the last laid out wins (as `pond_notif_anchor`).
        geometry = geometry("pond_updates_anchor"),
        hover = update_hover,
        hoverable = false,
        accessible_name = update_badge_state:map(function(u) return u.label end),
        on_click = function(_, button)
            local u = update_badge_state:get()
            if button == "right" then
                ui_state.open_settings("system")
                return
            end
            if u.kind == "available" then
                ui_state.toggle_popup("updates")
            elseif u.kind == "complete" then
                updates.dismiss()
            elseif u.kind == "restart" or u.kind == "failed" then
                ui_state.open_settings("system")
            end
        end,
        animate = {
            width = ui_state.sidebar_width_motion,
            height = ui_state.sidebar_height_motion(),
        },
        child = rect {
            width = "fill",
            height = 40,
            radius = card_radius:map(function(r) return r - 4 end),
            background = update_bg,
            animate = {
                background = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
            },
            children = {
                row {
                    align_h = "center",
                    align_v = "center",
                    spacing = 6,
                    children = {
                        updating_dots(is_updating),
                        icon {
                            name = icons.asset.updates_complete,
                            size = 16,
                            foreground = update_fg,
                            visible = is_complete,
                            align_v = "center",
                        },
                        icon {
                            name = icons.asset.updates_restart,
                            size = 16,
                            foreground = update_fg,
                            visible = is_restart,
                            align_v = "center",
                        },
                        text {
                            content = icons.warning,
                            font_size = theme.font.sm,
                            foreground = update_fg,
                            visible = is_failed,
                            align_v = "center",
                        },
                        text {
                            content = update_badge_state:map(function(u) return u.label end),
                            visible = expanded,
                            font = theme.font.body,
                            font_size = theme.font.md,
                            font_weight = 500,
                            foreground = update_fg,
                            align_v = "center",
                        },
                        icon {
                            name = icons.asset.updates_available,
                            size = 16,
                            foreground = update_fg,
                            visible = is_available,
                            align_v = "center",
                        },
                    },
                },
            },
        },
    }

    local any_visible = computed({ has_rescue, recorder.recording, privacy_state, update_badge_state },
        function(r, rec, priv, upd)
            return r or rec or priv.any or upd.visible
        end)

    return column {
        id = "pond_status_strip_" .. output,
        margin = { left = theme.sidebar.outer_margin },
        visible = any_visible,
        spacing = theme.sidebar.card_gap,
        children = {
            rescue_card,
            rec_card,
            privacy_card,
            updates_card,
        },
    }
end
