-- Pond's numbered spec table (`settings/information/Panel.qml`). `mantle.sysinfo` reports load,
-- not identity, so OS, host, board, CPU, GPU and RAM size come from one script on first show;
-- memory and disk use come from `mantle.sysinfo`, polled only while this page shows.
--
-- ponytail: static specs shell out once per session. Upgrade: static fields on `mantle.sysinfo`.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local ui_state = require("lib.ui_state")

local S = theme.settings

local SCRIPT = [[
. /etc/os-release 2>/dev/null
printf 'os=%s\n' "${PRETTY_NAME:-$NAME}"
printf 'host=%s\n' "$(cat /proc/sys/kernel/hostname)"
printf 'board=%s\n' "$(cat /sys/class/dmi/id/board_name 2>/dev/null)"
printf 'cpu=%s (%s Threads)\n' "$(sed -n 's/^model name[^:]*: //p' /proc/cpuinfo | head -n1)" "$(nproc)"
printf 'gpu=%s\n' "$(lspci -mm 2>/dev/null | awk -F'"' '$2 ~ /VGA|3D|Display/ { print $6 }' | paste -sd '|')"
printf 'mem=%s\n' "$(awk '/^MemTotal/ { print $2 * 1024 }' /proc/meminfo)"
]]

local specs = state("pond_info_specs", {})

