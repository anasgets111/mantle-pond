-- System (`settings/system/Panel.qml`): Lock & sleep, Time, updates and Keybinds rows, each row's
-- page below. `lib/idle.lua` holds the idle settings; `modules/global/idle.lua` acts on them.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local store = require("lib.store")
local idle = require("lib.idle")
local updates = require("lib.updates")
local ui_state = require("lib.ui_state")
local switcher = require("components.switcher")
local setting_row = require("components.setting_row")
local toggle = require("components.toggle")
local text_button = require("components.text_button")
local dropdown = require("components.dropdown")

local S = theme.settings

local function reset_on_page(signal, seed)
    ui_state.settings_pages:on_change(function() signal:set(seed) end)
end

-- Lock & sleep (`system/Lock.qml`): one row per stage opening Pond's 16-step menu beside it. With a
-- battery, a switcher picks which profile the rows edit; it starts on the live one.
local LOCK_MENU = { width = 181, height = 256 }
local has_battery = mantle.battery:map(function(battery) return battery ~= nil and battery.present end, false)
local picked_profile = state("pond_lock_profile", "")
local open_stage = state("pond_lock_open", "")
reset_on_page(picked_profile, "")
reset_on_page(open_stage, "")
local profile = computed({ picked_profile, idle.active_profile }, function(picked, live)
    return picked ~= "" and picked or live
end, "ac")

local function seconds(resolved, name, key)
    local held = resolved[name]
    return held[key .. "_on"] and held[key .. "_sec"] or 0
end

local timeout_options = {}
for index, sec in ipairs(idle.CHOICES) do
    timeout_options[index] = { value = tostring(sec), label = idle.format(sec) }
end

local lock_menu_focus = focus_target("pond_lock_menu")
local stage_rows = {}
local stage_index = {}
for index, key in ipairs({ "dpms", "lock", "suspend" }) do
    stage_index[key] = index
    local stage = assert(idle.stage(key))
    stage_rows[#stage_rows + 1] = setting_row {
        id = "idle_" .. key,
        title = stage.title,
        value = computed({ idle.settings, profile }, function(resolved, name)
            return idle.format(seconds(resolved, name, key))
        end),
        menu = true,
        on_click = function()
            open_stage:set(key)
            lock_menu_focus:request()
        end,
    }
end

-- Never keeps the stored seconds.
local function set_timeout(option)
    local key, sec = open_stage:get(), tonumber(option.value) or 0
    open_stage:set("")
    local name = profile:get()
    local held = idle.read(store.idle:get())[name]
    held[key .. "_on"] = sec > 0
    if sec > 0 then
        held[key .. "_sec"] = sec
    end
    idle.write({ [name] = held })
end

-- Centred on its row, 38 px in from the card's right edge.
local function row_centre(index)
    return 92 + (index - 1) * (S.row_height + S.row_gap) + S.row_height / 2
end
local lock_menu = dropdown.overlay {
    id = "pond_lock_menu",
    options = timeout_options,
    current_value = computed({ idle.settings, profile, open_stage }, function(resolved, name, key)
        return key ~= "" and tostring(seconds(resolved, name, key)) or ""
    end, ""),
    open = open_stage:map(function(key) return key ~= "" end),
    width = LOCK_MENU.width,
    max_height = LOCK_MENU.height,
    margin = open_stage:map(function(key)
        return {
            left = theme.modal.width - LOCK_MENU.width - 38,
            top = row_centre(stage_index[key] or 1) -
                LOCK_MENU.height / 2
        }
    end),
    focus_target = lock_menu_focus,
    accessible_name = "Timeout",
    on_select = set_timeout,
    on_dismiss = function() open_stage:set("") end,
}

local lock_rows = util.concat(stage_rows, {
    setting_row {
        id = "idle_enabled",
        title = "Automatic idle actions",
        -- `Field.qml`'s toggle: 20 px in, on the default 0.06 track.
        trailing_inset = theme.dialog.inset,
        trailing = toggle {
            id = "pond_idle_enabled",
            checked = idle.enabled,
            track_alpha = 0.06,
            align_v = "center",
            accessible_name = "Automatic idle actions",
            on_toggle = function(on)
                idle.write({ enabled = on })
            end,
        },
    },
})

local lock_power = rect {
    align_h = "end",
    margin = { top = 20, right = S.inset },
    visible = has_battery,
    children = {
        switcher {
            id = "lock_power",
            options = { { key = "ac", label = "Plugged in" }, { key = "battery", label = "On Battery" } },
            value = profile,
            on_select = function(key) picked_profile:set(key) end,
        },
    },
}

