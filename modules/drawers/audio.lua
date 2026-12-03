-- Pond stacked Audio drawer (`audio/{Panel,Devices,DeviceRow,Mixer,MixerChannel}.qml`) backed by
-- `mantle.audio` and `lib/audio.lua`: root page Devices (Output / Input tabs, one slider, radio
-- device list) -> pushed Mixer (Master slider + four vertical app faders per page).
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
local P = theme.panel
local open = ui_state.drawer_showing(KIND)
local stack = ui_state.drawer_stack_for(KIND)
local devices_tab = disclosure.state("pond_audio_devices_tab", "output")
local mixer_page = disclosure.state("pond_audio_mixer_page", 0)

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

-- Dragging the volume unmutes (`audio/State.qml:78,85`).
local function set_device_volume(devices_key, vol)
    local dev = active_device(mantle.audio:get(), devices_key)
    if dev then
        if dev.muted then
            mantle.audio:set_muted(dev.id, false)
        end
        mantle.audio:set_volume(dev.id, vol)
    end
end

-- Pond hides a device whose ports are all "not available" (`audio/State.qml:20,141`): here the
-- card's ports of its direction under the active profile; a card-less device always shows.
local function unplugged(audio, dev, direction)
    local card = dev.card and util.find(audio.cards or {}, function(c) return c.device == dev.card end)
    local ports = card and util.filter(card.ports, function(port)
        return port.direction == direction.port
            and util.find(port.profiles, function(index) return index == card.active end) ~= nil
    end) or {}
    return #ports > 0 and util.find(ports, function(port) return port.available end) == nil
end

local function text_alpha(alpha)
    return theme.current:map(function(palette)
        return theme.with_opacity(palette.text, alpha)
    end)
end

-- Places a child at Pond's absolute `x`/`y` inside a stacking `rect`.
local function at(x, y, node)
    node.align_h = "start"
    node.align_v = "start"
    node.margin = { left = x, top = y }
    return node
end

local function divider(y)
    return at(20, y, rect { width = P.field_width, height = 1, background = theme.color("outline") })
end

local function master_slider(name, devices_key, muted)
    return slider {
        name = name,
        signal = mantle.audio,
        read = function(audio)
            local dev = active_device(audio, devices_key)
            return dev and dev.volume and math.min(100, dev.volume) or nil
        end,
        on_commit = function(vol)
            set_device_volume(devices_key, vol)
        end,
        max = 100,
        steps = 100,
        muted = muted,
        variant = "drawer",
        width = P.field_width,
        accessible_name = "Volume",
    }
end

