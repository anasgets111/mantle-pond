-- Pond's feedback cards (BrightnessFeedback.qml, KeyboardFeedback.qml, BottomControls' collapsed volume,
-- battery/Notification.qml). An expanded sidebar shows brightness and layout inline (`brightness_inline`,
-- `keyboard_inline`; volume is `bottom_controls`' own slider); collapsed or fullscreen, they float on
-- `surface`, which also carries the charger card. Pulses and their sources are `lib/osd_state.lua`.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local ui_state = require("lib.ui_state")
local osd_state = require("lib.osd_state")
local audio_lib = require("lib.audio")
local card = require("components.card")
local slider = require("components.slider")

local FB = theme.feedback
local SIDEBAR = theme.sidebar
local FADE = theme.panel.control_duration
-- XKB caps a keymap at four layout groups.
local MAX_LAYOUTS = 4

local expanded = ui_state.sidebar_expanded
-- ponytail: niri reports no fullscreen (`active_client.fullscreen` is nil), so there cards float only
-- while collapsed. Upgrade: read the flag once the engine reports it on niri.
local fullscreen = mantle.workspaces:map(function(workspaces)
    return workspaces.active_client ~= nil and workspaces.active_client.fullscreen == true
end, false)
local floating = computed({ expanded, fullscreen }, function(is_expanded, is_fullscreen)
    return not is_expanded or is_fullscreen
end)
-- Pond shows inline feedback on the focused output's sidebar only.
local focused_output = mantle.workspaces:map(function(workspaces)
    local focused = util.find(workspaces.outputs or {}, function(entry)
        return entry.focused_workspace ~= nil
    end)
    return focused and focused.name or ""
end, "")

local function both(a, b)
    return computed({ a, b }, function(x, y)
        return x and y
    end)
end

-- The sidebar's `child(output)` re-runs on root changes, so inline signals are built once per output.
local inline_cache = {}
local function inline_when(active, output)
    local key = tostring(active) .. output
    inline_cache[key] = inline_cache[key] or
        computed({ active, expanded, focused_output }, function(on, is_expanded, focused)
            return on and is_expanded and (focused == "" or focused == output)
        end)
    return inline_cache[key]
end

-- Fades a card in and out; `visible` lingers through the fade.
local fade_cache = {}
local function fading(shown)
    local key = tostring(shown)
    fade_cache[key] = fade_cache[key] or {
        visible = util.linger(shown, FADE),
        opacity = util.choose(shown, 1, 0),
        animate = { opacity = { duration = FADE, easing = "out_cubic" } },
    }
    return fade_cache[key]
end

---@param opts { shown: Signal<boolean>, float: boolean, radius?: number, height?: number, align_h?: Align, children: Node[] }
local function feedback_card(opts)
    local fade = fading(opts.shown)
    return card {
        width = SIDEBAR.expanded_width,
        height = opts.height,
        radius = opts.radius or theme.panel.radius,
        align_h = opts.align_h,
        classic_color = theme.color("surface"),
        hoverable = false,
        shadows = opts.float and theme.control_shadows or nil,
        visible = fade.visible,
        opacity = fade.opacity,
        animate = fade.animate,
        children = opts.children,
    }
end

local brightness = mantle.brightness:map(function(state)
    return state and state.percent or 0
end, 0)
local dot_colors = {}
for index = 1, FB.dots do
    dot_colors[index] = computed({ theme.current, brightness }, function(palette, percent)
        return index <= math.floor(percent / 100 * FB.dots + 0.5) and palette.text or palette.feedbackDotOff
    end)
end

local function brightness_card(shown, float)
    local dots = {}
    for index = 1, FB.dots do
        dots[index] = rect {
            width = FB.dot_size,
            height = FB.dot_size,
            radius = FB.dot_size / 2,
            background = dot_colors[index],
        }
    end
    return feedback_card {
        shown = shown,
        float = float,
        height = FB.height,
        children = {
            row {
                align_h = "center",
                align_v = "center",
                spacing = FB.icon_gap,
                accessible_name = brightness:map(function(percent)
                    return string.format("Brightness %d%%", percent)
                end),
                children = {
                    image {
                        source = icons.asset.brightness,
                        width = FB.icon_size,
                        height = FB.icon_size,
                        fit = "contain",
                        align_v = "center",
                    },
                    row { align_v = "center", spacing = FB.dot_gap, children = dots },
                },
            },
        },
    }
end

local sink_muted = mantle.audio:map(function(audio)
    local sink = audio_lib.default_sink(audio)
    return sink ~= nil and sink.muted == true
end, false)

-- Display only: the floating surface claims no input, as Pond's `mask: Region {}`.
local function volume_card(name, shown)
    return feedback_card {
        shown = shown,
        float = true,
        height = FB.height,
        children = {
            slider {
                name = name,
                signal = mantle.audio,
                read = function(audio)
                    local sink = audio_lib.default_sink(audio)
                    return sink and sink.volume and math.min(100, sink.volume) or nil
                end,
                on_commit = function() end,
                max = 100,
                muted = sink_muted,
                variant = "sidebar",
                width = FB.slider_width,
                align_h = "center",
                align_v = "center",
                accessible_name = "Output volume",
            },
        },
    }
end

local keyboard = mantle.keyboard:map(function(state)
    return { count = state and state.layout_count or 0, index = state and state.active_layout_index or 0 }
end, { count = 0, index = 0 })

local layout_rows = {}
for index = 0, MAX_LAYOUTS - 1 do
    layout_rows[index] = {
        shown = keyboard:map(function(kb)
            return index < kb.count
        end),
        name = osd_state.layout_names:map(function(names)
            return names[tostring(index)] or string.format("Layout %d", index + 1)
        end),
        active = keyboard:map(function(kb)
            return kb.index == index
        end),
    }
end

local function keyboard_card(shown, float)
    local rows = {}
    for index = 0, MAX_LAYOUTS - 1 do
        local layout = layout_rows[index]
        rows[#rows + 1] = row {
            width = "fill",
            height = FB.layout_row,
            visible = layout.shown,
            children = {
                text {
                    width = "fill",
                    content = layout.name,
                    elide = "end",
                    font = theme.font.body,
                    font_size = theme.font.md,
                    font_weight = 500,
                    foreground = theme.color("text"),
                    opacity = 0.6,
                    align_v = "center",
                },
                rect {
                    width = FB.radio,
                    height = FB.radio,
                    radius = FB.radio / 2,
                    align_v = "center",
                    background = theme.color("sidebarInnerOutline"),
                    children = {
                        rect {
                            width = FB.radio_dot,
                            height = FB.radio_dot,
                            radius = FB.radio_dot / 2,
                            align_h = "center",
                            align_v = "center",
                            background = theme.color("text"),
                            visible = layout.active,
                        },
                    },
                },
            },
        }
    end
    return feedback_card {
        shown = shown,
        float = float,
        radius = theme.panel.row_radius,
        children = {
            column {
                width = "fill",
                padding = FB.layout_padding,
                spacing = FB.layout_gap,
                children = rows,
            },
        },
    }
end

local charger = osd_state.charger
local charger_fade = fading(osd_state.charger_active)
local charger_card = rect {
    visible = charger_fade.visible,
    opacity = charger_fade.opacity,
    animate = {
        opacity = charger_fade.animate.opacity,
        margin = { duration = SIDEBAR.workspace_switch_duration, easing = "out_cubic" },
    },
    height = FB.charger_height,
    radius = FB.charger_radius,
    padding = { left = FB.charger_padding, right = FB.charger_padding },
    shadows = theme.control_shadows,
    background = charger:map(function(entry)
        return entry.charging and FB.charging_surface or FB.unplugged_surface
    end),
    -- Beside the clock card; centred at the bottom over a fullscreen window.
    align_h = util.choose(fullscreen, "center", "start"),
    align_v = util.choose(fullscreen, "end", "start"),
    margin = computed({ fullscreen, expanded }, function(is_fullscreen, is_expanded)
        if is_fullscreen then
            return { bottom = FB.float_bottom }
        end
        local width = is_expanded and SIDEBAR.expanded_width or SIDEBAR.collapsed_width
        return { left = SIDEBAR.outer_margin + width + FB.charger_offset, top = FB.charger_offset }
    end),
    children = {
        text {
            content = charger:map(function(entry)
                return entry.text
            end),
            font = theme.font.body,
            font_size = theme.font.md,
            font_weight = 500,
            foreground = charger:map(function(entry)
                return entry.charging and FB.charging_text or FB.unplugged_text
            end),
            align_v = "center",
        },
    },
}

local brightness_float = both(osd_state.brightness_active, floating)
local layout_float = both(osd_state.layout_active, floating)
local volume_float = computed({ osd_state.volume_active, floating, ui_state.drawer_showing("audio") },
    function(active, is_floating, drawer_open)
        return active and is_floating and not drawer_open
    end)
-- Collapsed beside the sidebar's sound control; over a fullscreen window, centred like the rest.
local beside = computed({ expanded, fullscreen }, function(is_expanded, is_fullscreen)
    return not is_expanded and not is_fullscreen
end)

local any = computed({ brightness_float, layout_float, volume_float, osd_state.charger_active }, function(...)
    for index = 1, select("#", ...) do
        if select(index, ...) then
            return true
        end
    end
    return false
end)

local M = {}

---@param output string
function M.brightness_inline(output)
    return brightness_card(inline_when(osd_state.brightness_active, output), false)
end

---@param output string
function M.keyboard_inline(output)
    return keyboard_card(inline_when(osd_state.layout_active, output), false)
end

M.surface = panel {
    id = "pond_feedback",
    namespace = "mantle-pond-feedback",
    -- One instance, on the output the compositor picks at each show.
    output = "active",
    layer = "overlay",
    anchor = { top = true, bottom = true, left = true, right = true },
    -- Positions count from the screen's left edge, under the sidebar's reservation.
    exclusive_zone = "ignore",
    width = "fill",
    height = "fill",
    keyboard_interactivity = "none",
    visible = util.linger(any, FADE),
    child = rect {
        width = "fill",
        height = "fill",
        hittable = false,
        children = {
            -- Centred in the screen right of the collapsed sidebar.
            rect {
                width = "fill",
                height = "fill",
                padding = { left = SIDEBAR.outer_margin + SIDEBAR.collapsed_width, bottom = FB.float_bottom },
                children = {
                    column {
                        align_h = "center",
                        align_v = "end",
                        spacing = SIDEBAR.card_gap,
                        children = {
                            keyboard_card(layout_float, true),
                            brightness_card(brightness_float, true),
                            volume_card("pond_osd_volume_centre", both(volume_float, util.choose(beside, false, true))),
                        },
                    },
                },
            },
            rect {
                width = "fill",
                height = "fill",
                padding = {
                    left = SIDEBAR.outer_margin + SIDEBAR.collapsed_width + FB.beside_gap,
                    bottom = FB.beside_bottom,
                },
                children = {
                    rect {
                        align_v = "end",
                        children = { volume_card("pond_osd_volume_beside", both(volume_float, beside)) },
                    },
                },
            },
            charger_card,
        },
    },
}

return M
