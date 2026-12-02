-- Active Pond theme signal, PanelStyle geometry/shadow tokens, and colour/motion helpers.
local store = require("lib.store")
local themes = require("config.themes")

local theme = {}

theme.themes = themes

local function resolve_name(id)
    return themes.by_id[id] and id or themes.default
end

theme.name = store.theme:map(resolve_name)

theme.current = theme.name:map(function(id)
    return themes.by_id[id]
end)

theme.translucent = theme.current:map(function(palette)
    return palette.translucent
end)

---@param id string
function theme.set(id)
    if themes.by_id[id] then
        store:set("theme", id)
    end
end

-- Colour helpers speaking Mantle's `#RRGGBB`/`#RRGGBBAA` strings.
theme.clamp01 = themes.clamp01
theme.with_opacity = themes.alpha
theme.scale_alpha = themes.scale_alpha
theme.rgba_hex = themes.rgba
theme.tint = themes.tint

function theme.lerp(from, to, progress)
    return from + (to - from) * theme.clamp01(progress)
end

function theme.ramp(progress, start, finish)
    return theme.clamp01((progress - start) / (finish - start))
end

-- Cached reactive colour lookup for any key on the active Pond palette.
local color_cache = {}
---@param key string
---@return Signal<Color>
function theme.color(key)
    local sig = color_cache[key]
    if not sig then
        sig = theme.current:map(function(palette)
            return palette[key]
        end)
        color_cache[key] = sig
    end
    return sig
end

-- Reactive surface fill: uses `gradient_key` when the active theme defines one, else `fallback_key`.
local fill_cache = {}
---@param gradient_key string
---@param fallback_key string
---@return Signal<Color|Gradient>
function theme.fill(gradient_key, fallback_key)
    local cache_key = gradient_key .. "|" .. fallback_key
    local sig = fill_cache[cache_key]
    if not sig then
        sig = theme.current:map(function(palette)
            return palette[gradient_key] or palette[fallback_key]
        end)
        fill_cache[cache_key] = sig
    end
    return sig
end

-- Pond's `PanelBorder.qml`: translucent themes fade the 1px border from 0.4 at the top to 0 at
-- the bottom; `unthemed` keeps a solid 1px border.
local border_cache = {}
---@param color_key string
---@return Signal<Color|Gradient>
function theme.panel_border(color_key)
    local sig = border_cache[color_key]
    if not sig then
        sig = theme.current:map(function(palette)
            local color = palette[color_key]
            if not palette.translucent then
                return color
            end
            return {
                gradient = "linear",
                angle = 180,
                stops = {
                    { 0, theme.scale_alpha(color, 0.4) },
                    { 1, theme.with_opacity(color, 0) },
                },
            }
        end)
        border_cache[color_key] = sig
    end
    return sig
end

-- Anti-banding dither effect (`shaders/dither.frag`) active only when a gradient fill is used.
theme.dither_shader = mantle.config_dir .. "/shaders/dither.frag"
local dither_cache = {}
---@param gradient_key string
---@return Signal<Effect>
function theme.dither_for(gradient_key)
    local sig = dither_cache[gradient_key]
    if not sig then
        sig = theme.current:map(function(palette)
            if palette[gradient_key] then
                return { shader = { source = theme.dither_shader, input = "content" } }
            end
            return {}
        end)
        dither_cache[gradient_key] = sig
    end
    return sig
end

-- Fixed semantic colours shared across all 5 themes (PanelStyle.qml / Toggle.qml / Slider.qml).
theme.transparent = "#00000000"
theme.mask_solid = "#FFFFFFFF"
theme.accent_text = "#4F3D64"
theme.accent_hover = "#D8B8FA"
theme.enabled_surface = "#0C3723"
theme.enabled_mark = "#B0FF4F"
theme.disabled_surface = "#613129"
theme.disabled_mark = "#FB9B89"
theme.toggle_outline = "#E7E7E74D"
theme.slider_muted_track = theme.rgba_hex(1, 1, 1, 0.2)
theme.slider_muted_handle = theme.rgba_hex(1, 1, 1, 0.1)
theme.slider_muted_border = theme.rgba_hex(1, 1, 1, 0.5)
theme.slider_bubble_text = "#000000FF"
theme.overlay = "#101010"
theme.media_hover_bg = "#262626"