-- Root page: `audio/Devices.qml`.
local function build_devices_page()
    local function tab_button(tab_id, label, x, width, label_x)
        local tab_hover = hover("pond_audio_tab_" .. tab_id)
        return at(x, 12, rect {
            width = width,
            height = 40,
            hover = tab_hover,
            cursor = "pointer",
            accessible_name = label .. " devices",
            on_click = function()
                devices_tab:set(tab_id)
            end,
            children = {
                text {
                    content = label,
                    margin = { left = label_x },
                    font = theme.font.title,
                    font_size = theme.font.heading,
                    font_weight = 400,
                    foreground = theme.color("text"),
                    opacity = computed({ devices_tab, tab_hover }, function(active, hovered)
                        return active == tab_id and 1 or (hovered and 0.6 or 0.3)
                    end),
                    align_v = "center",
                    animate = { opacity = { duration = P.control_duration, easing = "out_cubic" } },
                },
            },
        })
    end

    local device_items = computed({ devices_tab, mantle.audio }, function(tab, audio)
        if not audio then
            return {}
        end
        local direction = tab == "input" and audio_lib.DIRECTIONS[2] or audio_lib.DIRECTIONS[1]
        local out = {}
        for _, dev in ipairs(util.filter(audio[direction.devices] or {}, function(candidate)
            return not unplugged(audio, candidate, direction)
        end)) do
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
            width = P.row_width,
            height = P.audio_row_height,
            radius = P.row_radius,
            padding = { left = 12, right = 12 },
            spacing = 8,
            hover = row_hover,
            background = computed({ theme.current, row_hover }, function(palette, hovered)
                return hovered and palette.drawerRowHover or theme.transparent
            end),
            animate = { background = { duration = P.control_duration, easing = "out_cubic" } },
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

    -- `114 + rows * audioRowHeight`, one to four rows (`Devices.qml:17-18,31`).
    local page_height = device_items:map(function(items)
        return 114 + math.max(1, math.min(4, #items)) * P.audio_row_height
    end)
    local scroller = scroll("pond_audio_devices_scroll")

    return rect {
        width = P.width,
        height = page_height,
        children = {
            tab_button("output", "Output", 16, 75, 3.5),
            tab_button("input", "Input", 91, 65, 5.5),
            at(264, 18, icon_button {
                id = "audio_open_mixer",
                width = 32,
                height = 32,
                radius = 10,
                icon = icons.asset.audio_mixer,
                icon_width = 18,
                icon_height = 17,
                rotate = -90,
                resting_opacity = 0.7,
                accessible_name = "Mixer",
                on_click = function()
                    ui_state.push_drawer_page("mixer", {})
                end,
            }),
            at(20, 55, rect {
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
                            set_device_volume(devices_tab:get() == "input" and "sources" or "sinks", vol)
                        end,
                        max = 100,
                        steps = 100,
                        -- Only the output shows muted (`Devices.qml:93`).
                        muted = computed({ devices_tab, mantle.audio }, function(tab, audio)
                            local dev = tab == "output" and active_device(audio, "sinks")
                            return dev and dev.muted == true or false
                        end, false),
                        variant = "drawer",
                        width = P.field_width,
                        accessible_name = "Device volume",
                    },
                },
            }),
            divider(97),
            at(8, 98, list {
                width = P.row_width,
                height = page_height:map(function(h) return h - 98 end),
                padding = { top = 8, bottom = 8 },
                scroll = scroller,
                items = device_items,
                key = function(item) return item.key end,
                each = device_row,
            }),
            at(20, 114, text {
                content = devices_tab:map(function(tab)
                    return tab == "input" and "No input devices" or "No output devices"
                end),
                visible = device_items:map(function(items) return #items == 0 end),
                height = 24,
                font = theme.font.body,
                font_size = theme.font.md,
                font_weight = 500,
                foreground = theme.color("text"),
                opacity = 0.5,
            }),
            at(0, 98, rect {
                width = "fill",
                height = 16,
                hittable = false,
                background = theme.scroll_shade,
                opacity = scroller:map(function(offset) return offset > 0.5 and 1 or 0 end),
                animate = { opacity = { duration = P.control_duration, easing = "out_cubic" } },
            }),
        },
    }
end

-- Playback streams grouped by app name, newest first (`audio/State.qml:32-47`).
local app_groups = mantle.audio:map(function(audio)
    local streams = {}
    for _, stream in ipairs(audio.apps or {}) do
        if not stream.recording and not (stream.binary or ""):match("^sd_") then
            streams[#streams + 1] = stream
        end
    end
    table.sort(streams, function(a, b) return a.id > b.id end)
    local groups, by_name = {}, {}
    for _, stream in ipairs(streams) do
        local name = stream.name or stream.process_name or stream.binary or "Application"
        local group = by_name[name]
        if not group then
            group = { name = name, binary = stream.binary, process_name = stream.process_name, icon = stream.icon, streams = {} }
            by_name[name] = group
            groups[#groups + 1] = group
        end
        group.streams[#group.streams + 1] = stream
    end
    return groups
end, {})

local page_count = app_groups:map(function(groups)
    return math.max(1, math.ceil(#groups / 4))
end)

local function column_x(index)
    return math.floor(37 + index * (P.width - 74) / 3 + 0.5)
end

-- Fader geometry (`MixerChannel.qml`): 0-200 % over a 180 px track padded 13 px, 100 % at y 114.
local FADER_TOP, FADER_PAD, FADER_SPAN = 24, 13, 154

local function handle_y(volume)
    return FADER_TOP + FADER_PAD + (1 - volume / 200) * FADER_SPAN
end

-- One of four fixed slots on the current page; state is per slot, never per stream id.
local function mixer_channel(slot)
    local app = computed({ app_groups, mixer_page }, function(groups, page)
        return groups[page * 4 + slot + 1]
    end)
    local has_app = app:map(function(group) return group ~= nil end)
    local pending = state("pond_audio_fader_" .. slot, -1)
    local release_timer

    local volume = computed({ app, pending }, function(group, held)
        if held >= 0 then
            return held
        end
        local first = group and group.streams[1]
        return math.max(0, math.min(200, first and first.volume or 100))
    end, 100)
    local center = volume:map(handle_y)
    local offset = volume:map(function(v) return math.floor(v + 0.5) - 100 end)

    -- ponytail: `set_app_volume` clamps to 0-100 %, so the upper half of Pond's 0-200 % fader is
    -- unreachable. Upgrade when the engine allows stream boost.
    local function commit(value)
        local group = app:get()
        if not group then
            return
        end
        for _, stream in ipairs(group.streams) do
            if stream.muted then
                mantle.audio:set_app_muted(stream.id, false)
            end
            mantle.audio:set_app_volume(stream.id, math.min(100, value))
        end
    end

    -- ponytail: Pond lights the dot from a per-stream peak meter; `set_level_meters` takes only
    -- device ids, so a stream linked to a device counts as live. Upgrade with per-stream meters.
    local live = app:map(function(group)
        return group ~= nil and util.find(group.streams, function(s) return s.target ~= nil end) ~= nil
    end)

    local meta = computed({ app, mantle.applications }, function(group, apps)
        if not group then
            return { icon = "" }
        end
        local entry = util.app_entry(apps, group.binary)
            or util.app_entry(apps, group.process_name)
            or util.app_entry(apps, group.name)
        return { icon = (entry and entry.icon) or group.icon or "" }
    end, { icon = "" })

    local faint = text_alpha(0.2)
    return at(column_x(slot) - 13, 112, rect {
        width = 26,
        height = 236,
        children = {
            -- Live dot.
            at(7, 0, rect {
                width = 12,
                height = 12,
                radius = 6,
                background = live:map(function(on) return on and theme.battery_charging or theme.transparent end),
                border_width = live:map(function(on) return on and 0 or 1 end),
                border_color = faint,
            }),
            -- Track outline.
            at(7, 24, rect { width = 12, height = 180, radius = 6, border_width = 1, border_color = faint }),
            -- Fill from 100 % to the handle.
            rect {
                visible = has_app,
                width = 8,
                align_h = "start",
                align_v = "start",
                margin = center:map(function(cy) return { left = 9, top = math.min(114, cy) } end),
                height = center:map(function(cy) return math.abs(cy - 114) end),
                background = theme.current:map(function(palette)
                    return theme.with_opacity(palette.sliderFill, 0.5)
                end),
            },
            -- Drag area (`T.Slider`, 26 x 180 at y 24).
            at(0, FADER_TOP, rect {
                visible = has_app,
                width = 26,
                height = 180,
                cursor = "pointer",
                accessible_name = app:map(function(group) return group and group.name .. " volume" or "" end),
                on_drag = function(_, pointer, phase)
                    local value = (1 - (pointer.y - FADER_PAD) / FADER_SPAN) * 200
                    value = math.floor(math.max(0, math.min(100, value)) + 0.5)
                    if release_timer then
                        release_timer:cancel()
                        release_timer = nil
                    end
                    pending:set(value)
                    commit(value)
                    if phase == "end" then
                        release_timer = timer(1000, function()
                            release_timer = nil
                            pending:set(-1)
                        end)
                    end
                end,
            }),
            -- Handle with the offset from 100 % inside and its sign beside it.
            rect {
                visible = has_app,
                width = 26,
                height = 26,
                radius = 13,
                align_h = "start",
                align_v = "start",
                hittable = false,
                translate = center:map(function(cy) return { x = 0, y = cy - 13 } end),
                background = theme.color("sliderFill"),
                border_width = 1,
                border_color = theme.color("border"),
                children = {
                    text {
                        content = offset:map(function(o) return tostring(math.abs(o)) end),
                        visible = offset:map(function(o) return o ~= 0 end),
                        margin = { top = 1 },
                        font = theme.font.body,
                        font_size = theme.font.md,
                        font_weight = 500,
                        foreground = theme.color("surface"),
                        align_h = "center",
                        align_v = "center",
                    },
                },
            },
            rect {
                visible = computed({ has_app, offset }, function(on, o) return on and o ~= 0 end),
                width = 26,
                height = 26,
                align_h = "start",
                align_v = "start",
                hittable = false,
                translate = center:map(function(cy) return { x = -30, y = cy - 13 } end),
                children = {
                    text {
                        content = offset:map(function(o) return o > 0 and "+" or "-" end),
                        font = theme.font.body,
                        font_size = theme.font.label,
                        font_weight = 500,
                        foreground = theme.color("text"),
                        align_h = "end",
                        align_v = "center",
                    },
                },
            },
            -- App icon, or an empty ring for a free slot.
            at(3, 216, rect {
                width = 20,
                height = 20,
                radius = 10,
                border_width = has_app:map(function(on) return on and 0 or 1 end),
                border_color = faint,
                children = meta:map(function(m)
                    return m.icon ~= "" and { icon { name = m.icon, size = 20 } } or {}
                end),
            }),
        },
    })
end

-- Pushed page: `audio/Mixer.qml`.
local function build_mixer_page()
    local output_muted = mantle.audio:map(function(audio)
        local dev = active_device(audio, "sinks")
        return dev ~= nil and dev.muted == true
    end, false)
    local paged = page_count:map(function(count) return count > 1 end)
    local faint = text_alpha(0.1)

    local children = {
        -- "Master" at y 16.5, centred where the drawer header centres a y 19.5 title, 3 px higher.
        at(20, 0, rect { height = 61, children = { drawer.title("Master") } }),
        at(20, 48, rect { children = { master_slider("pond_audio_master", "sinks", output_muted) } }),
        divider(92),
    }
    -- Baseline segments at y 226 between the faders.
    local segments = { { column_x(0) - 28, column_x(0) - 20 } }
    for index = 1, 3 do
        segments[#segments + 1] = { column_x(index - 1) + 20, column_x(index) - 20 }
    end
    segments[#segments + 1] = { column_x(3) + 20, column_x(3) + 28 }
    for _, seg in ipairs(segments) do
        children[#children + 1] = at(seg[1], 226, rect { width = seg[2] - seg[1], height = 1, background = faint })
    end
    for index = 0, 3 do
        local x = index % 2 == 1 and column_x(3) + 24 or column_x(0) - 24
        local y = index < 2 and 141.5 or 310.5
        children[#children + 1] = at(x - 13, y - 13, rect {
            width = 26,
            height = 26,
            children = {
                text {
                    content = index < 2 and "+" or "-",
                    font = theme.font.body,
                    font_size = theme.font.label,
                    foreground = theme.color("text"),
                    opacity = 0.4,
                    align_h = "center",
                    align_v = "center",
                },
            },
        })
    end
    for slot = 0, 3 do
        children[#children + 1] = mixer_channel(slot)
    end
    local function pager(id, x, rotate, step)
        return at(x, 368, icon_button {
            id = id,
            width = 24,
            height = 24,
            radius = 6,
            visible = paged,
            icon = icons.asset.appearance_chevron,
            icon_size = 16,
            rotate = rotate,
            resting_opacity = 1,
            accessible_name = step < 0 and "Previous apps" or "Next apps",
            on_click = function()
                local count = page_count:get()
                mixer_page:set((mixer_page:get() + step + count) % count)
            end,
        })
    end
    children[#children + 1] = pager("audio_mixer_prev", column_x(0) - 12, 90, -1)
    children[#children + 1] = pager("audio_mixer_next", column_x(3) - 12, -90, 1)
    children[#children + 1] = rect {
        width = "fill",
        align_v = "start",
        margin = { top = 376 },
        visible = paged,
        children = {
            row {
                align_h = "center",
                spacing = 8,
                children = computed({ page_count, mixer_page, theme.current }, function(count, current, palette)
                    local dots = {}
                    for index = 0, count - 1 do
                        dots[#dots + 1] = rect {
                            width = 8,
                            height = 8,
                            radius = 4,
                            background = index == current and palette.sliderFill or theme.transparent,
                            border_width = index == current and 0 or 1,
                            border_color = theme.with_opacity(palette.sliderFill, 0.6),
                        }
                    end
                    return dots
                end),
            },
        },
    }

    -- Keep the page in range as apps come and go (`Mixer.qml:17`).
    page_count:on_change(function(count)
        if mixer_page:get() > count - 1 then
            mixer_page:set(count - 1)
        end
    end)

    return rect {
        width = P.width,
        height = paged:map(function(on) return on and 417 or 372 end),
        children = children,
    }
end

return drawer.surface {
    kind = KIND,
    open = open,
    stack = stack,
    pages = {
        drawer = build_devices_page,
        mixer = build_mixer_page,
    },
}
