-- System (`settings/system/Panel.qml`): idle actions for the live power profile, the clock format,
-- updates, and a keybind cheat sheet page. `lib/idle.lua` holds the settings; `modules/global/idle.lua`
-- acts on them.
local theme = require("config.theme")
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

-- ponytail: a static sheet of this repo's main binds (Hyprland and niri share them). Upgrade:
-- read `hyprctl binds -j` / niri's config.
local KEYBINDS = {
    { "Super + Space",       "Launcher" },
    { "Super + Shift + W",   "Wallpaper (Appearance)" },
    { "Super + Ctrl + P",    "Idle settings (System)" },
    { "Super + Return",      "Terminal" },
    { "Super + E",           "Files" },
    { "Super + B",           "Browser" },
    { "Super + Q",           "Close window" },
    { "Super + F",           "Fullscreen" },
    { "Super + V",           "Float window" },
    { "Super + 1-0",         "Go to workspace" },
    { "Super + Shift + 1-0", "Move window to workspace" },
    { "Super + Arrows",      "Move focus" },
    { "Super + L",           "Lock screen" },
    { "Super + M",           "Mute microphone" },
    { "Print",               "Screenshot region" },
    { "Shift + Print",       "Record screen" },
}

local keybind_rows = {}
for index, bind in ipairs(KEYBINDS) do
    keybind_rows[index] = row {
        width = "fill",
        height = S.keybind_row,
        children = {
            text {
                content = bind[2],
                width = "fill",
                align_v = "center",
                font_size = theme.font.label,
                foreground = theme.color("text"),
                opacity = 0.7,
            },
            rect {
                height = S.key_height,
                align_v = "center",
                radius = S.key_radius,
                padding = { left = S.key_padding, right = S.key_padding },
                border_width = 1,
                border_color = theme.color("outline"),
                background = theme.color("controlFill"),
                children = {
                    text {
                        content = bind[1],
                        align_v = "center",
                        font = theme.font.mono,
                        font_size = theme.font.sm,
                        foreground = theme.color("text"),
                    },
                },
            },
        },
    }
end

local keybind_scroll = scroll("pond_settings_keybinds")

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
            max_height = S.page_max - theme.modal.body_top,
            scroll = keybind_scroll,
            padding = { left = S.inset, right = S.inset, bottom = S.inset },
            children = keybind_rows,
        },
    },
}