-- `system/Search.qml`: a 51 px field over a page's list. Escape clears the query first, then steps
-- back like the X; Enter runs `on_submit`.
local function search_bar(name, placeholder, query, on_submit)
    local search_focus = focus_target("pond_" .. name .. "_search")
    local search_focused = focused("pond_" .. name .. "_search_focus")
    local clear_hover = hover("pond_" .. name .. "_clear")
    local searching = query:map(function(q) return q ~= "" end)
    return rect {
        width = "fill",
        height = S.search_height,
        margin = { left = S.inset, right = S.inset },
        radius = theme.panel.row_radius,
        focused = search_focused,
        background = computed({ theme.current, search_focused, clear_hover }, function(palette, on, over)
            return on and not over and palette.controlHover or palette.controlFill
        end),
        children = {
            textfield {
                width = "fill",
                height = "fill",
                padding = { left = theme.dialog.inset, right = 56 },
                focus_target = search_focus,
                font_size = theme.font.label,
                foreground = theme.color("text"),
                placeholder = placeholder,
                placeholder_color = theme.current:map(function(palette) return theme.with_opacity(palette.text, 0.2) end),
                caret = { color = theme.color("accent"), width = 1 },
                selection = { background = theme.accent_text, foreground = theme.color("text") },
                on_change = function(text) query:set(util.trim(text):lower()) end,
                on_submit = on_submit and function()
                    on_submit()
                    search_focus:set_text("")
                    query:set("")
                end,
                on_cancel = function(cleared)
                    if not cleared then
                        ui_state.pop_settings_page()
                    end
                end,
            },
            image {
                source = icons.asset.search,
                width = 20,
                height = 20,
                align_h = "end",
                align_v = "center",
                margin = { right = 16 },
                visible = util.choose(searching, false, true),
                hittable = false,
            },
            rect {
                width = 40,
                height = 40,
                radius = 4,
                align_h = "end",
                align_v = "center",
                margin = { right = 6 },
                visible = searching,
                hover = clear_hover,
                background = computed({ theme.current, clear_hover }, function(palette, over)
                    return over and palette.rowHover or theme.transparent
                end),
                accessible_name = "Clear search",
                on_click = function()
                    search_focus:set_text("")
                    query:set("")
                    search_focus:request()
                end,
                children = {
                    image { source = icons.asset.wifi_close, width = 20, height = 20, align_h = "center", align_v = "center" },
                },
            },
        },
    }
end

-- Time (`system/Time.qml`) and its timezone picker (`Picker.qml`). `timedatectl` reads and sets the
-- zone; setting it goes through polkit. Offsets are read once per session.
local timezone = state("pond_timezone", "")
local timezones = state("pond_timezones", {})
local tz_query = state("pond_timezone_query", "")
reset_on_page(tz_query, "")

local function city(id)
    return (id:match("[^/]+$") or id):gsub("_", " ")
end

local function read_timezone()
    process.capture("timedatectl", { "show", "-p", "Timezone", "--value" }, function(out, code)
        if code == 0 and out then
            timezone:set(util.trim(out))
        end
    end)
end

local ZONES = [[timedatectl list-timezones | while read -r z; do printf '%s %s\n' "$(TZ=$z date +%:z)" "$z"; done]]
local function read_timezones()
    process.capture("sh", { "-c", ZONES }, function(out, code)
        if code ~= 0 or not out then
            return
        end
        local found = {}
        for sign, hours, minutes, id in out:gmatch("([+-])(%d%d):(%d%d) (%S+)") do
            local offset = "GMT" .. sign .. hours .. ":" .. minutes
            found[#found + 1] = {
                id = id,
                offset = offset,
                label = city(id),
                minutes = (sign == "-" and -1 or 1) * (tonumber(hours) * 60 + tonumber(minutes)),
                search = (id .. " " .. offset):lower(),
            }
        end
        table.sort(found, function(x, y)
            if x.minutes ~= y.minutes then
                return x.minutes < y.minutes
            end
            return x.id < y.id
        end)
        timezones:set(found)
    end)
end