-- Semantic status, battery, updates, calendar, mixer, and screenshot tokens (Pond QML specs).
theme.battery_charging = "#CBE25B"
theme.battery_low_yellow = "#FFDC67"
theme.battery_low_orange = "#FF9F67"
theme.battery_low_red = "#FD6164"
theme.battery_badge_fg = "#1D1D1D"
theme.battery_charge_gradient = {
    gradient = "linear",
    angle = 90,
    stops = {
        { 0,       theme.rgba_hex(111 / 255, 124 / 255, 50 / 255, 0) },
        { 0.48134, "#CBE25B" },
    },
}
theme.profile_eco = "#CBE25B"
theme.profile_balanced = "#E99FFF"
theme.profile_performance = "#FFE51D"
theme.calendar_today_fg = "#643957"
theme.calendar_day_hover = theme.rgba_hex(1, 1, 1, 0.15)
theme.mixer_live = "#CBE25B"
theme.surface_track = theme.rgba_hex(1, 1, 1, 0.10)
theme.subtle_border = theme.rgba_hex(1, 1, 1, 0.20)
theme.radio_border = theme.rgba_hex(1, 1, 1, 0.30)
-- `ScrollShade.qml`: shown under a list's top edge once it scrolls.
theme.scroll_shade = {
    gradient = "linear",
    stops = { { 0, theme.rgba_hex(0, 0, 0, 0.20) }, { 1, theme.transparent } },
}
theme.update_complete = "#CEF058"
theme.update_accent = "#CBA6F7"
theme.update_restart_fg = "#3F1D68"
theme.update_dots = { "#CBA6F7", "#FF9F67", "#94E2D5", "#FFDC67", "#B0FF4F" }
theme.update_dot_dim = "#FFFFFF33"
theme.status_red = "#FD6164"
theme.status_peach = "#FF9F67"
theme.status_green = "#B0FF4F"
theme.status_dim = "#FFFFFF80"
theme.notification_count = "#B7B7B7"
theme.notification_divider = theme.rgba_hex(1, 1, 1, 0.10)
theme.screenshot_bg = "#707070"
theme.screenshot_border = "#FFFFFF24"
theme.screenshot_scrim_rest = "#0000001A"
theme.screenshot_scrim_hover = "#00000080"
theme.screenshot_action_bg = "#FFFFFFFF"
theme.screenshot_pill_fg = "#3D2C52"
theme.white = "#FFFFFFFF"
theme.black = "#000000FF"
theme.subtle_hover = theme.rgba_hex(1, 1, 1, 0.08)

-- Screenshot card drop shadows (screenshot/Preview.qml).
theme.screenshot_shadows = {
    { color = theme.with_opacity("#000000", 0.10), blur = 40, offset = { x = 0, y = 4 }, spread = 0 },
    { color = theme.with_opacity("#000000", 0.12), blur = 20, offset = { x = 0, y = 3 }, spread = 0 },
    { color = theme.with_opacity("#000000", 0.15), blur = 12, offset = { x = 0, y = 3 }, spread = 0 },
    { color = theme.with_opacity("#000000", 0.20), blur = 8,  offset = { x = 0, y = 2 }, spread = 0 },
    { color = theme.with_opacity("#000000", 0.25), blur = 1,  offset = { x = 0, y = 1 }, spread = 0 },
}

-- Notifications geometry (notifications/Style.qml).
theme.notifications = {
    summary_icon_size = 14,
    secondary_icon_opacity = 0.4,
    inline_padding = 12,
    inline_line_height = 19,
    close_size = 24,
    close_icon_size = 16,
    close_radius = 4,
    compact_close_size = 16,
    compact_close_icon_size = 12,
    compact_close_fill = "#555555",
    panel_duration = 180,
}

-- Typography (Locked Decisions).
theme.font = {
    body = "Inter",
    title = "Newsreader", -- Open serif fallback in place of proprietary Pond Gramercy.
    clock = "Advent Pro",
    clock_variations = { wdth = 100 },
    mono = "IBM Plex Mono",
    xs = 11,
    sm = 12,
    md = 13,
    label = 15,
    lg = 16,
    heading = 20,
    xl = 32,
}

