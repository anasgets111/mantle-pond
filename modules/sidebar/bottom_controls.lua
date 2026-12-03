-- Pond 4-slot morphing bottom control bar (`BottomControls.qml`):
-- Horizontal (156px) <-> Vertical (48px) for Wi-Fi, Sound, Settings, Collapse,
-- plus hover Wi-Fi speeds (`mantle.sysinfo`) and hover/keybind inline volume slider.
local theme = require("config.theme")
local icons = require("config.icons")
local ui_state = require("lib.ui_state")
local displays = require("lib.displays")
local audio_lib = require("lib.audio")
local osd_state = require("lib.osd_state")
local card = require("components.card")
local slider = require("components.slider")

-- Format bytes/sec to Pond's bits/sec labels (`wifi/State.qml:98-107`).
local function format_rate(bytes_per_sec)
    local bits = math.max(0, tonumber(bytes_per_sec) or 0) * 8
    if bits >= 1e9 then
        return string.format(bits >= 1e10 and "%.0fGb" or "%.1fGb", bits / 1e9)
    elseif bits >= 1e6 then
        return string.format(bits >= 1e7 and "%.0fMb" or "%.1fMb", bits / 1e6)
    elseif bits >= 1e3 then
        return string.format(bits >= 1e4 and "%.0fKb" or "%.1fKb", bits / 1e3)
    end
    return string.format("%db", math.floor(bits + 0.5))
end

-- Active rate consumers across outputs so `mantle.sysinfo` only polls net throughput while revealed.
local rate_consumers = {}
local net_polling = false
local function sync_net_polling(key, active)
    rate_consumers[key] = active and true or nil
    local want = next(rate_consumers) ~= nil
    if want ~= net_polling then
        net_polling = want
        mantle.sysinfo:configure({ net_interval = want and 1 or 0 })
    end
end

local wifi_status = mantle.network:map(function(net)
    if net == nil then
        return { icon = icons.asset.wifi_disconnected, no_internet = true, is_wifi_full = false }
    end
    if net.ssid == "Ethernet" or (net.ethernet_enabled and net.ssid == nil) then
        if net.connected then
            return { icon = icons.asset.wifi_ethernet, no_internet = false, is_wifi_full = false }
        end
        return { icon = icons.asset.wifi_ethernet_no_internet, no_internet = true, is_wifi_full = false }
    end
    if not net.networking_enabled or not net.wifi_enabled or net.ssid == nil then
        return { icon = icons.asset.wifi_disconnected, no_internet = true, is_wifi_full = false }
    end
    if not net.connected then
        return { icon = icons.asset.wifi_no_internet, no_internet = true, is_wifi_full = false }
    end
    return { icon = icons.asset.wifi, no_internet = false, is_wifi_full = true }
end, { icon = icons.asset.wifi_disconnected, no_internet = true, is_wifi_full = false })

local upload_rate = mantle.sysinfo:map(function(info)
    return format_rate(info and info.net_tx_bytes_sec or 0)
end, "0b")

local download_rate = mantle.sysinfo:map(function(info)
    return format_rate(info and info.net_rx_bytes_sec or 0)
end, "0b")

local sink_muted = mantle.audio:map(function(audio)
    local sink = audio_lib.default_sink(audio)
    return sink ~= nil and sink.muted == true
end, false)

-- Pond morphing corner radii (`BottomControls.qml:308-313`).
local function slot_radius(slot, expanded)
    if slot == 0 then
        return expanded
            and { top_left = 12, top_right = 4, bottom_left = 12, bottom_right = 4 }
            or { top_left = 12, top_right = 12, bottom_left = 4, bottom_right = 4 }
    elseif slot == 3 then
        return expanded
            and { top_left = 4, top_right = 12, bottom_left = 4, bottom_right = 12 }
            or { top_left = 4, top_right = 4, bottom_left = 12, bottom_right = 12 }
    end
    return 4
end

-- Per-output signals and net-polling watcher registered once per output (panel `child(output)`
-- re-runs on live root signal changes such as sidebar collapse or minimap drag).
local per_output = {}
local wifi_open = ui_state.drawer_showing("wifi")
local sound_open = ui_state.drawer_showing("audio")
local settings_open = ui_state.settings_showing

