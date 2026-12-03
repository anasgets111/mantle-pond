-- Appearance (`settings/appearance/Panel.qml`): Pond's five theme discs, then a Wallpaper row that
-- opens the picker page and, a port extra, the picture transition.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local store = require("lib.store")
local wallpaper = require("lib.wallpaper")
local sky_state = require("lib.sky_state")
local ui_state = require("lib.ui_state")
local switcher = require("components.switcher")
local setting_row = require("components.setting_row")
local slider = require("components.slider")

local S = theme.settings
local MOTION = { duration = theme.modal.category_hover_duration, easing = "in_out_cubic" }

local preview = state("pond_appearance_preview", "")

local function label_of(key)
    local tile = util.find(theme.theme_tiles, function(entry) return entry.key == key end)
    return tile and tile.label or ""
end

local function tile_node(tile)
    local tile_hover = hover("pond_theme_tile_" .. tile.key)
    local selected = theme.name:map(function(name) return name == tile.key end)
    -- 0 at rest, 1 hovered or selected: drives the glyph's turn, size and opacity.
    local emphasis = computed({ tile_hover, selected }, function(hovered, on)
        return (hovered or on) and 1 or 0
    end)
    local disc = S.theme_tile
    return rect {
        width = disc,
        height = disc,
        margin = { left = tile.x, top = tile.y },
        radius = disc / 2,
        hover = tile_hover,
        on_hover = function(inside)
            if inside then
                preview:set(tile.key)
            elseif preview:get() == tile.key then
                preview:set("")
            end
        end,
        cursor = "pointer",
        accessible_name = tile.label,
        on_click = function()
            theme.set(tile.key)
        end,
        children = {
            rect {
                width = "fill",
                height = "fill",
                radius = disc / 2,
                background = theme.theme_tile_rest,
                opacity = emphasis:map(function(on) return 1 - on end),
                animate = { opacity = MOTION },
            },
            rect {
                width = "fill",
                height = "fill",
                radius = disc / 2,
                background = tile.gradient or tile.hover_fill,
                opacity = computed({ tile_hover, selected }, function(hovered, on)
                    return (hovered and not on) and (tile.gradient and 0.5 or 1) or 0
                end),
                animate = { opacity = MOTION },
            },
            rect {
                width = "fill",
                height = "fill",
                radius = disc / 2,
                background = tile.gradient or tile.active_fill,
                opacity = util.choose(selected, 1, 0),
                animate = { opacity = MOTION },
            },
            icon {
                name = icons.asset.theme_symbol[tile.key],
                size = S.theme_glyph,
                align_h = "center",
                align_v = "center",
                foreground = computed({ tile_hover, selected }, function(hovered, on)
                    return on and tile.active_glyph or hovered and tile.hover_glyph or theme.white
                end),
                rotate = emphasis:map(function(on) return tile.turn * (1 - on) end),
                scale = emphasis:map(function(on) return (40 + 12 * on) / S.theme_glyph end),
                opacity = emphasis:map(function(on) return 0.6 + 0.4 * on end),
                animate = { rotate = MOTION, scale = MOTION, opacity = MOTION, foreground = MOTION },
            },
        },
    }
end

local function caption(content, top, color, opacity)
    return text {
        content = content,
        margin = { left = top.x, top = top.y },
        font_size = theme.font.label,
        foreground = color or theme.color("text"),
        opacity = opacity or 0.7,
        animate = { opacity = { duration = theme.modal.close_duration, easing = "out_cubic" } },
    }
end