ui_state.settings_pages:on_change(function(pages)
    local page = pages[#pages]
    if page == "system" or page == "time" or page == "timezone" then
        read_timezone()
    end
    if page == "timezone" and #timezones:get() == 0 then
        read_timezones()
    end
end)

local zone_offset = computed({ timezones, timezone }, function(all, id)
    local zone = util.find(all, function(entry) return entry.id == id end)
    return zone and zone.offset or ""
end, "")

-- The current zone pinned first, then the query's matches.
local tz_rows = computed({ timezones, timezone, tz_query }, function(all, current, q)
    local pinned = util.find(all, function(entry) return entry.id == current end)
    local out = { pinned }
    for _, entry in ipairs(all) do
        if entry ~= pinned and (q == "" or entry.search:find(q, 1, true)) then
            out[#out + 1] = entry
        end
    end
    if pinned and q ~= "" and not pinned.search:find(q, 1, true) then
        table.remove(out, 1)
    end
    return out
end, {})

local function set_timezone(id)
    if id == timezone:get() then
        return
    end
    process.capture("timedatectl", { "set-timezone", id }, function() read_timezone() end)
end

local PICKER_HEIGHT = 460
local PICKER_TOP = 143
local tz_scroll = scroll("pond_settings_timezone")

local function zone_row(entry)
    local row_hover = hover("pond_timezone_" .. entry.id)
    local first = computed({ tz_rows, tz_query }, function(shown, q) return q ~= "" and shown[1] == entry end, false)
    return row {
        width = "fill",
        height = 50,
        radius = theme.panel.row_radius,
        padding = { left = theme.dialog.inset, right = 20 },
        spacing = 12,
        hover = row_hover,
        background = computed({ theme.current, row_hover, first }, function(palette, over, on)
            return (over or on) and palette.rowHover or theme.transparent
        end),
        cursor = "pointer",
        accessible_name = entry.label .. ", " .. entry.offset,
        on_click = function() set_timezone(entry.id) end,
        children = {
            text {
                content = entry.offset,
                align_v = "center",
                font = theme.font.mono,
                font_size = 14,
                foreground = theme.color("text"),
                opacity = 0.4,
            },
            text {
                content = entry.label,
                width = "fill",
                align_v = "center",
                elide = "end",
                font_size = theme.font.label,
                foreground = theme.color("text"),
                opacity = 0.7,
            },
            image {
                source = icons.asset.install_check,
                width = 20,
                height = 20,
                align_v = "center",
                visible = timezone:map(function(id) return id == entry.id end),
            },
        },
    }
end

local timezone_page = {
    title = "Timezone",
    close_label = "Back to Time",
    max_height = PICKER_HEIGHT,
    scroll = tz_scroll,
    body = column {
        width = "fill",
        height = PICKER_HEIGHT - theme.modal.body_top,
        children = {
            search_bar("timezone", "Search timezone", tz_query, function()
                local top = tz_rows:get()[1]
                if top and tz_query:get() ~= "" then
                    set_timezone(top.id)
                end
            end),
            list {
                width = "fill",
                height = PICKER_HEIGHT - PICKER_TOP,
                margin = { top = PICKER_TOP - theme.modal.body_top - S.search_height },
                padding = { left = 16, right = 16, bottom = 16 },
                scroll = tz_scroll,
                items = tz_rows,
                key = function(entry) return entry.id end,
                each = zone_row,
            },
        },
    },
}

local time_format = setting_row {
    id = "time_format",
    title = "Time format",
    trailing = switcher {
        id = "time_format",
        framed = false,
        align_v = "center",
        options = { { key = "12", label = "12 Hour" }, { key = "24", label = "24 Hour" } },
        value = store.clock_24h:map(function(on) return on and "24" or "12" end),
        on_select = function(key)
            store:set("clock_24h", key == "24")
        end,
    },
}

local look = updates.look
local update_label = computed({ updates.phase, updates.busy }, function(phase, busy)
    return busy and "" or phase == "pending" and "Install" or "Check"
end, "")

local rows = {
    setting_row {
        id = "lock",
        title = "Lock & sleep",
        value = computed({ idle.settings, idle.active_profile }, function(resolved, name)
            return resolved.enabled and idle.format(seconds(resolved, name, "lock")) or "Off"
        end),
        on_click = function() ui_state.push_settings_page("lock") end,
    },
    setting_row {
        id = "time",
        title = "Time",
        value = computed({ timezone, store.clock_24h }, function(id, on)
            local zone = id ~= "" and city(id) .. ", " or ""
            return zone .. (on and "24" or "12") .. "-hour"
        end),
        on_click = function() ui_state.push_settings_page("time") end,
    },
    setting_row {
        id = "updates",
        title = look:map(function(current) return current.title end),
        value = look:map(function(current) return current.detail end),
        trailing = text_button {
            id = "system_updates",
            label = update_label,
            on_click = function()
                if update_label:get() == "Install" then
                    updates.install()
                elseif update_label:get() == "Check" then
                    mantle.updates:check()
                end
            end,
        },
    },
    setting_row {
        id = "keybinds",
        title = "Keybinds",
        on_click = function()
            ui_state.push_settings_page("keybinds")
        end,
    },
}

-- Keybinds (`system/Keybinds.qml`): a search field over serif section headers and 56 px rows, each
-- key a 40 px cap (`Key.qml`).
-- ponytail: a static sheet of the binds Hyprland and niri share, as `keybinds.lua` and `config.kdl`
-- spell them; `hyprctl binds -j` carries no labels. No recorder, conflict or Reset cards: Pond
-- rewrites niri's file, and this repo's compositor configs are hand-written. Upgrade: parse both.
local KEYBINDS = {
    { "Shell", {
        { "Launcher",      { "Mod", "Space" } },
        { "Wallpaper",     { "Mod", "Shift", "W" } },
        { "Idle settings", { "Mod", "Ctrl", "P" } },
        { "Lock screen",   { "Mod", "L" } },
    } },
    { "Apps", {
        { "Terminal",       { "Mod", "Return" } },
        { "Files",          { "Mod", "E" } },
        { "Browser",        { "Mod", "B" } },
        { "Zed",            { "Mod", "Z" } },
        { "T3 Code",        { "Mod", "C" } },
        { "Heroic",         { "Mod", "H" } },
        { "Telegram",       { "Mod", "T" } },
        { "Vesktop",        { "Mod", "D" } },
        { "Mission Center", { "Ctrl", "Alt", "Delete" } },
    } },
    { "Windows", {
        { "Close window",    { "Mod", "Q" } },
        { "Toggle floating", { "Mod", "V" } },
    } },
    { "Voice", {
        { "Toggle dictation",         { "Mod", "Ctrl", "S" } },
        { "Read the clipboard aloud", { "Mod", "N" } },
        { "Mute microphone",          { "Mod", "M" } },
    } },
    { "Screenshots", {
        { "Screenshot a region",   { "Print" } },
        { "Screenshot the screen", { "Ctrl", "Print" } },
        { "Record the screen",     { "Shift", "Print" } },
    } },
}

-- `Key.qml`: an icon for a few keys, else the lowercased name.
local KEY_ICONS = {
    plus = icons.asset.key_plus,
    equal = icons.asset.key_plus,
    minus = icons.asset.key_minus,
    ["return"] = icons.asset.key_enter,
    space = icons.asset.key_space
}
local KEY_NAMES = { mod = "spr", escape = "esc", delete = "del" }

local function key_cap(name)
    local key = name:lower()
    local glyph = KEY_ICONS[key]
    return rect {
        width = S.key,
        height = S.key,
        radius = S.key_radius,
        border_width = 1,
        border_color = theme.subtle_border,
        children = {
            rect {
                width = S.key_ring,
                height = S.key_ring,
                radius = S.key_ring / 2,
                align_h = "center",
                align_v = "center",
                border_width = 1,
                border_color = theme.subtle_border,
            },
            glyph and image { source = glyph, width = 16, height = 16, fit = "contain", align_h = "center", align_v = "center" }
            or text {
                content = KEY_NAMES[key] or key,
                align_h = "center",
                align_v = "center",
                font_size = 10,
                font_weight = 600,
                letter_spacing = 0.1,
                foreground = theme.color("text"),
            },
        },
    }
end

local function keybind_row(bind)
    local row_hover = hover("pond_keybind_" .. bind[1])
    local caps = {}
    for index, name in ipairs(bind[2]) do
        caps[index] = key_cap(name)
    end
    return row {
        width = "fill",
        height = S.keybind_row,
        radius = theme.panel.row_radius,
        padding = { left = theme.dialog.inset, right = 8 },
        hover = row_hover,
        background = computed({ theme.current, row_hover }, function(palette, hovered)
            return hovered and palette.rowHover or theme.transparent
        end),
        accessible_name = bind[1] .. ", " .. table.concat(bind[2], "+"),
        children = {
            text {
                content = bind[1],
                width = "fill",
                align_v = "center",
                elide = "end",
                font_size = theme.font.label,
                foreground = theme.color("text"),
                opacity = 0.7,
            },
            row { spacing = S.key_gap, align_v = "center", children = caps },
        },
    }
end

local query = state("pond_keybinds_query", "")
reset_on_page(query, "")

-- Headers and rows built once; the query picks among them. The first header sits 10 px higher.
local sections = {}
for index, section in ipairs(KEYBINDS) do
    local rows_of = {}
    for at, bind in ipairs(section[2]) do
        rows_of[at] = { label = bind[1]:lower(), node = keybind_row(bind) }
    end
    local first = query:map(function(q)
        for _, other in ipairs(KEYBINDS) do
            for _, bind in ipairs(other[2]) do
                if bind[1]:lower():find(q, 1, true) then
                    return other == section
                end
            end
        end
        return false
    end)
    sections[index] = {
        rows = rows_of,
        header = rect {
            width = "fill",
            height = util.choose(first, S.keybind_header - 10, S.keybind_header),
            children = {
                text {
                    content = section[1],
                    align_v = "end",
                    margin = { left = theme.dialog.inset, bottom = 13 },
                    font = theme.font.title,
                    font_size = theme.font.heading,
                    foreground = theme.color("text"),
                },
            },
        },
    }
end

local shown_rows = query:map(function(q)
    local out, height = {}, 0
    for _, section in ipairs(sections) do
        local header = false
        for _, entry in ipairs(section.rows) do
            if entry.label:find(q, 1, true) then
                if not header then
                    header = true
                    out[#out + 1] = section.header
                    height = height + (#out == 1 and S.keybind_header - 10 or S.keybind_header)
                end
                out[#out + 1] = entry.node
                height = height + S.keybind_row
            end
        end
    end
    return { nodes = out, height = height }
end)

local keybind_scroll = scroll("pond_settings_keybinds")
local keybind_list_height = S.keybinds_height - S.keybinds_top - 4

local keybind_search = search_bar("keybinds", "Search keybinds", query)

-- `ModalScrollBar.qml`: a 4 px thumb on a track 30 px in from the card's ends; display only.
local track = S.keybinds_height - 60
local content_height = shown_rows:map(function(shown) return shown.height + 12 end)
local keybind_scrollbar = rect {
    width = 4,
    height = content_height:map(function(content) return track * math.min(1, keybind_list_height / content) end),
    radius = 2,
    align_h = "end",
    margin = { top = 30, right = 2 },
    translate = computed({ keybind_scroll, content_height }, function(offset, content)
        return { y = track * (offset or 0) / content }
    end),
    opacity = content_height:map(function(content) return content > keybind_list_height and 1 or 0 end),
    background = theme.surface_track,
    hittable = false,
}

return {
    title = "System",
    body_top = 92,
    body = column {
        width = "fill",
        padding = { left = S.inset, right = S.inset, bottom = S.inset },
        spacing = S.row_gap,
        children = rows,
    },
    lock = {
        title = "Lock & sleep",
        close_label = "Back to System",
        body_top = 92,
        body = column {
            width = "fill",
            padding = { left = S.inset, right = S.inset, bottom = S.inset },
            spacing = S.row_gap,
            children = lock_rows,
        },
        overlay = rect { width = "fill", height = "fill", children = { lock_power, lock_menu } },
    },
    time = {
        title = "Time",
        close_label = "Back to System",
        body_top = 92,
        body = column {
            width = "fill",
            padding = { left = S.inset, right = S.inset, bottom = S.inset },
            spacing = S.row_gap,
            children = {
                setting_row {
                    id = "timezone",
                    title = "Timezone",
                    value = computed({ zone_offset, timezone }, function(offset, id)
                        return id == "" and "" or offset ~= "" and offset .. " – " .. city(id) or city(id)
                    end),
                    on_click = function() ui_state.push_settings_page("timezone") end,
                },
                time_format,
            },
        },
    },
    timezone = timezone_page,
    keybinds = {
        title = "Keybinds",
        scroll = keybind_scroll,
        body = column {
            width = "fill",
            height = S.keybinds_height - theme.modal.body_top,
            children = {
                keybind_search,
                column {
                    width = "fill",
                    height = keybind_list_height,
                    margin = { top = S.keybinds_top - theme.modal.body_top - S.search_height },
                    padding = { left = S.keybind_list_x, right = S.keybind_list_x, bottom = 12 },
                    scroll = keybind_scroll,
                    clip = "box",
                    children = shown_rows:map(function(shown) return shown.nodes end),
                },
            },
        },
        overlay = keybind_scrollbar,
    },
}