local function read_specs()
    process.capture("sh", { "-c", SCRIPT }, function(out, code)
        if code ~= 0 or not out then
            return
        end
        local found = {}
        for key, value in out:gmatch("(%w+)=([^\n]*)") do
            found[key] = util.trim(value)
        end
        -- `lspci` names read `AD107M [GeForce RTX 4060 Max-Q]`; the bracket is the marketing name.
        local gpus = {}
        for name in (found.gpu or ""):gmatch("[^|]+") do
            gpus[#gpus + 1] = name:match("%[(.-)%]") or name
        end
        found.gpu = table.concat(gpus, ", ")
        found.cpu = (found.cpu or ""):gsub(" %d+%-Core Processor", "")
        specs:set(found)
    end)
end

local shown = computed({ ui_state.settings_showing, ui_state.settings_pages }, function(on, pages)
    return on and pages[#pages] == "information"
end, false)

-- `configure` touches only the keys it names; `bottom_controls` owns `net_interval`.
shown:on_change(function(on)
    -- `information/State.qml` refreshes usage every 3 s.
    mantle.sysinfo:configure({ ram_interval = on and 3 or 0, disk_interval = on and 3 or 0 })
    if on and next(specs:get()) == nil then
        read_specs()
    end
end)

local function gib(bytes)
    return string.format("%.1f GiB", bytes / 1024 ^ 3)
end

-- `State.qml` `value`: "…" until read, then "Unavailable" for what is missing.
-- ponytail: used memory from `ram_percent`, so it moves in 1% steps; Pond reads bytes.
local values = computed({ specs, mantle.sysinfo }, function(found, sysinfo)
    local out = {}
    for key, value in pairs(found) do
        out[key] = value ~= "" and value or "Unavailable"
    end
    local mem = tonumber(found.mem)
    out.memory = sysinfo and next(found) and
        (mem and gib(mem * sysinfo.ram_percent / 100) .. " / " .. gib(mem) or "Unavailable")
    out.disk = sysinfo and #sysinfo.disks > 0 and "Unavailable" or nil
    for _, device in ipairs(sysinfo and sysinfo.disks or {}) do
        for _, part in ipairs(device.partitions) do
            if part.mount_point == "/" then
                out.disk = gib(part.used_bytes) .. " / " .. gib(part.total_bytes)
            end
        end
    end
    return out
end, {})

local ROWS = {
    { key = "os",     label = "OS" },
    { key = "host",   label = "Host" },
    { key = "board",  label = "Board" },
    { key = "cpu",    label = "CPU" },
    { key = "gpu",    label = "GPU" },
    { key = "memory", label = "Memory" },
    { key = "disk",   label = "Disk" },
}

local rows = {}
for index, spec in ipairs(ROWS) do
    rows[#rows + 1] = row {
        width = "fill",
        height = S.info_row,
        children = {
            rect {
                width = S.info_index,
                height = S.info_index,
                radius = S.info_index / 2,
                align_v = "center",
                border_width = 1,
                border_color = theme.info_index_border,
                children = {
                    text {
                        content = tostring(index),
                        align_h = "center",
                        align_v = "center",
                        font = theme.font.mono,
                        font_size = theme.font.xs,
                        font_weight = 600,
                        foreground = theme.color("text"),
                        opacity = 0.5,
                    },
                },
            },
            text {
                content = spec.label,
                width = S.info_value_x - S.info_index,
                align_v = "center",
                padding = { left = S.info_label_x - S.info_index },
                font_size = theme.font.label,
                font_weight = 500,
                foreground = theme.color("text"),
                opacity = 0.6,
            },
            text {
                content = values:map(function(found) return found[spec.key] or "…" end),
                width = "fill",
                align_v = "center",
                elide = "end",
                font = theme.font.title,
                font_size = theme.font.label + 2,
                foreground = theme.color("text"),
            },
        },
    }
    if index < #ROWS then
        rows[#rows + 1] = rect { width = "fill", height = 1, background = theme.color("outline") }
    end
end

-- Spacing from `Panel.qml`: the row at 458, the logo at 551.
local manual_hover = hover("pond_info_manual")
local manual = rect {
    width = "fill",
    height = 64,
    margin = { top = 17 },
    radius = theme.panel.row_radius,
    background = computed({ manual_hover, theme.color("rowHover") }, function(on, colour)
        return on and colour or theme.with_opacity(colour, 0)
    end),
    animate = { background = { duration = theme.modal.hover_duration, easing = "out_cubic" } },
    border_width = 1,
    border_color = theme.color("outline"),
    hover = manual_hover,
    cursor = "pointer",
    accessible_name = "Manual",
    on_click = function() ui_state.push_settings_page("manual") end,
    children = {
        image { source = icons.asset.info_book, width = 24, height = 24, margin = { left = 20 }, align_v = "center" },
        text {
            content = "Manual",
            margin = { left = S.info_label_x },
            align_v = "center",
            font = theme.font.title,
            font_size = theme.font.label + 2,
            foreground = theme.color("text"),
        },
    },
}

-- `Footer.qml`'s contact dots over the icon cluster, at its offsets: a click closes Settings and opens the link.
-- ponytail: the hover only fills the dot; Pond's plus grid that spells the handle is not ported.
local CONTACTS = {
    { label = "X / Twitter", x = 3.8, y = 4,  size = 25, url = "https://x.com/bflycomputer" },
    { label = "Instagram",   x = 30,  y = 15, size = 17, url = "https://www.instagram.com/bflycomputer/" },
    { label = "Website",     x = 49,  y = 5,  size = 28, url = "https://butterfly.so" },
    { label = "Email",       x = 38,  y = 34, size = 24, url = "mailto:hello@butterfly.so" },
}
local contacts = {}
for index, contact in ipairs(CONTACTS) do
    local over = hover("pond_info_contact_" .. index)
    contacts[index] = rect {
        width = contact.size,
        height = contact.size,
        margin = { left = contact.x, top = contact.y },
        radius = contact.size / 2,
        background = theme.info_contact,
        opacity = util.choose(over, 1, 0),
        animate = { opacity = { duration = 130, easing = "out_cubic" } },
        hover = over,
        cursor = "pointer",
        accessible_name = contact.label,
        on_click = function(_, button)
            if button ~= "left" then
                return
            end
            ui_state.active_modal:set("")
            process.detach("xdg-open", { contact.url })
        end,
    }
end

local footer = row {
    width = "fill",
    margin = { top = 29 },
    children = {
        image { source = icons.asset.info_pond, width = S.info_logo, height = S.info_logo, fit = "contain" },
        rect {
            -- `Footer.qml`: the icons start at x 155; the Arch logo ends at the right inset.
            margin = { left = 155 - S.inset - S.info_logo },
            width = S.info_icons_width,
            height = S.info_logo,
            children = util.concat({
                image { source = icons.asset.info_icons, width = "fill", height = "fill", fit = "contain" },
            }, contacts),
        },
        rect { width = "fill" },
        image {
            source = icons.asset.info_arch,
            width = S.info_arch_width,
            height = S.info_arch_height,
            fit = "contain",
            align_v = "center",
        },
    },
}

return {
    title = "Information",
    -- `Panel.qml` centres rows at 104 in the card, then about 52 apart: 51 px rows and 1 px rules from 78.
    body_top = 78,
    body = column {
        width = "fill",
        padding = { left = S.inset, right = S.inset, bottom = 27 },
        children = util.concat(rows, { manual, footer }),
    },
}