-- Sidebar geometry and motion (Theme.qml).
theme.sidebar = {
    outer_margin = 10,
    expanded_width = 156,
    collapsed_width = 48,
    card_radius = 16,
    card_gap = 6,
    fade_width = 12,
    row_h_padding = 16,
    simple_row_height = 48,
    time_expanded_height = 58,
    stroke_width = 1,
    hover_duration = 120,
    workspace_switch_duration = 180,
    media_control_size = 20,
    media_reveal_duration = 180,
}

-- Minimap / workspace grid geometry (Theme.qml).
theme.workspace = {
    control_size = 40,
    collapsed_control_size = 32,
    control_gap = 8,
    control_pitch = 48,
    row_gap = 10,
    row_pitch = 50,
    collapsed_control_gap = 8,
    collapsed_control_pitch = 40,
    content_padding = 10,
    active_indicator_inset = 5,
    icon_size = 16,
    grid_columns = 3,
    grid_min_rows = 3,
    grid_min_height = 160,
    placeholder_dot_size = 4,
    collapsed_header_height = 37,
    drag_snap_duration = 110,
}

-- Panel & drawer geometry and motion (PanelStyle.qml).
theme.panel = {
    width = 316,
    stack_width = 336,
    back_width = 284,
    field_width = 276,
    field_height = 44,
    row_width = 300,
    row_height = 44,
    audio_row_height = 40,
    radius = 16,
    back_radius = 14.38,
    row_radius = 12,
    close_size = 40,
    close_radius = 12,
    page_duration = 350,
    open_duration = 220,
    collapse_all_duration = 200,
    control_duration = 120,
    hover_exit_duration = 60,
    hover_collapse_delay = 76,
    blur_reveal_opacity = 0.25,
    ease_out_expo = { 0.19, 1, 0.22, 1 },
    ease_toggle = { 0.77, 0, 0.175, 1 },
}

-- Centered modal geometry and motion (settings/Modal.qml, settings/Style.qml).
theme.modal = {
    width = 580,
    radius = 32,
    body_top = 82,
    title_x = 30,
    title_y = 20,
    title_size = 32,
    title_letter_spacing = -0.64,
    close_y = -13,
    close_duration = 180,
    hover_duration = 100,
    category_hover_duration = 250,
    category_radius = 16,
    session_size = 127,
}

-- Multi-layer drop shadows converted verbatim from PanelStyle.qml.
local function shadow_layers(specs)
    local out = {}
    for i, spec in ipairs(specs) do
        out[i] = {
            color = theme.with_opacity("#000000", spec.alpha),
            blur = spec.blur,
            offset = { x = spec.x, y = spec.y },
            spread = 0,
        }
    end
    return out
end

theme.front_shadows = shadow_layers {
    { x = 0, y = -21, blur = 33.5, alpha = 0.06 },
    { x = 0, y = 23,  blur = 27.5, alpha = 0.08 },
    { x = 0, y = -6,  blur = 24.5, alpha = 0.12 },
    { x = 0, y = -2,  blur = 23,   alpha = 0.16 },
    { x = 0, y = 6,   blur = 10,   alpha = 0.19 },
}

theme.back_shadows = shadow_layers {
    { x = 0, y = -21, blur = 67, alpha = 0.06 },
    { x = 0, y = 23,  blur = 55, alpha = 0.08 },
    { x = 0, y = -6,  blur = 49, alpha = 0.12 },
    { x = 0, y = -2,  blur = 46, alpha = 0.16 },
    { x = 0, y = 6,   blur = 20, alpha = 0.19 },
}

theme.control_shadows = shadow_layers {
    { x = 0, y = 97, blur = 33.5, alpha = 0.04 },
    { x = 0, y = 47, blur = 27.5, alpha = 0.06 },
    { x = 0, y = 12, blur = 24.5, alpha = 0.10 },
    { x = 0, y = 11, blur = 23,   alpha = 0.13 },
    { x = 0, y = 9,  blur = 10,   alpha = 0.15 },
}

return theme
