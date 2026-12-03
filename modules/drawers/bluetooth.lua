-- Pond stacked Bluetooth drawer (`bluetooth/{Panel,Devices,Nearby,Details,DeviceRow}.qml`)
-- backed by `mantle.bluetooth` (plus BlueZ codec profiles from `mantle.audio.cards`).
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local ui_state = require("lib.ui_state")
local disclosure = require("lib.disclosure")
local drawer = require("components.drawer")
local toggle = require("components.toggle")

local KIND = "bluetooth"
local open = ui_state.drawer_showing(KIND)
local stack = ui_state.drawer_stack_for(KIND)
local details_sel = ui_state.drawer_selection(KIND, "details")
-- Pond's `errorText` for a tap on a blocked device (`bluetooth/State.qml:73`).
local bt_error = disclosure.state("pond_bt_error", "")
local BLOCKED = "This device is blocked in Bluetooth settings."

local top_page = stack:map(function(entries)
    local last = entries and entries[#entries]
    return last and last.page or "drawer"
end)

-- Scan only while the Nearby page is actively shown (`bluetooth/Panel.qml:10-13`).
local discovery_active = computed({ open, top_page }, function(is_open, page)
    return is_open and page == "nearby"
end, false)

discovery_active:on_change(function(active)
    if active then
        mantle.bluetooth:start_discovery()
    else
        mantle.bluetooth:stop_discovery()
    end
end)

-- The device tapped in Nearby: once it pairs or connects, the stack returns to the list
-- (`bluetooth/Panel.qml:22-26,32-33,44-51`).
---@type string?
local nearby_mac = nil

local function settled(devices, mac)
    return util.find(devices or {}, function(d) return d.mac == mac and d.busy == nil end) ~= nil
end

mantle.bluetooth:on_change(function(bt)
    if not (nearby_mac and bt and open:get()) then
        return
    end
    if settled(bt.connected_devices, nearby_mac) or settled(bt.paired_devices, nearby_mac) then
        nearby_mac = nil
        local entries = ui_state.drawer_stack:get() or {}
        for i = #entries, 2, -1 do
            if entries[i].page ~= "nearby" and entries[i].page ~= "details" then
                break
            end
            ui_state.pop_drawer_page()
        end
    end
end)

-- Leaving Nearby, or closing the drawer over it, declines its pending pairing question
-- (`bluetooth/Panel.qml:14-17`).
-- ponytail: `mantle.bluetooth` has no CancelPairing, so a pair with no question open runs on.
local nearby_shown = computed({ open, stack }, function(is_open, entries)
    return is_open and util.find(entries or {}, function(entry) return entry.page == "nearby" end) ~= nil
end, false)

nearby_shown:on_change(function(shown)
    if shown then
        return
    end
    local request = (mantle.bluetooth:get() or {}).pairing_request
    if request and request.mac == nearby_mac then
        mantle.bluetooth:answer_pairing(request.mac, false)
    end
    nearby_mac = nil
end)

-- Pond's two-frame `StatusAnimation`: the frames swap every 750 ms, with no timer in Lua.
local function status_animation(first, second, size, visible)
    local function frame(source, from, to)
        return image {
            source = source,
            width = size,
            height = size,
            fit = "contain",
            opacity = from,
            animate = {
                opacity = {
                    duration = 750,
                    loops = "infinite",
                    keyframes = { from, from, { value = to, duration = 0 }, to, { value = from, duration = 0 } },
                },
            },
        }
    end
    return rect {
        width = size,
        height = size,
        align_v = "center",
        visible = visible,
        children = { frame(first, 1, 0), frame(second, 0, 1) },
    }
end

-- UPower peripherals by MAC, from the `…_dev_AA_BB_…` object path (`bluetooth/Devices.js:20-31`).
-- ponytail: `PeripheralBattery` carries no native path, so this reads the MAC out of its `id`.
local peripherals = mantle.battery:map(function(battery)
    local out = {}
    for _, power in ipairs(battery.peripherals or {}) do
        local mac = power.id:match("%x%x_%x%x_%x%x_%x%x_%x%x_%x%x")
        if mac then
            out[mac:gsub("_", ":"):upper()] = {
                percent = power.percent,
                -- `name` falls back to the object name when UPower has no model or vendor.
                model = power.name ~= power.id:match("[^/]+$") and power.name or nil,
            }
        end
    end
    return out
end, {})

-- BlueZ's own battery first, then UPower's.
local function battery_of(dev, powers)
    local power = powers[dev.mac]
    return dev.battery or (power and power.percent)
end

-- `battery/Indicator.qml`: the outline filled to the charge.
local function battery_indicator(percent)
    return rect {
        width = 16,
        height = 16,
        align_v = "center",
        children = {
            icon { name = icons.asset.battery_outline, size = 16, foreground = theme.color("text") },
            rect {
                width = 4,
                height = math.floor(9 * math.max(0, math.min(100, percent)) / 100 + 0.5),
                align_v = "end",
                margin = { left = 6, bottom = 3 },
                background = theme.color("text"),
            },
        },
    }
end

-- Pond's `activate`: a blocked device only explains itself (`bluetooth/State.qml:71-75`).
local function activate(dev, connected, paired)
    if dev.blocked then
        bt_error:set(BLOCKED)
        return
    end
    bt_error:set("")
    if connected then
        mantle.bluetooth:disconnect(dev.mac)
    elseif paired then
        mantle.bluetooth:connect(dev.mac)
    else
        mantle.bluetooth:pair(dev.mac)
    end
end

local CATEGORY_ICONS = {
    headphones = icons.asset.bt_headphone,
    headset = icons.asset.bt_headphone,
    keyboard = icons.asset.bt_keyboard,
    mouse = icons.asset.bt_mouse,
    phone = icons.asset.bt_phone,
    computer = icons.asset.bt_logo,
    generic = icons.asset.bt_logo,
}

local CATEGORY_LABELS = {
    headphones = "Headphones",
    headset = "Headset",
    keyboard = "Keyboard",
    mouse = "Mouse",
    phone = "Phone",
    computer = "Computer",
    generic = "Bluetooth device",
}

local function device_icon(device)
    return CATEGORY_ICONS[device and device.category or "generic"] or icons.asset.bt_logo
end

local function display_name(device)
    return (device and (device.name or "") ~= "" and device.name) or (device and device.mac) or "Bluetooth device"
end

-- Project only Bluetooth cards with available codecs so unrelated audio pushes never churn BT rows.
local bt_cards = mantle.audio:map(function(audio)
    local out = {}
    for _, card in ipairs((audio and audio.cards) or {}) do
        if card.mac ~= nil then
            local options = {}
            for _, profile in ipairs(card.profiles or {}) do
                if profile.codec and profile.available then
                    options[#options + 1] = { index = profile.index, codec = profile.codec }
                end
            end
            if #options > 0 then
                local active = util.find(card.profiles or {}, function(p) return p.index == card.active end)
                out[card.mac] = {
                    device = card.device,
                    active = card.active,
                    active_codec = active and active.codec or nil,
                    options = options,
                }
            end
        end
    end
    return out
end, {})

-- Pond `bluetooth/DeviceRow.qml` shared by Paired and Nearby lists.
local function device_row(entry, prefix)
    local dev = entry.device
    local row_hover = hover("pond_bt_" .. prefix .. "_" .. dev.mac)
    local info_hover = hover("pond_bt_info_" .. prefix .. "_" .. dev.mac)
    local show_battery = entry.connected and entry.battery ~= nil
    local busy = dev.busy ~= nil

    local trailing = {}

    -- Hover info button -> Details page.
    trailing[#trailing + 1] = rect {
        width = 28,
        height = 28,
        radius = 8,
        align_v = "center",
        visible = row_hover,
        hover = info_hover,
        accessible_name = "Details for " .. display_name(dev),
        on_click = function()
            ui_state.push_drawer_page("details", { mac = dev.mac })
        end,
        children = {
            image {
                source = icons.asset.bt_info,
                width = 16,
                height = 16,
                fit = "contain",
                opacity = info_hover:map(function(h) return h and 1 or 0.6 end),
                align_h = "center",
                align_v = "center",
            },
        },
    }

    if show_battery then
        trailing[#trailing + 1] = rect {
            width = 1,
            height = 16,
            align_v = "center",
            visible = row_hover,
            background = theme.color("outline"),
        }
        trailing[#trailing + 1] = battery_indicator(entry.battery)
        trailing[#trailing + 1] = text {
            content = string.format("%d%%", entry.battery),
            font = theme.font.body,
            font_size = theme.font.md,
            font_weight = 500,
            foreground = theme.color("text"),
            opacity = 0.85,
            align_v = "center",
        }
    end

    trailing[#trailing + 1] = rect {
        width = 1,
        height = 16,
        align_v = "center",
        visible = show_battery and true or row_hover,
        background = theme.color("outline"),
    }

    if busy then
        trailing[#trailing + 1] = status_animation(icons.asset.bt_connecting_1, icons.asset.bt_connecting_2, 16)
    else
        trailing[#trailing + 1] = rect {
            width = 16,
            height = 16,
            radius = 8,
            align_v = "center",
            background = entry.connected and theme.color("text") or theme.transparent,
            border_width = entry.connected and 0 or 1,
            border_color = theme.radio_border,
            children = entry.connected and {
                image {
                    source = icons.asset.bt_check,
                    width = 12,
                    height = 12,
                    fit = "contain",
                    align_h = "center",
                    align_v = "center",
                },
            } or nil,
        }
    end

    return row {
        width = theme.panel.row_width,
        height = theme.panel.row_height,
        radius = theme.panel.row_radius,
        padding = { left = 12, right = 12 },
        spacing = 8,
        hover = row_hover,
        background = computed({ theme.current, row_hover }, function(palette, hovered)
            return hovered and palette.drawerRowHover or theme.transparent
        end),
        animate = { background = { duration = theme.panel.control_duration, easing = "out_cubic" } },
        accessible_name = display_name(dev),
        on_click = function(_, button)
            if button == "right" then
                ui_state.push_drawer_page("details", { mac = dev.mac })
                return
            end
            if busy then
                return
            end
            if prefix == "nearby" and not dev.blocked then
                nearby_mac = dev.mac
            end
            activate(dev, entry.connected, entry.paired)
        end,
        children = {
            image {
                source = device_icon(dev),
                width = 20,
                height = 20,
                fit = "contain",
                align_v = "center",
            },
            text {
                content = display_name(dev),
                width = "fill",
                elide = "end",
                font = theme.font.body,
                font_size = theme.font.md,
                font_weight = 500,
                foreground = theme.color("text"),
                align_v = "center",
            },
            row {
                spacing = 6,
                align_v = "center",
                children = trailing,
            },
        },
    }
end

-- Page 1: Paired & connected devices (`bluetooth/Devices.qml`: 292px page, 8px list bottom padding).
local function build_devices_page()
    local paired_items = computed({ mantle.bluetooth, peripherals }, function(bt, powers)
        if not (bt and bt.enabled) then
            return {}
        end
        local out = {}
        for _, dev in ipairs(util.sorted_devices(bt.connected_devices)) do
            out[#out + 1] = {
                key = "c:" .. dev.mac,
                device = dev,
                connected = true,
                paired = true,
                battery = battery_of(dev, powers),
            }
        end
        for _, dev in ipairs(util.sorted_devices(bt.paired_devices)) do
            out[#out + 1] = { key = "p:" .. dev.mac, device = dev, connected = false, paired = true }
        end
        return out
    end, {})

    return drawer.device_list {
        id = "pond_bt_paired",
        viewport = 292,
        bottom = 8,
        header = {
            -- Title 4 px after the icon (`DeviceList.qml:29-33`).
            row {
                spacing = 4,
                align_v = "center",
                children = {
                    image { source = icons.asset.bt_logo, width = 20, height = 20, fit = "contain", align_v = "center" },
                    drawer.title("Bluetooth"),
                },
            },
            rect { width = "fill" },
            toggle {
                id = "bt_power",
                checked = mantle.bluetooth:map(function(bt) return bt.enabled == true end, false),
                disabled = mantle.bluetooth:map(function(bt) return not bt.available end, true),
                accessible_name = "Toggle Bluetooth",
                align_v = "center",
                on_toggle = function(enabled)
                    mantle.bluetooth:set_enabled(enabled)
                end,
            },
        },
        items = paired_items,
        message = bt_error,
        each = function(entry) return device_row(entry, "paired") end,
        footer = function()
            return drawer.footer_row("bt_search", icons.asset.bt_search, "Search nearby devices", function()
                local bt = mantle.bluetooth:get()
                if bt and bt.enabled then
                    ui_state.push_drawer_page("nearby", {})
                end
            end)
        end,
        empty_text = mantle.bluetooth:map(function(bt)
            if not bt.available then
                return "No Bluetooth adapter found."
            elseif not bt.enabled then
                return "Bluetooth is off."
            end
            return "No paired devices. Search nearby to pair a device."
        end, "No Bluetooth adapter found."),
    }
end

-- Page 2: Nearby discovery (`bluetooth/Nearby.qml`).
local function build_nearby_page()
    local nearby_items = mantle.bluetooth:map(function(bt)
        if not bt.enabled then
            return {}
        end
        local out = {}
        for _, dev in ipairs(util.sorted_devices(bt.discovered_devices)) do
            out[#out + 1] = { key = "d:" .. dev.mac, device = dev, connected = false, paired = false }
        end
        return out
    end, {})

    local discovering = mantle.bluetooth:map(function(bt)
        return bt.discovering == true
    end, false)

    local empty_text = mantle.bluetooth:map(function(bt)
        if not bt.enabled then
            return "Bluetooth is off."
        elseif bt.discovering then
            return "Searching for devices…\nMake sure your device is in pairing mode."
        end
        return "No nearby devices found."
    end, "No nearby devices found.")

    return column {
        width = theme.panel.width,
        children = {
            drawer.header({
                drawer.title("Nearby devices"),
                rect { width = "fill" },
                status_animation(icons.asset.bt_searching_1, icons.asset.bt_searching_2, 28, discovering),
            }, 48, 64),
            drawer.divider(),
            -- `Nearby.qml`: divider at 63.5, list from y 68.
            column {
                width = "fill",
                padding = { left = 8, right = 8, top = 3, bottom = 8 },
                children = {
                    list {
                        width = theme.panel.row_width,
                        max_height = 248,
                        scroll = scroll("pond_bt_nearby_scroll"),
                        items = nearby_items,
                        key = function(entry) return entry.key end,
                        each = function(entry) return device_row(entry, "nearby") end,
                    },
                    text {
                        content = empty_text,
                        visible = nearby_items:map(function(items) return #items == 0 end),
                        width = theme.panel.field_width,
                        margin = { left = 12, top = 16, bottom = 12 },
                        wrap = "word",
                        font = theme.font.body,
                        font_size = theme.font.md,
                        foreground = theme.color("text"),
                        opacity = 0.5,
                    },
                    text {
                        content = bt_error,
                        visible = bt_error:map(function(msg) return msg ~= "" end),
                        width = theme.panel.field_width,
                        margin = { left = 12, top = 6, bottom = 6 },
                        wrap = "word",
                        font = theme.font.body,
                        font_size = theme.font.sm,
                        foreground = theme.color("errorText"),
                    },
                },
            },
        },
    }
end

-- Page 3: Device details (`bluetooth/Details.qml` + `DeviceDetails.qml` + BlueZ codec switcher).
local function build_details_page()
    local detail_model = computed({ mantle.bluetooth, bt_cards, details_sel, peripherals },
        function(bt, cards, sel, powers)
            local mac = sel and sel.mac or ""
            local dev, connected, paired = nil, false, false
            if bt and mac ~= "" then
                dev = util.find(bt.connected_devices or {}, function(d) return d.mac == mac end)
                if dev then
                    connected, paired = true, true
                else
                    dev = util.find(bt.paired_devices or {}, function(d) return d.mac == mac end)
                    if dev then
                        paired = true
                    else
                        dev = util.find(bt.discovered_devices or {}, function(d) return d.mac == mac end)
                    end
                end
            end
            if not dev then
                return {
                    title = "Device unavailable",
                    icon = icons.asset.bt_logo,
                    rows = { { label = "Status", value = "This device is no longer available." } },
                    can_forget = false,
                    can_act = false,
                    act_label = "Connect",
                    card = nil,
                }
            end
            local rows = {
                { label = "Device type",       value = CATEGORY_LABELS[dev.category or "generic"] or "Bluetooth device" },
                { label = "Bluetooth address", value = dev.mac },
                { label = "Connection",        value = connected and "Connected" or "Disconnected" },
                { label = "Pairing",           value = paired and "Paired" or (dev.blocked and "Blocked" or "Not paired") },
            }
            local battery = battery_of(dev, powers)
            if connected and battery ~= nil then
                rows[#rows + 1] = { label = "Battery", value = string.format("%d%%", battery) }
            end
            local model = powers[dev.mac] and powers[dev.mac].model
            if model then
                rows[#rows + 1] = { label = "Model", value = model }
            end
            local card = connected and cards and cards[dev.mac] or nil
            if card and card.active_codec then
                rows[#rows + 1] = { label = "Audio codec", value = card.active_codec }
            end
            local busy = dev.busy ~= nil
            return {
                title = display_name(dev),
                mac = dev.mac,
                icon = device_icon(dev),
                rows = rows,
                connected = connected,
                paired = paired,
                can_forget = paired and not busy,
                can_act = (bt and bt.enabled == true) and not busy,
                device = dev,
                act_label = busy and "Working…" or (connected and "Disconnect" or (paired and "Connect" or "Pair")),
                card = card,
            }
        end, {
            title = "Device unavailable",
            icon = icons.asset.bt_logo,
            rows = {},
            can_forget = false,
            can_act = false,
            act_label = "Connect",
        })

    return column {
        width = theme.panel.width,
        children = {
            drawer.header({
                drawer.title(detail_model:map(function(m) return m.title end), "fill"),
                image {
                    source = detail_model:map(function(m) return m.icon end),
                    width = 20,
                    height = 20,
                    fit = "contain",
                    align_v = "center",
                },
            }),
            drawer.divider(),
            column {
                width = "fill",
                padding = { left = 20, right = 20, top = 16, bottom = 16 },
                spacing = 14,
                children = detail_model:map(function(m)
                    local out = {}
                    for _, entry in ipairs(m.rows or {}) do
                        out[#out + 1] = drawer.detail_line(entry.label, entry.value)
                    end
                    if m.card and #(m.card.options or {}) > 1 then
                        local chips = {}
                        for _, opt in ipairs(m.card.options) do
                            local is_active = opt.index == m.card.active
                            chips[#chips + 1] = rect {
                                height = 28,
                                padding = { left = 10, right = 10 },
                                radius = 8,
                                background = is_active and theme.color("accent") or theme.color("drawerFill"),
                                cursor = is_active and "default" or "pointer",
                                on_click = not is_active and function()
                                    mantle.audio:set_card_profile(m.card.device, opt.index)
                                end or nil,
                                children = {
                                    text {
                                        content = opt.codec,
                                        font = theme.font.body,
                                        font_size = theme.font.sm,
                                        font_weight = 500,
                                        foreground = is_active and theme.accent_text or theme.color("text"),
                                        align_v = "center",
                                    },
                                },
                            }
                        end
                        out[#out + 1] = row { spacing = 6, children = chips }
                    end
                    return out
                end),
            },
            rect {
                width = "fill",
                padding = { left = 20, right = 20, bottom = 8 },
                visible = bt_error:map(function(msg) return msg ~= "" end),
                children = {
                    drawer.paragraph(bt_error, { size = theme.font.sm, color = theme.color("errorText") }),
                },
            },
            row {
                width = "fill",
                padding = { left = 8, right = 8, bottom = 8 },
                spacing = 8,
                children = {
                    drawer.action_button("bt_forget", "Forget", detail_model:map(function(m) return m.can_forget end), function()
                        local m = detail_model:get()
                        if m.mac then
                            mantle.bluetooth:forget(m.mac)
                            ui_state.pop_drawer_page()
                        end
                    end),
                    drawer.action_button("bt_act", detail_model:map(function(m) return m.act_label end),
                        detail_model:map(function(m) return m.can_act end), function()
                            local m = detail_model:get()
                            if m.device then
                                activate(m.device, m.connected, m.paired)
                            end
                        end),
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
        drawer = build_devices_page,
        nearby = build_nearby_page,
        details = build_details_page,
    },
}
