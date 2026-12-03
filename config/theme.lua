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
    ease = { 0.2, 0, 0, 1 }, -- `Motion.qml`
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
    -- Not in Pond (niri's `gaps 10` makes it there): kept clear between the sidebar and windows.
    window_gap = 10,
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
    -- Pond eases `collapseProgress` 300 ms on bezier (0.2,0,0,1) (Motion.qml), width over 0–0.56 and
    -- height over 0.56–1 (Theme.qml:101-102). Each phase is that curve's split at 0.56 (68 ms in) on
    -- collapse, 0.44 (53 ms in) on expand, so collapse runs width then height and expand the reverse.
    collapse = {
        swap = 68,
        width = { duration = 68, easing = { 0.4778, 0, 0.4395, 0.5209 } },
        height = { duration = 232, easing = { 0.1394, 0.5193, 0.4057, 1 } },
    },
    expand = {
        swap = 53,
        height = { duration = 53, easing = { 0.5174, 0, 0.5589, 0.4807 } },
        width = { delay = 53, duration = 247, easing = { 0.112, 0.4791, 0.3431, 1 } },
    },
    half_swap = 60, -- progress 0.5: collapse glyph, screenshot size (BottomControls.qml:331, Sidebar.qml:245)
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
    drag_glyph_size = 13.913043975830078,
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

-- Wallpaper ground under the sky or picture (wallpaper/desktop/Content.qml) and the niri overview blur.
theme.wallpaper = { ground = "#0B101C", overview_blur = 32 }

-- Sidebar feedback cards (BrightnessFeedback.qml, KeyboardFeedback.qml, battery/Notification.qml).
theme.feedback = {
    height = 36,
    dots = 10,
    dot_size = 6,
    dot_gap = 5,
    icon_size = 16,
    icon_gap = 9,
    slider_width = 132,
    -- Floating cards sit this far above the screen's bottom edge.
    float_bottom = 40,
    -- Collapsed volume pill: right of the sidebar, level with the sound control.
    beside_gap = 4,
    beside_bottom = 96,
    layout_padding = 16,
    layout_row = 16,
    layout_gap = 12,
    radio = 16,
    radio_dot = 12,
    charger_height = 34,
    charger_radius = 8,
    charger_padding = 12,
    charger_offset = 20,
    charger_ms = 2500,
    charging_surface = "#2E3324",
    charging_text = theme.battery_charging,
    unplugged_surface = "#343024",
    unplugged_text = theme.battery_low_yellow,
    -- Low-battery alert by tier (`battery/State.qml:17-18`, `Notification.qml`).
    low_text = { [10] = theme.battery_low_yellow, [5] = theme.battery_low_orange, [3] = theme.battery_low_red },
    low_surface = { [10] = "#343024", [5] = "#342A24", [3] = "#3E2222" },
    alert_width = 140,
    dismiss_size = 24,
}

-- Lock screen (lockscreen/frontend/Theme.qml, Layout.qml): fixed across all five themes.
theme.lock = {
    grid = "#F0E5FF",
    lavender = "#D1C9FF",
    glyph = "#643957",
    orange = "#FF9F67",
    error = "#F3798C",
    success = "#CEF058",
    power_label = "#FFC5A7",
    battery_text = "#1D1D1D",
    battery_track = theme.rgba_hex(0.973, 0.976, 0.976, 0.2),
    label_size = 20,
    -- One serif line, fixed so an empty prompt or status keeps the field row centred.
    line = 24,
    edge = 10,
    button = 80,
    nameplate_height = 40,
    nameplate_padding = 15,
    battery_width = 66,
    battery_height = 13,
    battery_line = 2,
    battery_pill_min = 34,
    battery_pill_padding = 4,
    wifi_size = 24,
    field_width = 320,
    -- One grid cell: the field's height and the orange enter cell beside it.
    cell = 80,
    -- CAPS/LOCK over the field: CAPS centred 199.5 left of centre, LOCK ending 228 right of it,
    -- caps tops at y 433 (a 24 px line box at 428; no baseline API, so approximate).
    caps_span = 456,
    caps_width = 57,
    caps_top = 428,
    enter_size = 22,
    moon_width = 1226,
    moon_height = 376,
    -- Sizes are on Pond's canvas: 1080 tall, at least 960 wide, scaled to fit each output.
    canvas_height = 1080,
    canvas_width = 960,
    -- Pond's middle row sits 20 px above centre (y 480..560 of a 1080 canvas).
    row_offset = -20,
    -- The success hold before release, within the engine's 600 ms unlock clamp.
    unlock_ms = 400,
    enter_ms = 450,
    -- A wrong password fills the field red, then clears it (`GridState.js` errorFill/errorClear).
    error_fill_ms = 45,
    error_hold_ms = 450,
    error_clear_ms = 1000,
    -- Unlock reveal (`DesktopCover.qml`, `ExitTransition.qml`): quadrants split at 1000/1920 and
    -- 400/1080 drop every 170 ms; the moon fades 65 ms at the third step.
    split_x = 1000 / 1920,
    split_y = 400 / 1080,
    reveal_step_ms = 170,
    moon_fade_ms = 65,
}

-- Panel-width dialogs: polkit and Bluetooth pairing (bluetooth/Pairing.qml).
theme.dialog = {
    inset = 20,
    bottom = 16,
    gap = 12,
    button_gap = 8,
    body_opacity = 0.7,
    meta_opacity = 0.5,
    status_opacity = 0.6,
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
    -- The hub's cards reveal one by one in a shuffled order (`Window.qml` `revealTimer`).
    stagger_interval = 28,
    reveal_duration = 32,
    category_radius = 16,
}

-- The hub's session column (`settings/SessionButton.qml`): hover card and control colours per action.
theme.session = {
    size = 127,
    radius = 12,
    control = 80,
    icon = 32,
    dot = 6,
    dot_x = 110,
    dot_y = 11,
    label_gap = 16,
    label_height = 36,
    label_opacity = 0.7,
    label_delay = 60,
    label_fade = 100,
    lock = { hover = "#FFE51D", control = "#632B0F" },
    suspend = { hover = "#E99FFF", control = "#681D4F" },
    reboot = { hover = "#CEF058", control = "#1B322D" },
    poweroff = { hover = "#FE6146", control = "#632B0F" },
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

-- Classic lifted window: Qt `MultiEffect` blur 0.5 x 10, opacity 0.4, offset (2, 5) (`WindowIcon.qml:39-46`).
theme.lift_shadows = shadow_layers { { x = 2, y = 5, blur = 5, alpha = 0.4 } }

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

-- Launcher, clipboard and settings modals (Vicinae screenshots, settings/*.qml).
theme.launcher = {
    width = 638,
    inset = 24,
    search_height = 68,
    search_size = 26,
    card_width = 186,
    card_height = 144,
    card_gap = 16,
    card_radius = 12,
    card_inset = 20,
    card_label = 20,
    icon = 24,
    search_icon = 20,
    -- The card row sits this far under the masthead's hairline.
    cards_top = 17,
}

theme.clipboard = {
    width = 620,
    masthead = 61,
    list_width = 339,
    body_height = 390,
    row_height = 46,
    row_radius = 10,
    group_height = 38,
    group_top = 14,
    preview_inset = 15,
    icon = 16,
    button_height = 32,
    preview_radius = 8,
}

theme.settings = {
    category = 264,
    category_gap = 10,
    category_icon = 48,
    inset = 30,
    body_width = 520,
    row_height = 51,
    row_gap = 8,
    -- An open accordion row (`appearance/Panel.qml` brightness).
    accordion_open = 109,
    -- A row's right inset when it ends in a control, and its chevron.
    trailing_inset = 7,
    chevron = 16,
    -- Keybinds page (`system/Keybinds.qml`, `Key.qml`, `Search.qml`).
    keybinds_height = 676,
    keybinds_top = 143,
    keybind_row = 56,
    keybind_header = 60,
    keybind_list_x = 16,
    search_height = 51,
    key = 40,
    key_ring = 32,
    key_radius = 4,
    key_gap = 5,
    switch_height = 37,
    switch_inset = 2,
    switch_radius = 12,
    switch_padding = 10,
    info_row = 51,
    info_index = 24,
    info_label_x = 54,
    info_value_x = 130,
    theme_tile = 90,
    theme_glyph = 52,
    theme_area = 320,
    caption_x = 60,
    name_x = 469,
    caption_y = 137,
    caption_gap = 24,
    -- Wallpaper page (`appearance/WallpaperPicker.qml`, `WallpaperTile.qml`).
    wallpaper_page_width = 624,
    wallpaper_page_height = 616,
    wallpaper_body_top = 78,
    wallpaper_tile_width = 276,
    wallpaper_tile_height = 155,
    wallpaper_gap = 12,
    wallpaper_ring = 4,
    -- The strip's top, from the screen's (`Tray.qml` `bar.y`).
    tray_top = 15,
    tray_button = 36,
    tray_icon = 16,
    tray_radius = 8,
    tray_button_radius = 6,
    tray_padding = 3,
    tray_menu_width = 236,
    page_max = 760,
    info_logo = 60,
    info_icons_width = 81,
    info_arch_width = 151,
    info_arch_height = 43,
}

-- Manual page and its navigation tutorial (`settings/manual/*.qml`): fixed colours, as in Pond.
theme.manual = {
    outline = "#4A4A4A",
    window = "#303030",
    window_line = theme.rgba_hex(1, 1, 1, 0.2),
    tab_track = "#1D1D1D",
    tab_hover = theme.rgba_hex(1, 1, 1, 0.1),
    contact = "#CBA6F7",
}

-- Appearance theme tiles (appearance/Panel.qml): position in the 580 px card, resting turn, and each
-- theme's identity colours, which stay fixed whichever theme is active.
theme.theme_tiles = {
    {
        key = "north",
        label = "North",
        x = 247,
        y = 2,
        turn = 0,
        hover_fill = theme.with_opacity("#B4C7E8", 0.3),
        hover_glyph = "#B4C7E8",
        active_fill = "#B4C7E8",
        active_glyph = "#2F465C",
        label_color = "#B4C7E8"
    },
    {
        key = "daylight",
        label = "Daylight",
        x = 149,
        y = 101,
        turn = 0,
        hover_glyph = "#F5E4C8",
        active_glyph = "#FFF2DD",
        gradient = { gradient = "linear", angle = 180, stops = { { 0, "#496070" }, { 1, "#E7BDA7" } } }
    },
    {
        key = "unthemed",
        label = "Unthemed",
        x = 247,
        y = 101,
        turn = 90,
        hover_fill = "#4C4C4C",
        hover_glyph = "#FFFFFF",
        active_fill = theme.rgba_hex(1, 1, 1, 0.8),
        active_glyph = "#282828"
    },
    {
        key = "hazel",
        label = "Hazel",
        x = 345,
        y = 101,
        turn = 90,
        hover_fill = theme.with_opacity("#D3A95A", 0.3),
        hover_glyph = "#EBC98B",
        active_fill = "#EBC98B",
        active_glyph = "#3C2E24",
        label_color = "#EBC98B"
    },
    {
        key = "wisteria",
        label = "Wisteria",
        x = 247,
        y = 199,
        turn = 45,
        hover_fill = theme.with_opacity("#D1C9FF", 0.3),
        hover_glyph = "#D1C9FF",
        active_fill = "#D1C9FF",
        active_glyph = "#38224D",
        label_color = "#D1C9FF"
    },
}
theme.theme_tile_rest = theme.rgba_hex(1, 1, 1, 0.1)
theme.info_index_border = theme.rgba_hex(1, 1, 1, 0.15)
theme.info_contact = "#CBA6F7"

return theme