local discs = {
    caption("Theme:", { x = S.caption_x, y = S.caption_y }),
    caption(theme.name:map(label_of), { x = S.name_x, y = S.caption_y },
        computed({ theme.name, theme.current }, function(name, palette)
            local tile = util.find(theme.theme_tiles, function(entry) return entry.key == name end)
            return tile and tile.label_color or theme.with_opacity(palette.selection, 0.7)
        end), 1),
    caption(computed({ preview, theme.name }, function(hovered, name)
        return hovered ~= name and label_of(hovered) or ""
    end), { x = S.name_x, y = S.caption_y + S.caption_gap }),
}
for _, tile in ipairs(theme.theme_tiles) do
    discs[#discs + 1] = tile_node(tile)
end

local is_image = wallpaper.mode:map(function(mode) return mode == "image" end)

-- Screen brightness (`appearance/Accordion.qml`): the backlight's percent, or "Unavailable" and inert
-- without one. ponytail: built-in backlight only; external monitors over DDC/CI need an engine capability.
local backlight = mantle.brightness
local has_backlight = backlight:map(function(state) return state ~= nil end, false)
local brightness_open = state("pond_brightness_open", false)
ui_state.settings_pages:on_change(function() brightness_open:set(false) end)
local brightness_shown = computed({ has_backlight, brightness_open }, function(on, open) return on and open end, false)
local brightness_hover = hover("pond_setting_brightness")
local ACCORDION = { duration = 240, easing = "in_out_cubic" }

local brightness_row = column {
    width = "fill",
    height = util.choose(brightness_shown, S.accordion_open, S.row_height),
    radius = util.choose(brightness_shown, 16, theme.panel.row_radius),
    clip = "rounded",
    background = computed({ theme.current, brightness_hover }, function(palette, over)
        return over and palette.controlHover or palette.accordionRow
    end),
    animate = { height = ACCORDION, background = { duration = 160, easing = "out_cubic" } },
    children = {
        row {
            width = "fill",
            height = S.row_height,
            padding = { left = theme.dialog.inset, right = theme.dialog.inset },
            spacing = theme.dialog.gap,
            hover = brightness_hover,
            hittable = has_backlight,
            cursor = "pointer",
            accessible_name = "Screen brightness",
            on_click = function() brightness_open:set(not brightness_open:get()) end,
            children = {
                text {
                    content = "Screen brightness",
                    align_v = "center",
                    font_size = theme.font.label,
                    foreground = theme.color("text"),
                    opacity = 0.7,
                },
                rect { width = "fill" },
                text {
                    content = backlight:map(function(state)
                        return state and (state.percent .. "%") or "Unavailable"
                    end, "Unavailable"),
                    align_v = "center",
                    font_size = theme.font.label,
                    foreground = theme.color("text"),
                    opacity = 0.7,
                },
                image {
                    source = icons.asset.appearance_chevron,
                    width = S.chevron,
                    height = S.chevron,
                    fit = "contain",
                    align_v = "center",
                    visible = has_backlight,
                    rotate = util.choose(brightness_shown, 180, 0),
                    animate = { rotate = { duration = 220, easing = "in_out_cubic" } },
                },
            },
        },
        rect {
            width = "fill",
            padding = { left = theme.dialog.inset, right = theme.dialog.inset, top = 5 },
            children = {
                slider {
                    name = "pond_settings_brightness",
                    signal = backlight,
                    read = function(state) return state and state.percent end,
                    -- Raw 0 turns many panels off.
                    on_commit = function(percent) backlight:set(math.max(1, percent)) end,
                    max = 100,
                    show_inline_value = false,
                    accessible_name = "Screen brightness",
                },
            },
        },
    },
}

local fields = column {
    width = "fill",
    padding = { left = S.inset, right = S.inset, bottom = S.inset },
    spacing = S.row_gap,
    children = {
        setting_row {
            id = "wallpaper",
            title = "Wallpaper",
            value = util.choose(is_image, "Custom", "Dynamic"),
            on_click = function() ui_state.push_settings_page("wallpaper") end,
        },
        setting_row {
            id = "wallpaper_transition",
            title = "Transition",
            visible = is_image,
            trailing = switcher {
                id = "wallpaper_transition",
                framed = false,
                align_v = "center",
                options = wallpaper.effects:map(function(names)
                    local out = {}
                    for index, name in ipairs(names) do
                        out[index] = { key = name, label = name:sub(1, 1):upper() .. name:sub(2) }
                    end
                    return out
                end),
                value = wallpaper.effect,
                on_select = wallpaper.set_effect,
            },
        },
        brightness_row,
    },
}

-- Wallpaper page (`WallpaperPicker.qml`, `WallpaperTile.qml`): "Choose an image",
-- the folder's pictures, then the Daylight sky, two per row in 1 px selection rings 4 px out, scrolling under the title.
local W = S.wallpaper_tile_width
local H = S.wallpaper_tile_height
local RING = S.wallpaper_ring
local HOME = os.getenv("HOME") or ""

local current_path = computed({ store.wallpapers, mantle.folders, mantle.screens },
    function(wallpapers, files, screens)
        local first = screens and screens[1]
        return first and wallpaper.path_in(wallpapers, first.name, files) or ""
    end, "")

-- `control.py`'s entries: the file name over its folder, `~/` under home.
local function picture(path)
    local folder, name = path:match("^(.*)/([^/]*)$")
    if HOME ~= "" and folder:sub(1, #HOME + 1) == HOME .. "/" then
        folder = "~" .. folder:sub(#HOME + 1)
    end
    return { key = path, path = path, title = name, subtitle = folder }
end

-- ponytail: a picked image outside `wallpaper.FOLDER` keeps a tile only while it is the wallpaper;
-- Pond remembers every import. Persist a list in `lib/store.lua` if that matters.
local tiles = computed({ mantle.folders, current_path }, function(files, current)
    local out = { { key = "add", adding = true, title = "Choose an image" } }
    if current ~= "" and current:match("^(.*)/") ~= wallpaper.FOLDER then
        out[#out + 1] = picture(current)
    end
    local folder = wallpaper.folder_in(files)
    for _, entry in ipairs(folder and folder.entries or {}) do
        out[#out + 1] = picture(entry.path)
    end
    -- `control.py`: Daylight follows the pictures.
    out[#out + 1] = { key = "dynamic", dynamic = true, title = "Daylight (dynamic)", subtitle = "Changes through the day" }
    for index, tile in ipairs(out) do
        tile.index = index
    end
    return out
end)

local grid_scroll = scroll("pond_settings_wallpaper")

-- `State.qml` `pickWallpaper`: zenity in the folder; a cancel exits 1 and changes nothing. The modal
-- host's top layer and exclusive keyboard would cover the dialog, so Settings steps aside meanwhile
-- and comes back on this page.
local picking = false
local function pick()
    if picking then
        return
    end
    picking = true
    ui_state.active_modal:set("")
    process.capture("zenity", {
        "--file-selection", "--title=Choose a wallpaper", "--filename=" .. wallpaper.FOLDER .. "/",
        "--file-filter=Images | *.png *.jpg *.jpeg *.webp *.gif *.PNG *.JPG *.JPEG",
    }, function(out, code)
        picking = false
        if code then
            ui_state.active_modal:set("wallpaper_picker")
        end
        local path = code == 0 and out and out:match("^(.-)\n?$") or ""
        if path ~= "" then
            wallpaper.set(wallpaper.outputs(), path)
        end
    end)
end

local function tile_name(tile)
    return "pond_wallpaper_" .. tile.key
end

-- Arrows step one tile sideways or one row up and down, scrolling the row into view.
local STEPS = { Left = -1, Right = 1, Up = -2, Down = 2 }
local function step(from, press)
    local target = STEPS[press.name] and tiles:get()[from + STEPS[press.name]]
    if not target then
        return STEPS[press.name] ~= nil
    end
    grid_scroll:reveal((target.index + 1) // 2)
    focus_target(tile_name(target)):request()
    return true
end

local function wallpaper_tile(tile)
    local name = tile_name(tile)
    local tile_hover, tile_focus = hover(name), focused(name)
    local lit = computed({ tile_hover, tile_focus }, function(over, on) return over or on end, false)
    local selected = computed({ wallpaper.mode, current_path }, function(mode, path)
        if tile.dynamic then
            return mode == "daylight"
        end
        return mode == "image" and path == tile.path
    end, false)
    local ringed = computed({ selected, tile_focus }, function(on, focus) return on or focus end, false)
    local face = tile.dynamic
        and shader { width = "fill", height = "fill", source = wallpaper.SKY_SHADER, params = sky_state.params }
        or tile.path and
        image { id = name, source = tile.path, width = "fill", height = "fill", fit = "cover", async = true }
    local layers = tile.adding and {
        image { source = icons.asset.add_wallpaper, width = 32, height = 32, margin = { left = 16, top = 16 } },
        text {
            content = tile.title,
            margin = { left = 24, top = 110 },
            font = theme.font.title,
            font_size = 20,
            foreground = theme.color("text"),
        },
    } or {
        face,
        rect {
            width = "fill",
            height = "fill",
            visible = lit,
            children = {
                rect {
                    width = "fill",
                    height = 55,
                    align_v = "end",
                    background = { gradient = "linear", angle = 180, stops = { { 0, theme.transparent }, { 1, theme.rgba_hex(0, 0, 0, 0.6) } } },
                },
                text {
                    content = tile.title,
                    width = W - 58,
                    margin = { left = 12, top = 112 },
                    elide = "end",
                    font_size = theme.font.label,
                    font_weight = 500,
                    foreground = theme.white,
                },
                text {
                    content = tile.subtitle,
                    width = W - 58,
                    margin = { left = 12, top = 129 },
                    elide = "end",
                    font_size = theme.font.label,
                    font_weight = 500,
                    foreground = theme.rgba_hex(1, 1, 1, 0.49),
                },
            },
        },
    }
    return rect {
        width = W + 2 * RING,
        height = H + 2 * RING,
        radius = 16,
        border_width = util.choose(ringed, 1, 0),
        border_color = theme.color("selection"),
        children = {
            rect {
                width = W,
                height = H,
                margin = { left = RING, top = RING },
                radius = 12,
                clip = "rounded",
                background = tile.adding and computed({ theme.current, lit }, function(palette, on)
                    return on and palette.controlHover or palette.controlFill
                end) or theme.color("controlFill"),
                hover = tile_hover,
                focused = tile_focus,
                focus_target = focus_target(name),
                focus_ring = false,
                cursor = "pointer",
                accessible_name = tile.subtitle and tile.title .. ", " .. tile.subtitle or tile.title,
                on_click = function()
                    if tile.adding then
                        pick()
                    elseif tile.dynamic then
                        wallpaper.set_mode("daylight")
                    else
                        wallpaper.set(wallpaper.outputs(), tile.path)
                    end
                end,
                on_key = function(press) return step(tile.index, press) end,
                children = util.concat(layers, {
                    rect {
                        width = 26,
                        height = 26,
                        radius = 13,
                        align_h = "end",
                        align_v = "end",
                        margin = { right = 12, bottom = 12 },
                        visible = selected,
                        background = theme.white,
                        children = {
                            image { source = icons.asset.check, width = 16, height = 16, align_h = "center", align_v = "center" },
                        },
                    },
                }),
            },
        },
    }
end

-- `roundedContent`: the scroll viewport is masked to the card's radius, its top corners included.
local grid = rect {
    width = "fill",
    radius = theme.modal.radius,
    clip = "rounded",
    children = {
        list {
            width = "fill",
            height = S.wallpaper_page_height - S.wallpaper_body_top,
            spacing = S.wallpaper_gap - 2 * RING,
            scroll = grid_scroll,
            padding = { left = S.inset - RING, bottom = S.inset - RING },
            items = tiles:map(function(all) return util.chunk(all, 2) end),
            key = function(pair) return pair[1].key .. "\n" .. (pair[2] and pair[2].key or "") end,
            each = function(pair)
                return row {
                    spacing = S.wallpaper_gap - 2 * RING,
                    children = { wallpaper_tile(pair[1]), pair[2] and wallpaper_tile(pair[2]) or nil },
                }
            end,
        },
    },
}

return {
    title = "Appearance",
    body = column {
        width = "fill",
        children = {
            rect { width = "fill", height = S.theme_area, children = discs },
            fields,
        },
    },
    wallpaper = {
        title = "Wallpaper",
        close_label = "Back to appearance",
        width = S.wallpaper_page_width,
        max_height = S.wallpaper_page_height,
        body_top = S.wallpaper_body_top,
        scroll = grid_scroll,
        body = grid,
    },
}
