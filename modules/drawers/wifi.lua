-- Pond stacked Wi-Fi drawer (`wifi/{Panel,Networks,NetworkRow,Join,Details,AddNetwork,Connection}.qml`)
-- backed by `mantle.network`, `mantle.network_profiles`, and `lib/network_join.lua`.
-- Wi-Fi 802.1X EAP is explicitly excluded per migration plan.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local ui_state = require("lib.ui_state")
local join = require("lib.network_join")
local drawer = require("components.drawer")
local toggle = require("components.toggle")
local field = require("components.field")

local KIND = "wifi"
local open = ui_state.drawer_showing(KIND)
local stack = ui_state.drawer_stack_for(KIND)
local join_sel = ui_state.drawer_selection(KIND, "join")
local details_sel = ui_state.drawer_selection(KIND, "details")

local top_page = stack:map(function(entries)
    local last = entries and entries[#entries]
    return last and last.page or "drawer"
end)

local function primary_device(network)
    return network and network.wifi_devices and network.wifi_devices[1] or nil
end

local function radio_on(network)
    return network ~= nil and network.networking_enabled and network.wifi_present and network.wifi_enabled
end

-- Pond's three bars at 60 / 35 % (`wifi/State.qml:42`), not `util.signal_tier`'s glyph tiers.
local function signal_icon_for(strength)
    local percent = strength or 0
    return icons.asset.wifi_signal[percent >= 60 and 3 or percent >= 35 and 2 or 1]
end

local hidden_network = state("pond_wifi_add_hidden", false)

local function open_add()
    join.clear_network_prompts()
    hidden_network:set(false)
    ui_state.push_drawer_page("add", {})
end

-- Live link details for the Details page, read like Pond (`wifi/State.qml:277-327`) while it shows.
local link = state("pond_wifi_link", {})
local addresses = state("pond_wifi_addresses", {})
---@type TimerHandle?
local link_timer = nil

-- `iw dev <id> link`: rx bitrate, frequency and width as Pond formats them.
local function parse_link(out)
    local freq = tonumber(out:match("freq:%s*([%d%.]+)")) or 0
    local rx = out:match("rx bitrate:%s*([^\n]*)") or ""
    local speed, width = rx:match("^([%d%.]+)%s+MBit/s"), rx:match("(%d+)MHz")
    local band = freq >= 5925 and "6 GHz" or freq >= 4900 and "5 GHz" or freq >= 2400 and "2.4 GHz" or "—"
    local channel = freq == 2484 and 14 or freq == 5935 and 2 or freq >= 5950 and (freq - 5950) / 5
        or freq >= 5000 and (freq - 5000) / 5 or freq >= 4910 and (freq - 4000) / 5
        or freq >= 2400 and (freq - 2407) / 5 or nil
    return {
        speed = speed and speed .. " Mbps" or "—",
        band = string.format("%s / %s / %s", band, channel and string.format("%d", math.floor(channel)) or "—",
            width and width .. " MHz" or "—"),
    }
end

local function refresh_link()
    local dev = primary_device(mantle.network:get())
    if not dev then
        return
    end
    process.capture("env", { "--", "LC_ALL=C", "iw", "dev", dev.id, "link" }, function(out)
        if out then
            link:set(parse_link(out))
        end
    end)
    process.capture("env", { "--", "LC_ALL=C", "nmcli", "--escape", "no", "-g", "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS",
        "device", "show", dev.id }, function(out)
        if out then
            local address, gateway, dns = out:match("^([^\n]*)\n?([^\n]*)\n?([^\n]*)")
            addresses:set({
                ipv4 = (address or ""):match("^([^/ |]+)"),
                gateway = gateway ~= "" and gateway or nil,
                dns = (dns or ""):match("^([^ |]+)"),
            })
        end
    end)
end

-- The status page's pending close or return to the password (`wifi/Panel.qml:59-71`).
---@type TimerHandle?
local status_timer = nil

local function cancel_status_timers()
    if status_timer then
        status_timer:cancel()
        status_timer = nil
    end
end

-- Periodic Wi-Fi scan while the drawer is open (scan immediately + every 10s).
---@type TimerHandle?
local rescan_timer = nil

local function trigger_scan()
    local net = mantle.network:get()
    if not open:get() then
        if rescan_timer then
            rescan_timer:cancel()
            rescan_timer = nil
        end
        return
    end
    if radio_on(net) then
        local dev = primary_device(net)
        if dev then
            mantle.network:scan_device(dev.id)
        else
            mantle.network:scan()
        end
    end
end

open:on_change(function(showing)
    if showing then
        if rescan_timer then
            rescan_timer:cancel()
        end
        rescan_timer = interval(10000, trigger_scan)
        trigger_scan()
    else
        cancel_status_timers()
        join.clear_network_prompts()
        if mantle.network:get() and mantle.network:get().vpn_secret ~= nil then
            mantle.network:cancel_vpn_secret()
        end
        if rescan_timer then
            rescan_timer:cancel()
            rescan_timer = nil
        end
    end
end)

-- Popping off join/add/vpn_secret drops parked prompts without aborting an in-flight join.
local function handle_pop()
    cancel_status_timers()
    local page = top_page:get()
    if page == "join" or page == "add" then
        join.clear_network_prompts()
    elseif page == "vpn_secret" then
        mantle.network:cancel_vpn_secret()
    end
    ui_state.pop_drawer_page()
end

-- Sync engine password / VPN secret prompts with the CardStack. A new VPN secret request (an
-- autoconnect) opens the drawer; others only follow it while it is open.
mantle.network:on_change(function(net, prev)
    if net == nil then
        return
    end
    if not open:get() then
        if net.vpn_secret ~= nil and (prev == nil or prev.vpn_secret == nil) then
            ui_state.open_drawer(KIND)
            ui_state.push_drawer_page("vpn_secret", { uuid = net.vpn_secret.uuid, vpn_id = net.vpn_secret.vpn_id })
        end
        return
    end
    local page = top_page:get()
    local entering = page == "join" or page == "add"
    -- A started join shows "Connecting to …" (`wifi/Panel.qml:33-38`).
    if net.connecting_ssid ~= nil and (prev == nil or prev.connecting_ssid == nil or prev.password_ssid ~= nil) then
        cancel_status_timers()
        if entering and net.password_ssid == nil then
            ui_state.push_drawer_page("status", { ssid = net.connecting_ssid })
            return
        end
    end
    -- A rejected key reads on the status page for a second, then back to the password
    -- (`wifi/Panel.qml:54-55,67-71`).
    if net.password_ssid ~= nil and page == "status" and net.connect_error ~= nil then
        if not status_timer then
            status_timer = timer(1000, function()
                status_timer = nil
                ui_state.pop_drawer_page()
                local now = mantle.network:get()
                if now and now.password_ssid ~= nil and top_page:get() ~= "join" then
                    ui_state.push_drawer_page("join", { ssid = now.password_ssid })
                end
            end)
        end
        return
    end
    if net.password_ssid ~= nil and page ~= "join" then
        ui_state.push_drawer_page("join", { ssid = net.password_ssid })
        return
    end
    if net.vpn_secret ~= nil and page ~= "vpn_secret" then
        ui_state.push_drawer_page("vpn_secret", { uuid = net.vpn_secret.uuid, vpn_id = net.vpn_secret.vpn_id })
        return
    end
    if net.vpn_secret == nil and page == "vpn_secret" then
        ui_state.pop_drawer_page()
        return
    end
    if prev and prev.connecting_ssid ~= nil and net.connecting_ssid == nil and net.connect_error == nil then
        local active_ap = util.active_access_point(net)
        -- "Connected to …" holds 1.5 s before the drawer closes (`wifi/Panel.qml:46-48`).
        if active_ap and active_ap.ssid == prev.connecting_ssid and (page == "status" or entering) then
            if entering then
                ui_state.push_drawer_page("status", { ssid = active_ap.ssid })
            end
            cancel_status_timers()
            status_timer = timer(1500, ui_state.close_drawer)
        end
    end
end)

local function primary_pill(id, label, visible_sig, opts)
    opts = opts or {}
    local pill_hover = hover("pond_wifi_pill_" .. id)
    return rect {
        width = theme.panel.field_width,
        height = 48,
        radius = 100,
        visible = visible_sig,
        hover = pill_hover,
        cursor = "pointer",
        submits_secure = opts.submits_secure,
        background = computed({ theme.current, pill_hover }, function(palette, hovered)
            return hovered and theme.accent_hover or palette.accent
        end),
        animate = {
            background = { duration = theme.panel.control_duration, easing = "out_cubic" },
            opacity = opts.fade and { duration = theme.panel.control_duration, from = 0 } or nil,
            exit = opts.fade and { duration = theme.panel.control_duration, opacity = 0 } or nil,
        },
        opacity = opts.fade and 1 or nil,
        accessible_name = label,
        on_click = opts.on_click,
        children = {
            text {
                content = label,
                font = theme.font.body,
                font_size = theme.font.label,
                font_weight = 500,
                foreground = theme.accent_text,
                align_h = "center",
                align_v = "center",
            },
        },
    }
end

-- Root Networks rows: one per activated wired connection, named after it (`wifi/State.qml:17-22`),
-- scanned Wi-Fi APs in the engine's order (associated, saved, strongest), saved VPNs.
local network_rows = computed({ mantle.network, mantle.network_profiles }, function(net, profiles)
    local out = {}
    if not net or not net.networking_enabled then
        return out
    end
    for _, profile in ipairs(profiles and profiles.profiles or {}) do
        if profile.kind == "ethernet" and profile.active then
            out[#out + 1] = { kind = "wired", key = "wired:" .. profile.uuid, name = profile.id }
        end
    end
    local dev = primary_device(net)
    if net.wifi_enabled and dev then
        for _, ap in ipairs(dev.available_networks or {}) do
            if ap.ssid ~= "" then
                out[#out + 1] = {
                    kind = "ap",
                    key = "ap:" .. ap.ssid,
                    ap = ap,
                    device_id = dev.id,
                    connecting = net.connecting_ssid == ap.ssid,
                }
            end
        end
    end
    local vpns = net.vpns or {}
    if #vpns > 0 then
        out[#out + 1] = { kind = "section", key = "sec:vpn", label = "VPN" }
        for _, vpn in ipairs(vpns) do
            out[#out + 1] = {
                kind = "vpn",
                key = "vpn:" .. vpn.uuid,
                vpn = vpn,
            }
        end
    end
    return out
end, {})

-- Pond's wired rows are not interactive (`wifi/Networks.qml`: `interactive: !modelData.wired`).
local function wired_row(item)
    return row {
        width = theme.panel.row_width,
        height = theme.panel.row_height,
        radius = theme.panel.row_radius,
        padding = { left = 12, right = 12 },
        spacing = 8,
        accessible_name = item.name,
        children = {
            image {
                source = icons.asset.wifi_ethernet,
                width = 20,
                height = 20,
                fit = "contain",
                align_v = "center",
            },
            text {
                content = item.name,
                width = "fill",
                elide = "end",
                font = theme.font.body,
                font_size = theme.font.md,
                font_weight = 500,
                foreground = theme.color("text"),
                align_v = "center",
            },
        },
    }
end

local function ap_row(item)
    local ap = item.ap
    local row_hover = hover("pond_wifi_ap_" .. ap.ssid)
    local disc_hover = hover("pond_wifi_disc_" .. ap.ssid)

    local trailing
    if ap.active then
        trailing = rect {
            width = 90,
            height = 40,
            radius = 10,
            align_v = "center",
            hover = disc_hover,
            background = computed({ theme.current, disc_hover }, function(palette, hovered)
                return hovered and palette.controlHover or theme.transparent
            end),
            animate = { background = { duration = theme.panel.control_duration, easing = "out_cubic" } },
            accessible_name = "Disconnect " .. ap.ssid,
            on_click = function()
                if item.device_id then
                    mantle.network:disconnect_wifi_device(item.device_id)
                else
                    mantle.network:disconnect_wifi()
                end
            end,
            children = {
                text {
                    content = "Disconnect",
                    font = theme.font.body,
                    font_size = theme.font.md,
                    font_weight = 500,
                    foreground = theme.color("text"),
                    opacity = disc_hover:map(function(hovered) return hovered and 1 or 0.8 end),
                    align_h = "center",
                    align_v = "center",
                },
            },
        }
    elseif item.connecting then
        trailing = text {
            content = "Connecting…",
            font = theme.font.body,
            font_size = theme.font.sm,
            font_weight = 500,
            foreground = theme.color("accent"),
            align_v = "center",
        }
    elseif ap.secure then
        trailing = image {
            source = icons.asset.wifi_lock,
            width = 16,
            height = 16,
            fit = "contain",
            align_v = "center",
        }
    end

    local children = {
        image {
            source = signal_icon_for(ap.strength),
            width = 20,
            height = 20,
            fit = "contain",
            align_v = "center",
        },
        text {
            content = ap.ssid,
            width = "fill",
            elide = "end",
            font = theme.font.body,
            font_size = theme.font.md,
            font_weight = 500,
            foreground = theme.color("text"),
            align_v = "center",
        },
    }
    if trailing then
        children[3] = trailing
    end

    return row {
        width = theme.panel.row_width,
        height = theme.panel.row_height,
        radius = theme.panel.row_radius,
        padding = { left = 12, right = ap.active and 2 or 12 },
        spacing = 8,
        hover = row_hover,
        background = computed({ theme.current, row_hover }, function(palette, hovered)
            return hovered and palette.drawerRowHover or theme.transparent
        end),
        animate = { background = { duration = theme.panel.control_duration, easing = "out_cubic" } },
        accessible_name = ap.ssid,
        on_click = function(_, button)
            if button == "right" then
                if ap.active or ap.saved then
                    ui_state.push_drawer_page("details", { ssid = ap.ssid, strength = ap.strength })
                end
                return
            end
            if ap.active then
                ui_state.push_drawer_page("details", { ssid = ap.ssid, strength = ap.strength })
            elseif ap.secure and not ap.saved then
                if item.device_id then
                    mantle.network:connect_device(ap.ssid, false, item.device_id)
                else
                    mantle.network:connect(ap.ssid, false)
                end
                ui_state.push_drawer_page("join", { ssid = ap.ssid, strength = ap.strength })
            else
                if item.device_id then
                    mantle.network:connect_device(ap.ssid, false, item.device_id)
                else
                    mantle.network:connect(ap.ssid, false)
                end
                ui_state.push_drawer_page("status", { ssid = ap.ssid })
            end
        end,
        children = children,
    }
end

local function vpn_row(item)
    local vpn = item.vpn
    local row_hover = hover("pond_wifi_vpn_" .. vpn.uuid)
    local status = vpn.activating and "Connecting…" or (vpn.active and "Connected" or "Off")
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
        accessible_name = vpn.id,
        on_click = function()
            if vpn.active or vpn.activating then
                mantle.network:disconnect_vpn(vpn.uuid)
            else
                mantle.network:connect_vpn(vpn.uuid)
            end
        end,
        children = {
            image {
                source = icons.asset.lock,
                width = 16,
                height = 16,
                fit = "contain",
                opacity = vpn.active and 1 or 0.6,
                align_v = "center",
            },
            text {
                content = vpn.id,
                width = "fill",
                elide = "end",
                font = theme.font.body,
                font_size = theme.font.md,
                font_weight = 500,
                foreground = theme.color("text"),
                align_v = "center",
            },
            text {
                content = status,
                font = theme.font.body,
                font_size = theme.font.sm,
                font_weight = 500,
                foreground = vpn.active and theme.enabled_mark or theme.color("text"),
                opacity = vpn.active and 1 or 0.55,
                align_v = "center",
            },
        },
    }
end

-- Page 1: Root Networks list (`wifi/Networks.qml`: 306px page) + VPN section + Add a network footer.
local function build_networks_page()
    return drawer.device_list {
        id = "pond_wifi_networks",
        viewport = 306,
        header = {
            drawer.title("Wifi", 190),
            rect { width = "fill" },
            toggle {
                id = "wifi_power",
                checked = mantle.network:map(function(net) return net.wifi_enabled == true end, false),
                disabled = mantle.network:map(function(net)
                    return not (net.networking_enabled and net.wifi_present)
                end, true),
                accessible_name = "Toggle Wi-Fi",
                align_v = "center",
                on_toggle = function(enabled)
                    mantle.network:set_wifi_enabled(enabled)
                end,
            },
        },
        items = network_rows,
        each = function(entry)
            if entry.kind == "wired" then
                return wired_row(entry)
            elseif entry.kind == "vpn" then
                return vpn_row(entry)
            elseif entry.kind == "section" then
                return rect {
                    width = theme.panel.row_width,
                    height = 28,
                    padding = { left = 12, top = 8 },
                    children = {
                        text {
                            content = entry.label,
                            font = theme.font.body,
                            font_size = theme.font.xs,
                            font_weight = 600,
                            foreground = theme.color("text"),
                            opacity = 0.5,
                        },
                    },
                }
            end
            return ap_row(entry)
        end,
        footer = function()
            return drawer.footer_row("wifi_add", icons.asset.wifi_add, "Add a network", open_add)
        end,
        empty_text = mantle.network:map(function(net)
            if not net.networking_enabled then
                return "Networking is turned off."
            elseif not net.wifi_present then
                return "No Wi-Fi adapter found."
            elseif not net.wifi_enabled then
                return "Wi-Fi is off."
            end
            local dev = primary_device(net)
            return (dev and dev.scanning) and "Searching for networks…" or "No networks found."
        end, "NetworkManager unavailable."),
        message = mantle.network:map(function(net)
            if net.vpn_error then
                return net.vpn_error.message or ""
            end
            if net.connect_error and not net.connecting_ssid then
                return (net.connect_error.ssid or "") .. ": " .. (net.connect_error.message or "")
            end
            return ""
        end, ""),
    }
end

-- Page 2: Join password page (`wifi/Join.qml`, 802.1X EAP excluded).
local function build_join_page()
    local target_ssid = computed({ mantle.network, join_sel }, function(net, sel)
        return (net and net.password_ssid) or (sel and sel.ssid) or "Wifi Network"
    end, "Wifi Network")

    local join_error = computed({ mantle.network, target_ssid }, function(net, ssid)
        if net and net.connect_error and net.connect_error.ssid == ssid then
            return net.connect_error.message or ""
        end
        return ""
    end, "")

    return column {
        width = theme.panel.width,
        children = {
            drawer.header({
                drawer.title(target_ssid:map(function(ssid)
                    return "Join “" .. ssid .. "”"
                end), 248),
            }, 48, 64),
            drawer.divider(),
            column {
                width = "fill",
                padding = { left = 20, right = 20, top = 15, bottom = 20 },
                spacing = 12,
                children = {
                    text {
                        content = "Password",
                        font = theme.font.body,
                        font_size = theme.font.label,
                        font_weight = 500,
                        foreground = theme.color("text"),
                    },
                    field {
                        id = "wifi_join_password",
                        password = true,
                        placeholder = "Enter password",
                        secure_submit = { capability = "network", action = "connect" },
                        autofocus = true,
                        error = join_error,
                        on_cancel = function(cleared)
                            if not cleared then
                                join.cancel_network_join()
                                ui_state.pop_drawer_page()
                            end
                        end,
                    },
                    -- ponytail: Pond fades this in once the password is non-empty (`wifi/Join.qml:14,96`), but a
                    -- `secure_submit` field never tells Lua it holds text. Upgrade once the engine exposes that bit.
                    primary_pill("join_connect", "Connect", true, { submits_secure = true }),
                },
            },
        },
    }
end

-- Page 3: Network details (`wifi/Details.qml` + `DeviceDetails.qml`).
local function build_details_page()
    local detail_model = computed({ mantle.network, mantle.network_profiles, details_sel, link, addresses },
        function(net, profiles_state, sel, live, ip)
            local dev = primary_device(net)
            local ssid = (sel and sel.ssid) or (dev and dev.ssid) or ""
            local ap = dev and util.find(dev.available_networks or {}, function(candidate)
                return candidate.ssid == ssid
            end) or nil
            local profile = profiles_state and util.find(profiles_state.profiles or {}, function(p)
                return p.kind == "wifi" and (p.ssid == ssid or p.id == ssid)
            end) or nil
            local connected = ap ~= nil and ap.active or (dev ~= nil and dev.ssid == ssid)
            local strength = (ap and ap.strength) or (sel and sel.strength) or (connected and dev and dev.strength) or 80
            -- ponytail: `WifiDeviceInfo` has no link rate, channel, width or runtime gateway/DNS, so
            -- `refresh_link` reads `iw` and `nmcli`; drop it when the engine reports them.
            local saved = (ap and ap.saved) or profile ~= nil
            local rows = {}
            if connected then
                rows = {
                    { label = "Link Speed", value = live.speed or "—" },
                    { label = "IPv4 Address", value = ip.ipv4 or (dev and dev.wifi_ip) or "—" },
                    { label = "Band / Channel / Width", value = live.band or "—" },
                    { label = "Default Gateway", value = ip.gateway or "—" },
                    { label = "DNS Server", value = ip.dns or "—" },
                    { label = "Network Interface", value = (dev and dev.id) or "—" },
                }
            else
                rows = {
                    { label = "Status",      value = saved and "Saved network" or "Not connected" },
                    { label = "Autoconnect", value = (profile and profile.autoconnect) and "Enabled" or "Disabled" },
                }
            end
            return {
                ssid = ssid,
                connected = connected,
                saved = saved,
                strength = strength,
                device_id = dev and dev.id or nil,
                rows = rows,
            }
        end, { ssid = "", connected = false, saved = false, strength = 80, rows = {} })

    return column {
        width = theme.panel.width,
        children = {
            drawer.header({
                drawer.title(detail_model:map(function(m) return m.ssid ~= "" and m.ssid or "Wi-Fi Network" end), "fill"),
                image {
                    source = detail_model:map(function(m) return signal_icon_for(m.strength) end),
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
                    for i, entry in ipairs(m.rows) do
                        out[i] = drawer.detail_line(entry.label, entry.value)
                    end
                    return out
                end),
            },
            row {
                width = "fill",
                padding = { left = 8, right = 8, bottom = 8 },
                spacing = 8,
                children = {
                    drawer.action_button("wifi_forget", "Forget", detail_model:map(function(m)
                        return m.saved and m.ssid ~= ""
                    end), function()
                        mantle.network:forget(detail_model:get().ssid)
                        ui_state.pop_drawer_page()
                    end),
                    drawer.action_button("wifi_toggle_conn", detail_model:map(function(m)
                        return m.connected and "Disconnect" or "Connect"
                    end), detail_model:map(function(m) return m.ssid ~= "" end), function()
                        local m = detail_model:get()
                        if m.connected then
                            if m.device_id then
                                mantle.network:disconnect_wifi_device(m.device_id)
                            else
                                mantle.network:disconnect_wifi()
                            end
                            ui_state.pop_drawer_page()
                        else
                            if m.device_id then
                                mantle.network:connect_device(m.ssid, false, m.device_id)
                            else
                                mantle.network:connect(m.ssid, false)
                            end
                            ui_state.push_drawer_page("status", { ssid = m.ssid })
                        end
                    end),
                },
            },
        },
    }
end

-- Page 4: Add hidden network (`wifi/AddNetwork.qml`, 802.1X EAP excluded).
local function build_add_page()
    local hidden_hover = hover("pond_wifi_add_hidden")
    local function submit_hidden()
        local name = util.trim(join.hidden_draft:get())
        if name == "" then
            return
        end
        mantle.network:connect(name, hidden_network:get())
        ui_state.push_drawer_page("status", { ssid = name })
    end

    local can_connect = join.hidden_draft:map(function(draft)
        return util.trim(draft) ~= ""
    end)

    local form = {
        text {
            content = "Network name (SSID)",
            font = theme.font.body,
            font_size = theme.font.md,
            font_weight = 500,
            foreground = theme.color("text"),
        },
        field {
            id = "wifi_add_ssid",
            placeholder = "Enter network name",
            autofocus = true,
            on_change = function(typed)
                join.hidden_draft:set(typed or "")
            end,
            on_submit = submit_hidden,
            on_cancel = function(cleared)
                if not cleared then
                    join.clear_network_prompts()
                    ui_state.pop_drawer_page()
                end
            end,
        },
        -- ponytail: `connect` takes no security mode, so a secured network asks for its key on the
        -- next page instead of Pond's Security menu and password field.
        text {
            content = "If it requires a password, the next step will ask for it.",
            width = "fill",
            wrap = "word",
            font = theme.font.body,
            font_size = theme.font.sm,
            foreground = theme.color("text"),
            opacity = 0.55,
        },
        -- `wifi/CheckBox.qml`.
        row {
            spacing = 8,
            cursor = "pointer",
            hover = hidden_hover,
            accessible_name = "Hidden network",
            on_click = function()
                hidden_network:set(not hidden_network:get())
            end,
            children = {
                rect {
                    width = 24,
                    height = 24,
                    radius = 6,
                    background = computed({ theme.current, hidden_hover }, function(palette, hovered)
                        return hovered and palette.checkHover or palette.checkFill
                    end),
                    children = {
                        path {
                            width = 20,
                            height = 20,
                            align_h = "center",
                            align_v = "center",
                            visible = hidden_network,
                            commands = {
                                { op = "M", points = { 4, 10 } },
                                { op = "L", points = { 8, 14 } },
                                { op = "L", points = { 16, 6 } },
                            },
                            stroke = theme.color("checkMark"),
                            stroke_width = 2,
                            stroke_cap = "round",
                            stroke_join = "round",
                        },
                    },
                },
                text {
                    content = "Hidden network",
                    font = theme.font.body,
                    font_size = theme.font.md,
                    font_weight = 500,
                    foreground = theme.color("text"),
                    align_v = "center",
                },
            },
        },
    }
    -- The pill fades in once a name is typed (`wifi/AddNetwork.qml:17-21,149-150`).
    local pill = primary_pill("add_connect", "Connect", true, { on_click = submit_hidden, fade = true })
    local with_pill = { table.unpack(form) }
    with_pill[#with_pill + 1] = pill

    return column {
        width = theme.panel.width,
        children = {
            drawer.header({ drawer.title("Add network", 248) }, 48, 64),
            drawer.divider(),
            column {
                width = "fill",
                padding = { left = 20, right = 20, top = 15, bottom = 20 },
                spacing = 12,
                children = can_connect:map(function(ok) return ok and with_pill or form end),
            },
        },
    }
end

-- Page 5: Connection status (`wifi/Connection.qml`).
local function build_status_page()
    local status_sel = ui_state.drawer_selection(KIND, "status")
    local status_text = computed({ mantle.network, status_sel }, function(net, sel)
        local target = (net and net.connecting_ssid) or (sel and sel.ssid) or ""
        if net and net.connect_error and (target == "" or net.connect_error.ssid == target) then
            return net.connect_error.message or "Connection failed"
        end
        local dev = primary_device(net)
        if not (net and net.connecting_ssid) and dev and dev.connected and dev.ssid == target then
            return "Connected to “" .. target .. "”"
        end
        return "Connecting to “" .. target .. "”…"
    end, "Connecting…")

    local is_error = computed({ mantle.network, status_sel }, function(net, sel)
        local target = (net and net.connecting_ssid) or (sel and sel.ssid) or ""
        return net ~= nil and net.connect_error ~= nil and (target == "" or net.connect_error.ssid == target)
    end, false)

    -- Centred text only; popping lets the join run on, as in Pond (`wifi/Connection.qml`, `Panel.qml`).
    return rect {
        width = theme.panel.width,
        height = 112,
        padding = { left = 20, right = 20 },
        children = {
            text {
                content = status_text,
                width = "fill",
                align_v = "center",
                text_align = "center",
                wrap = "word",
                font = theme.font.title,
                font_size = theme.font.heading,
                font_weight = 400,
                foreground = computed({ is_error, theme.current }, function(err, palette)
                    return err and palette.accent or palette.text
                end),
            },
        },
    }
end

-- Page 6: VPN secret prompt (NetworkManager agent request).
local function build_vpn_secret_page()
    local secret_req = mantle.network:map(function(net)
        return net.vpn_secret
    end)

    return column {
        width = theme.panel.width,
        children = {
            drawer.header({
                drawer.title(secret_req:map(function(req)
                    return req and ("VPN: " .. req.vpn_id) or "VPN authentication"
                end), 248),
            }, 48),
            drawer.divider(),
            column {
                width = "fill",
                padding = { left = 20, right = 20, top = 16, bottom = 20 },
                spacing = 12,
                children = secret_req:map(function(req)
                    if not req then
                        return {}
                    end
                    local out = {}
                    for i, key_name in ipairs(req.fields or {}) do
                        out[#out + 1] = field {
                            id = "wifi_vpn_secret_" .. tostring(i),
                            password = true,
                            placeholder = key_name,
                            autofocus = i == 1,
                            secure_submit = {
                                capability = "network",
                                action = "vpn_secret",
                                name = req.id .. "/" .. key_name,
                            },
                            on_cancel = function(cleared)
                                if not cleared then
                                    mantle.network:cancel_vpn_secret()
                                end
                            end,
                        }
                    end
                    if req.retry then
                        out[#out + 1] = text {
                            content = "Authentication rejected. Try again.",
                            font = theme.font.body,
                            font_size = theme.font.sm,
                            foreground = theme.color("errorText"),
                        }
                    end
                    out[#out + 1] = primary_pill("vpn_connect", "Connect", true, { submits_secure = true })
                    return out
                end),
            },
        },
    }
end

-- Raise keyboard interactivity to `"exclusive"` on pages with text/secure inputs so typing works
-- immediately without an extra click on both Hyprland and Niri; keep `"on_demand"` elsewhere so
-- Escape works while sidebar clicks still land directly.
local keyboard_mode = computed({ open, top_page }, function(is_open, page)
    if not is_open then
        return "on_demand"
    end
    if page == "join" or page == "add" or page == "vpn_secret" then
        return "exclusive"
    end
    return "on_demand"
end, "on_demand")

action("wifi.add", function()
    ui_state.open_drawer(KIND)
    open_add()
end)

local details_showing = computed({ open, top_page }, function(is_open, page)
    return is_open and page == "details"
end, false)
details_showing:on_change(function(showing)
    if link_timer then
        link_timer:cancel()
        link_timer = nil
    end
    if showing then
        link:set({})
        addresses:set({})
        refresh_link()
        link_timer = interval(5000, refresh_link)
    end
end)

return drawer.surface {
    kind = KIND,
    open = open,
    stack = stack,
    on_pop = handle_pop,
    keyboard = keyboard_mode,
    pages = {
        drawer = build_networks_page,
        join = build_join_page,
        details = build_details_page,
        add = build_add_page,
        status = build_status_page,
        vpn_secret = build_vpn_secret_page,
    },
}
