-- Pond stacked Audio drawer (`audio/{Panel,Devices,DeviceRow,Mixer}.qml`)
-- backed by `mantle.audio`, `mantle.audio_levels`, and `lib/audio.lua`:
-- Root page: Output & Input sliders + live peak meters + app mixer -> Devices push page.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local ui_state = require("lib.ui_state")
local disclosure = require("lib.disclosure")
local audio_lib = require("lib.audio")
local drawer = require("components.drawer")
local slider = require("components.slider")
local icon_button = require("components.icon_button")

local KIND = "audio"
local open = ui_state.drawer_showing(KIND)
local stack = ui_state.drawer_stack_for(KIND)
local devices_tab = disclosure.state("pond_audio_devices_tab", "output")

-- Run PipeWire peak meters only while the Audio drawer is open.
local metered_key = computed({ open, mantle.audio }, function(is_open, audio)
    if not is_open or not audio then
        return ""
    end
    local ids = {}
    for _, direction in ipairs(audio_lib.DIRECTIONS) do
        local dev = audio_lib.active_device(audio[direction.devices])
        if dev then
            ids[#ids + 1] = dev.id
        end
    end
    return table.concat(ids, ",")
end, "")

local function apply_meters(key)
    local ids = {}
    for id in key:gmatch("%d+") do
        ids[#ids + 1] = tonumber(id)
    end
    mantle.audio:set_level_meters(ids)
end
metered_key:on_change(apply_meters)
apply_meters(metered_key:get())

-- When switching an inactive card profile (e.g. HDMI or BT A2DP), make its new device default once.
local pending_switch, pending_timer

local function expect_device(devices_key, card_id, suffix)
    pending_switch = { devices = devices_key, card = card_id, suffix = suffix }
    if pending_timer then
        pending_timer:cancel()
    end
    pending_timer = timer(5000, function()
        pending_switch = nil
    end)
end

mantle.audio:on_change(function(audio)
    local want = pending_switch
    if not want or not audio then
        return
    end
    local dev = util.find(audio[want.devices], function(candidate)
        return candidate.card == want.card
            and (want.suffix == nil or (candidate.node_name or ""):sub(- #want.suffix - 1) == "." .. want.suffix)
    end)
    if not dev then
        return
    end
    pending_switch = nil
    if pending_timer then
        pending_timer:cancel()
    end
    if not dev.active then
        if want.devices == "sinks" then
            mantle.audio:set_default_sink(dev.id)
        else
            mantle.audio:set_default_source(dev.id)
        end
    end
end)

local function active_device(audio, devices_key)
    return audio_lib.active_device(audio and audio[devices_key])
end

local function peak_bar(devices_key, is_muted)
    local peak_width = computed({ mantle.audio_levels, mantle.audio }, function(levels, audio)
        local dev = active_device(audio, devices_key)
        local id = dev and dev.id
        local entry = id and levels and util.find(levels.levels or {}, function(lvl)
            return lvl.id == id
        end) or nil
        local pct = math.max(0, math.min(100, math.floor((entry and entry.peak or 0) + 0.5)))
        return string.format("%d%%", pct)
    end, "0%")

    return rect {
        width = "fill",
        height = 3,
        radius = 1.5,
        background = theme.surface_track,
        children = {
            rect {
                width = peak_width,
                height = "fill",
                radius = 1.5,
                background = computed({ is_muted, theme.current }, function(muted, palette)
                    return muted and theme.slider_muted_track or palette.accent
                end),
                animate = { width = 66 },
            },
        },
    }
end

-- Compact Output or Input control block on the root Mixer page.
local function channel_block(opts)
    local devices_key = opts.is_input and "sources" or "sinks"
    local tab_name = opts.is_input and "input" or "output"

    local is_muted = mantle.audio:map(function(audio)
        local dev = active_device(audio, devices_key)
        return dev ~= nil and dev.muted == true
    end, false)

    local device_label = mantle.audio:map(function(audio)
        return audio_lib.device_name(active_device(audio, devices_key)) or (opts.is_input and "No input" or "No output")
    end, opts.is_input and "No input" or "No output")

    local label_hover = hover("pond_audio_pick_" .. tab_name)

    local block_children = {
        row {
            width = "fill",
            height = 24,
            spacing = 6,
            align_v = "center",
            children = {
                text {
                    content = opts.title,
                    font = theme.font.body,
                    font_size = theme.font.md,
                    font_weight = 500,
                    foreground = theme.color("text"),
                    align_v = "center",
                },
                -- Clicking the active device name pushes straight to the Devices page for this tab.
                row {
                    width = "fill",
                    height = 24,
                    radius = 6,
                    padding = { left = 6, right = 6 },
                    spacing = 4,
                    align_v = "center",
                    hover = label_hover,
                    background = computed({ theme.current, label_hover }, function(palette, hovered)
                        return hovered and palette.drawerRowHover or theme.transparent
                    end),
                    animate = { background = { duration = theme.panel.control_duration, easing = "out_cubic" } },
                    accessible_name = "Choose " .. opts.title .. " device",
                    on_click = function()
                        devices_tab:set(tab_name)
                        ui_state.push_drawer_page("devices", { tab = tab_name })
                    end,
                    children = {
                        text {
                            content = device_label,
                            width = "fill",
                            elide = "end",
                            text_align = "end",
                            font = theme.font.body,
                            font_size = theme.font.sm,
                            font_weight = 400,
                            foreground = theme.color("text"),
                            opacity = 0.65,
                            align_v = "center",
                        },
                        image {
                            source = icons.asset.appearance_chevron,
                            width = 12,
                            height = 12,
                            fit = "contain",
                            rotate = -90,
                            opacity = 0.55,
                            align_v = "center",
                        },
                    },
                },
                icon_button {
                    id = "audio_mute_" .. tab_name,
                    width = 26,
                    height = 26,
                    radius = 8,
                    icon = not opts.is_input and is_muted:map(function(muted)
                        return muted and icons.asset.volume_mute or icons.asset.sound
                    end) or nil,
                    glyph = opts.is_input and is_muted:map(function(muted)
                        return muted and icons.mic_muted or icons.mic
                    end) or nil,
                    icon_size = 13,
                    resting_opacity = 0.75,
                    accessible_name = "Toggle " .. opts.title .. " mute",
                    on_click = function()
                        local dev = active_device(mantle.audio:get(), devices_key)
                        if dev then
                            mantle.audio:toggle_mute(dev.id)
                        end
                    end,
                },
            },
        },
        slider {
            name = "pond_audio_" .. tab_name,
            signal = mantle.audio,
            read = function(audio)
                local dev = active_device(audio, devices_key)
                return dev and dev.volume and math.min(100, dev.volume) or nil
            end,
            on_commit = function(vol)
                local dev = active_device(mantle.audio:get(), devices_key)
                if dev then
                    mantle.audio:set_volume(dev.id, vol)
                end
            end,
            max = 100,
            steps = 100,
            muted = is_muted,
            variant = "drawer",
            width = theme.panel.field_width,
            accessible_name = opts.title .. " volume",
        },
        peak_bar(devices_key, is_muted),
    }

    if opts.note then
        block_children[#block_children + 1] = text {
            content = opts.note,
            visible = opts.note:map(function(s) return s ~= "" end),
            width = "fill",
            elide = "end",
            font = theme.font.body,
            font_size = theme.font.xs,
            foreground = theme.color("text"),
            opacity = 0.55,
        }
    end

    return column {
        width = "fill",
        padding = { left = 20, right = 20 },
        spacing = 4,
        children = block_children,
    }
end

-- App stream rows (speech-dispatcher's idle `sd_*` outputs filtered out, as in `mantle/`).
local app_streams = mantle.audio:map(function(audio)
    local out = {}
    for _, app in ipairs((audio and audio.apps) or {}) do
        if not (app.binary or ""):match("^sd_") then
            -- Exclude live volume/mute from the keyed entry so dragging a slider never rebuilds rows.
            out[#out + 1] = {
                id = app.id,
                key = "app_" .. tostring(app.id),
                name = app.name or app.process_name or app.binary or "Application",
                binary = app.binary,
                process_name = app.process_name,
                icon = app.icon,
                recording = app.recording == true,
            }
        end
    end
    return out
end, {})

local function app_stream_row(item)
    local app_id = item.id
    local app_meta = mantle.applications:map(function(apps)
        local entry = util.app_entry(apps, item.binary)
            or util.app_entry(apps, item.process_name)
            or util.app_entry(apps, item.name)
        return {
            name = (entry and entry.name) or item.name,
            icon = (entry and entry.icon) or item.icon or "",
        }
    end, { name = item.name, icon = item.icon or "" })

    local is_muted = mantle.audio:map(function(audio)
        local stream = util.find(audio.apps or {}, function(s) return s.id == app_id end)
        return stream ~= nil and stream.muted == true
    end, false)

    local leading = app_meta:map(function(meta)
        if meta.icon ~= "" then
            return {
                icon {
                    name = meta.icon,
                    size = 16,
                    align_v = "center",
                },
            }
        end
        return {
            text {
                content = item.recording and icons.mic or icons.music_note,
                font_size = 14,
                foreground = theme.color("text"),
                opacity = 0.7,
                align_v = "center",
            },
        }
    end)

    return column {
        width = theme.panel.field_width,
        spacing = 2,
        children = {
            row {
                width = "fill",
                height = 22,
                spacing = 8,
                align_v = "center",
                children = {
                    rect {
                        width = 16,
                        height = 16,
                        align_v = "center",
                        children = leading,
                    },
                    text {
                        content = app_meta:map(function(meta) return meta.name end),
                        width = "fill",
                        elide = "end",
                        font = theme.font.body,
                        font_size = theme.font.sm,
                        font_weight = 500,
                        foreground = theme.color("text"),
                        align_v = "center",
                    },
                    icon_button {
                        id = "audio_app_mute_" .. tostring(app_id),
                        width = 22,
                        height = 22,
                        radius = 6,
                        icon = is_muted:map(function(muted)
                            return muted and icons.asset.volume_mute or icons.asset.sound
                        end),
                        icon_size = 12,
                        resting_opacity = 0.65,
                        accessible_name = "Mute " .. item.name,
                        on_click = function()
                            mantle.audio:set_app_muted(app_id, not is_muted:get())
                        end,
                    },
                },
            },
            slider {
                name = "pond_audio_app_" .. tostring(app_id),
                signal = mantle.audio,
                read = function(audio)
                    local stream = util.find(audio.apps or {}, function(s) return s.id == app_id end)
                    return stream and stream.volume and math.min(100, stream.volume) or nil
                end,
                on_commit = function(vol)
                    mantle.audio:set_app_volume(app_id, vol)
                end,
                max = 100,
                steps = 100,
                muted = is_muted,
                variant = "drawer",
                width = theme.panel.field_width,
                accessible_name = item.name .. " volume",
            },
        },
    }
end

-- Page 1 (root): Output + Input sliders with peak meters + App Mixer -> Devices button.
local function build_mixer_page()
    local mic_note = mantle.privacy:map(function(privacy)
        return audio_lib.used_by(privacy.microphone_users) or ""
    end, "")

    local has_apps = app_streams:map(function(items)
        return #items > 0
    end)

    return column {
        width = theme.panel.width,
        children = {
            drawer.header({
                drawer.title("Audio"),
                rect { width = "fill" },
                icon_button {
                    id = "audio_open_devices",
                    width = 32,
                    height = 32,
                    radius = 10,
                    icon = icons.asset.audio_mixer,
                    icon_width = 18,
                    icon_height = 17,
                    rotate = -90,
                    resting_opacity = 0.7,
                    accessible_name = "Audio devices",
                    on_click = function()
                        ui_state.push_drawer_page("devices", { tab = devices_tab:get() })
                    end,
                },
            }, 18),
            drawer.divider(),
            column {
                width = "fill",
                padding = { top = 12, bottom = 14 },
                spacing = 12,
                children = {
                    channel_block { title = "Output", is_input = false },
                    channel_block { title = "Input", is_input = true, note = mic_note },
                },
            },
            drawer.divider(),
            column {
                width = "fill",
                padding = { left = 20, right = 20, top = 10, bottom = 14 },
                spacing = 8,
                children = {
                    row {
                        width = "fill",
                        align_v = "center",
                        children = {
                            text {
                                content = "Applications",
                                font = theme.font.body,
                                font_size = theme.font.sm,
                                font_weight = 500,
                                foreground = theme.color("text"),
                                opacity = 0.65,
                            },
                            rect { width = "fill" },
                            text {
                                content = app_streams:map(function(items)
                                    return #items > 0 and tostring(#items) or ""
                                end),
                                font = theme.font.body,
                                font_size = theme.font.xs,
                                foreground = theme.color("text"),
                                opacity = 0.45,
                            },
                        },
                    },
                    list {
                        width = theme.panel.field_width,
                        max_height = 168,
                        visible = has_apps,
                        spacing = 10,
                        scroll = scroll("pond_audio_apps_scroll"),
                        items = app_streams,
                        key = function(item) return item.key end,
                        each = app_stream_row,
                    },
                    text {
                        content = "No active app streams",
                        visible = has_apps:map(function(has) return not has end),
                        font = theme.font.body,
                        font_size = theme.font.sm,
                        foreground = theme.color("text"),
                        opacity = 0.45,
                    },
                },
            },
        },
    }
end

-- Page 2 (pushed): Pond `audio/Devices.qml` (Output / Input serif tabs + slider + radio device rows).
local function build_devices_page()
    local function tab_button(tab_id, label)
        local tab_hover = hover("pond_audio_tab_" .. tab_id)
        return rect {
            height = 40,
            padding = { left = 4, right = 12 },
            hover = tab_hover,
            cursor = "pointer",
            accessible_name = label .. " devices",
            on_click = function()
                devices_tab:set(tab_id)
            end,
            children = {
                text {
                    content = label,
                    font = theme.font.title,
                    font_size = theme.font.heading,
                    font_weight = 400,
                    foreground = theme.color("text"),
                    opacity = computed({ devices_tab, tab_hover }, function(active, hovered)
                        return active == tab_id and 1 or (hovered and 0.6 or 0.3)
                    end),
                    align_v = "center",
                    animate = { opacity = { duration = theme.panel.control_duration, easing = "out_cubic" } },
                },
            },
        }
    end

    local tab_muted = computed({ devices_tab, mantle.audio }, function(tab, audio)
        local dev = active_device(audio, tab == "input" and "sources" or "sinks")
        return dev ~= nil and dev.muted == true
    end, false)

    local device_items = computed({ devices_tab, mantle.audio }, function(tab, audio)
        if not audio then
            return {}
        end
        local direction = tab == "input" and audio_lib.DIRECTIONS[2] or audio_lib.DIRECTIONS[1]
        local out = {}
        for _, dev in ipairs(audio[direction.devices] or {}) do
            out[#out + 1] = {
                kind = "device",
                key = tab .. ":dev:" .. tostring(dev.id),
                id = dev.id,
                title = audio_lib.device_name(dev) or dev.name or "Unknown",
                selected = dev.active == true,
                is_input = direction.is_input,
            }
        end
        for _, creator in ipairs(audio_lib.creators(audio, direction)) do
            out[#out + 1] = {
                kind = "profile",
                key = tab .. ":prof:" .. tostring(creator.card) .. ":" .. tostring(creator.index),
                card = creator.card,
                index = creator.index,
                suffix = creator.suffix,
                title = creator.title,
                selected = false,
                is_input = direction.is_input,
                devices_key = direction.devices,
            }
        end
        return out
    end, {})

    local function device_row(item)
        local row_hover = hover("pond_audio_dev_" .. item.key)
        return row {
            width = theme.panel.row_width,
            height = theme.panel.audio_row_height,
            radius = theme.panel.row_radius,
            padding = { left = 12, right = 12 },
            spacing = 8,
            hover = row_hover,
            background = computed({ theme.current, row_hover }, function(palette, hovered)
                return hovered and palette.drawerRowHover or theme.transparent
            end),
            animate = { background = { duration = theme.panel.control_duration, easing = "out_cubic" } },
            accessible_name = item.title,
            on_click = function()
                if item.kind == "device" then
                    if item.is_input then
                        mantle.audio:set_default_source(item.id)
                    else
                        mantle.audio:set_default_sink(item.id)
                    end
                else
                    expect_device(item.devices_key, item.card, item.suffix)
                    mantle.audio:set_card_profile(item.card, item.index)
                end
            end,
            children = {
                text {
                    content = item.title,
                    width = "fill",
                    elide = "end",
                    font = theme.font.body,
                    font_size = theme.font.md,
                    font_weight = 500,
                    foreground = theme.color("text"),
                    align_v = "center",
                },
                rect {
                    width = 16,
                    height = 16,
                    radius = 8,
                    align_v = "center",
                    background = item.selected and theme.color("text") or theme.transparent,
                    border_width = item.selected and 0 or 1,
                    border_color = theme.radio_border,
                    children = item.selected and {
                        image {
                            source = icons.asset.check,
                            width = 12,
                            height = 12,
                            fit = "contain",
                            align_h = "center",
                            align_v = "center",
                        },
                    } or nil,
                },
            },
        }
    end

    return column {
        width = theme.panel.width,
        children = {
            row {
                width = "fill",
                height = 52,
                padding = { left = 16, right = 48, top = 8 },
                spacing = 4,
                align_v = "center",
                children = {
                    tab_button("output", "Output"),
                    tab_button("input", "Input"),
                },
            },
            rect {
                width = "fill",
                padding = { left = 20, right = 20, bottom = 10 },
                children = {
                    slider {
                        name = "pond_audio_devices_vol",
                        signal = computed({ devices_tab, mantle.audio }, function(tab, audio)
                            return { tab = tab, audio = audio }
                        end),
                        read = function(payload)
                            local devices_key = payload.tab == "input" and "sources" or "sinks"
                            local dev = active_device(payload.audio, devices_key)
                            return dev and dev.volume and math.min(100, dev.volume) or nil
                        end,
                        on_commit = function(vol)
                            local devices_key = devices_tab:get() == "input" and "sources" or "sinks"
                            local dev = active_device(mantle.audio:get(), devices_key)
                            if dev then
                                mantle.audio:set_volume(dev.id, vol)
                            end
                        end,
                        max = 100,
                        steps = 100,
                        muted = tab_muted,
                        variant = "drawer",
                        width = theme.panel.field_width,
                        accessible_name = "Device volume",
                    },
                },
            },
            drawer.divider(),
            column {
                width = "fill",
                padding = { left = 8, right = 8, top = 8, bottom = 8 },
                children = {
                    list {
                        width = theme.panel.row_width,
                        max_height = 200,
                        scroll = scroll("pond_audio_devices_scroll"),
                        items = device_items,
                        key = function(item) return item.key end,
                        each = device_row,
                    },
                    text {
                        content = devices_tab:map(function(tab)
                            return tab == "input" and "No input devices" or "No output devices"
                        end),
                        visible = device_items:map(function(items) return #items == 0 end),
                        margin = { left = 12, top = 8, bottom = 8 },
                        font = theme.font.body,
                        font_size = theme.font.md,
                        font_weight = 500,
                        foreground = theme.color("text"),
                        opacity = 0.5,
                    },
                },
            },
        },
    }
end

return drawer.surface {
    kind = KIND,
    open = open,
    stack = stack,
    pages = {
        drawer = build_mixer_page,
        devices = build_devices_page,
    },
}
