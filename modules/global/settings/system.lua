-- System (`settings/system/Panel.qml`): idle actions for the live power profile, the clock format,
-- updates, and a keybind cheat sheet page. `lib/idle.lua` holds the settings; `modules/global/idle.lua`
-- acts on them.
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

local S = theme.settings

-- One switcher per stage: Off, then the stage's own timeouts, for whichever profile is live.
local function stage_row(stage)
    local on_key, sec_key = stage.key .. "_on", stage.key .. "_sec"
    local options = { { key = "0", label = "Off" } }
    for _, sec in ipairs(stage.options) do
        options[#options + 1] = { key = tostring(sec), label = idle.format(sec) }
    end
    return setting_row {
        id = "idle_" .. stage.key,
        title = stage.title,
        trailing = switcher {
            id = "idle_" .. stage.key,
            framed = false,
            align_v = "center",
            options = options,
            value = computed({ idle.settings, idle.active_profile }, function(resolved, profile)
                local held = resolved[profile]
                return tostring(held[on_key] and held[sec_key] or 0)
            end),
            -- Off keeps the stored seconds.
            on_select = function(key)
                local sec = tonumber(key) or 0
                local profile = idle.active_profile:get()
                local held = idle.read(store.idle:get())[profile]
                held[on_key] = sec > 0
                if sec > 0 then
                    held[sec_key] = sec
                end
                idle.write({ [profile] = held })
            end,
        },
    }
end

local stage_rows = {}
for _, key in ipairs({ "dpms", "lock", "suspend" }) do
    stage_rows[#stage_rows + 1] = stage_row(assert(idle.stage(key)))
end

local look = updates.look
local update_label = computed({ updates.phase, updates.busy }, function(phase, busy)
    return busy and "" or phase == "pending" and "Install" or "Check"
end, "")

local rows = util.concat({
    setting_row {
        id = "idle_enabled",
        title = "Automatic idle actions",
        value = idle.active_profile:map(function(profile)
            return profile == "battery" and "On battery" or "On AC power"
        end),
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
}, stage_rows)

rows = util.concat(rows, {
    setting_row {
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
})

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
ui_state.settings_pages:on_change(function() query:set("") end)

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

-- `Search.qml`: Escape clears the query first, then steps back like the X.
local search_focus = focus_target("pond_keybinds_search")
local search_focused = focused("pond_keybinds_search_focus")
local clear_hover = hover("pond_keybinds_clear")
local searching = query:map(function(q) return q ~= "" end)
local keybind_search = rect {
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
            placeholder = "Search keybinds",
            placeholder_color = theme.current:map(function(palette) return theme.with_opacity(palette.text, 0.2) end),
            caret = { color = theme.color("accent"), width = 1 },
            selection = { background = theme.accent_text, foreground = theme.color("text") },
            on_change = function(text) query:set(util.trim(text):lower()) end,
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