local function output_state(output)
    local entry = per_output[output]
    if entry then
        return entry
    end
    local expanded = ui_state.sidebar_expanded
    local card_hover = hover("pond_ctrl_card_" .. output)
    local wifi_btn_hover = hover("pond_ctrl_wifi_" .. output)
    local sound_btn_hover = hover("pond_ctrl_sound_" .. output)
    local settings_btn_hover = hover("pond_ctrl_settings_" .. output)
    local collapse_btn_hover = hover("pond_ctrl_collapse_" .. output)
    local slider_hover = hover("pond_ctrl_slider_" .. output)
    local slider_dragging = state("pond_sidebar_vol_" .. output .. "_dragging", false)

    -- Retain Wi-Fi reveal while pointer stays inside the card after entering the Wi-Fi button,
    -- matching `BottomControls.qml:43-73`.
    local wifi_retained = state("pond_ctrl_wifi_retained_" .. output, false)

    local wifi_revealed = computed({ expanded, wifi_btn_hover, wifi_retained, card_hover, wifi_open, slider_dragging },
        function(exp, btn_hov, retained, c_hov, is_open, sl_drag)
            return exp and not sl_drag and (btn_hov or (retained and c_hov) or is_open)
        end)

    -- Keybind volume on the focused output's sidebar only (`Sidebar.qml:90-95`).
    local kbd_volume = displays.on_target(output, osd_state.volume_active)
    local sound_revealed = computed({
        expanded,
        wifi_revealed,
        sound_open,
        sound_btn_hover,
        slider_hover,
        slider_dragging,
        kbd_volume,
    }, function(exp, wifi_show, s_open, btn_hov, sl_hov, sl_drag, kbd_vol)
        return exp and not wifi_show and not s_open and (btn_hov or sl_hov or sl_drag or kbd_vol)
    end)

    local any_revealed = computed({ wifi_revealed, sound_revealed }, function(w, s)
        return w or s
    end)
    -- Content leaves at once; the shell holds 76 ms before collapsing (BottomControls.qml:30-31,82-92,341).
    local reveal_height = computed({ any_revealed, delay(any_revealed, 76) }, function(now, was)
        return now or was
    end)

    local show_wifi_rates = computed({ wifi_revealed, wifi_status }, function(shown, status)
        return shown and not status.no_internet
    end)

    show_wifi_rates:on_change(function(active)
        sync_net_polling(output, active)
    end)

    entry = {
        card_hover = card_hover,
        wifi_btn_hover = wifi_btn_hover,
        sound_btn_hover = sound_btn_hover,
        settings_btn_hover = settings_btn_hover,
        collapse_btn_hover = collapse_btn_hover,
        slider_hover = slider_hover,
        slider_dragging = slider_dragging,
        wifi_retained = wifi_retained,
        wifi_revealed = wifi_revealed,
        sound_revealed = sound_revealed,
        any_revealed = any_revealed,
        reveal_height = reveal_height,
        show_wifi_rates = show_wifi_rates,
        kbd_volume = kbd_volume,
    }
    per_output[output] = entry
    return entry
end

---@param output string
---@return Node
return function(output)
    local expanded = ui_state.sidebar_expanded
    local s = output_state(output)
    local card_hover = s.card_hover
    local wifi_btn_hover = s.wifi_btn_hover
    local sound_btn_hover = s.sound_btn_hover
    local settings_btn_hover = s.settings_btn_hover
    local collapse_btn_hover = s.collapse_btn_hover
    local slider_hover = s.slider_hover
    local slider_dragging = s.slider_dragging
    local wifi_retained = s.wifi_retained
    local wifi_revealed = s.wifi_revealed
    local sound_revealed = s.sound_revealed
    local any_revealed = s.any_revealed
    local show_wifi_rates = s.show_wifi_rates

    local function control_slot(opts)
        local bg = computed({ theme.current, opts.selected, opts.btn_hover }, function(palette, sel, hovered)
            if sel then
                return palette.sidebarButtonSelected
            end
            return hovered and palette.sidebarButtonHover or palette.sidebarButtonRest
        end)

        local glyph_opacity = computed({
            opts.btn_hover,
            opts.selected,
            theme.translucent,
            sound_revealed,
            opts.kbd_highlight or false,
        }, function(hovered, sel, translucent, slider_up, kbd)
            if hovered or sel or kbd then
                return 1
            end
            return (translucent and not slider_up) and 1 or 0.6
        end)

        local btn_w = opts.is_vertical and 40 or ((opts.slot == 0 or opts.slot == 3) and 38 or 36)

        return rect {
            width = btn_w,
            height = 40,
            radius = slot_radius(opts.slot, not opts.is_vertical),
            background = bg,
            hover = opts.btn_hover,
            on_hover = opts.on_hover,
            accessible_name = opts.accessible_name,
            on_click = opts.on_click,
            animate = {
                background = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
            },
            children = {
                image {
                    source = opts.icon,
                    width = opts.icon_w,
                    height = opts.icon_h,
                    fit = "contain",
                    align_h = "center",
                    align_v = "center",
                    opacity = glyph_opacity,
                    rotate = opts.rotate,
                    animate = {
                        opacity = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
                    },
                },
            },
        }
    end

    local function make_slots(is_vertical)
        local sound_icon = sink_muted:map(function(muted)
            return muted and icons.asset.volume_mute or icons.asset.sound
        end)
        local wifi_icon = wifi_status:map(function(st)
            return st.icon
        end)
        local wifi_icon_h = wifi_status:map(function(st)
            return st.is_wifi_full and 11 or 14
        end)

        local function slot_hover(slot, exp_hover)
            return is_vertical and hover("pond_ctrl_col_" .. tostring(slot) .. "_" .. output) or exp_hover
        end

        return {
            control_slot {
                slot = 0,
                is_vertical = is_vertical,
                btn_hover = slot_hover(0, wifi_btn_hover),
                on_hover = not is_vertical and function(hovered)
                    if hovered then
                        wifi_retained:set(true)
                    end
                end or nil,
                selected = wifi_open,
                icon = wifi_icon,
                icon_w = 14,
                icon_h = wifi_icon_h,
                accessible_name = "Wi-Fi",
                on_click = function()
                    ui_state.toggle_drawer("wifi")
                end,
            },
            control_slot {
                slot = 1,
                is_vertical = is_vertical,
                btn_hover = slot_hover(1, sound_btn_hover),
                on_hover = not is_vertical and function(hovered)
                    if hovered then
                        wifi_retained:set(false)
                    end
                end or nil,
                selected = sound_open,
                kbd_highlight = s.kbd_volume,
                icon = sound_icon,
                icon_w = 14,
                icon_h = 14,
                accessible_name = "Sound",
                on_click = function(_, button)
                    if button == "middle" or button == "right" then
                        local sink = audio_lib.default_sink(mantle.audio:get())
                        if sink then
                            mantle.audio:toggle_mute(sink.id)
                        end
                    else
                        ui_state.toggle_drawer("audio")
                    end
                end,
            },
            control_slot {
                slot = 2,
                is_vertical = is_vertical,
                btn_hover = slot_hover(2, settings_btn_hover),
                selected = settings_open,
                icon = icons.asset.settings,
                icon_w = 14,
                icon_h = 12,
                accessible_name = "Settings",
                on_click = function()
                    ui_state.toggle_modal("settings")
                end,
            },
            control_slot {
                slot = 3,
                is_vertical = is_vertical,
                btn_hover = slot_hover(3, collapse_btn_hover),
                selected = false,
                icon = icons.asset.nav_collapse,
                icon_w = 11,
                icon_h = 13,
                -- Pre-rotated glyphs swap at progress 0.5, no spin (BottomControls.qml:330-332).
                rotate = ui_state.sidebar_half:map(function(exp)
                    return exp and 90 or -90
                end),
                accessible_name = ui_state.sidebar_half:map(function(exp)
                    return exp and "Collapse sidebar" or "Expand sidebar"
                end),
                on_click = function()
                    ui_state.toggle_sidebar()
                end,
            },
        }
    end

    -- Top reveal area (32px tall when expanded and Wi-Fi speeds or inline volume slider are active).
    local reveal_band = rect {
        width = theme.sidebar.expanded_width,
        height = 32,
        margin = { top = 4 },
        visible = any_revealed,
        clip = "none",
        children = {
            -- "No internet" readout.
            text {
                content = "No internet",
                visible = computed({ wifi_revealed, wifi_status }, function(shown, st)
                    return shown and st.no_internet
                end),
                font = theme.font.body,
                font_size = theme.font.md,
                font_weight = 500,
                foreground = theme.color("text"),
                opacity = 0.6,
                align_h = "center",
                align_v = "center",
            },
            -- Live upload / download speeds (`mantle.sysinfo`).
            row {
                visible = show_wifi_rates,
                height = 19,
                spacing = 8,
                align_h = "center",
                align_v = "center",
                children = {
                    row {
                        spacing = 4,
                        opacity = 0.6,
                        align_v = "center",
                        children = {
                            image {
                                source = icons.asset.wifi_upload,
                                width = 14,
                                height = 14,
                                fit = "contain",
                                align_v = "center",
                            },
                            text {
                                content = upload_rate,
                                font = theme.font.body,
                                font_size = theme.font.md,
                                font_weight = 500,
                                foreground = theme.color("text"),
                                align_v = "center",
                            },
                        },
                    },
                    rect {
                        width = 1,
                        height = 14,
                        align_v = "center",
                        background = theme.color("sidebarForeground"),
                        opacity = 0.24,
                    },
                    row {
                        spacing = 4,
                        opacity = 0.6,
                        align_v = "center",
                        children = {
                            image {
                                source = icons.asset.wifi_download,
                                width = 14,
                                height = 14,
                                fit = "contain",
                                align_v = "center",
                            },
                            text {
                                content = download_rate,
                                font = theme.font.body,
                                font_size = theme.font.md,
                                font_weight = 500,
                                foreground = theme.color("text"),
                                align_v = "center",
                            },
                        },
                    },
                },
            },
            -- Compact inline volume slider (0..100%).
            rect {
                width = 132,
                height = 32,
                align_h = "center",
                align_v = "center",
                visible = sound_revealed,
                clip = "none",
                children = {
                    slider {
                        name = "pond_sidebar_vol_" .. output,
                        signal = mantle.audio,
                        read = function(audio)
                            local sink = audio_lib.default_sink(audio)
                            return sink and sink.volume and math.min(100, sink.volume) or nil
                        end,
                        on_commit = function(vol)
                            local sink = audio_lib.default_sink(mantle.audio:get())
                            if sink then
                                mantle.audio:set_volume(sink.id, vol)
                            end
                        end,
                        max = 100,
                        steps = 100,
                        muted = sink_muted,
                        variant = "sidebar",
                        width = 132,
                        hover = slider_hover,
                        dragging = slider_dragging,
                        accessible_name = "Output volume",
                    },
                },
            },
        },
    }

    -- Buttons pinned to the card bottom (`y: height - 44`, BottomControls.qml:280-281), so the reveal
    -- grows above them and the collapse grows the column upward.
    local expanded_view = rect {
        width = theme.sidebar.expanded_width,
        height = "fill",
        visible = ui_state.sidebar_shown,
        children = {
            reveal_band,
            row {
                width = theme.sidebar.expanded_width,
                height = 40,
                margin = { bottom = 4 },
                padding = { left = 4, right = 4 },
                align_v = "end",
                children = make_slots(false),
            },
        },
    }

    local collapsed_view = column {
        width = theme.sidebar.collapsed_width,
        visible = ui_state.sidebar_shown:map(function(exp)
            return not exp
        end),
        padding = 4,
        align_v = "end",
        children = make_slots(true),
    }

    local card_width = expanded:map(function(exp)
        return exp and theme.sidebar.expanded_width or theme.sidebar.collapsed_width
    end)
    local card_height = computed({ ui_state.sidebar_layout, s.reveal_height }, function(exp, rev)
        if not exp then
            return 168
        end
        return rev and 80 or 48
    end)
    local card_radius = computed({ ui_state.sidebar_layout, theme.translucent }, function(exp, translucent)
        if not translucent then
            return theme.sidebar.card_radius
        end
        return exp and 12 or theme.sidebar.card_radius
    end)

    return card {
        id = "pond_bottom_controls_" .. output,
        width = card_width,
        height = card_height,
        radius = card_radius,
        hover = card_hover,
        on_hover = function(hovered)
            if not hovered then
                wifi_retained:set(false)
            end
        end,
        animate = {
            width = ui_state.sidebar_width_motion,
            height = ui_state.sidebar_height_motion({ duration = theme.panel.control_duration, easing = "out_cubic" }),
            radius = ui_state.sidebar_height_motion(),
        },
        children = { expanded_view, collapsed_view },
    }
end
