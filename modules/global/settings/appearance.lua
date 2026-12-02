-- Appearance (`settings/appearance/Panel.qml`): Pond's five theme discs, then the wallpaper source
-- (Daylight sky or a picture from `lib/wallpaper.lua`'s folder) and the picture transition.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local store = require("lib.store")
local wallpaper = require("lib.wallpaper")
local switcher = require("components.switcher")
local setting_row = require("components.setting_row")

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

-- Picture choice: the folder's files as thumbnails; the ring marks the first screen's picture.
local current_path = computed({ store.wallpapers, mantle.folders, mantle.screens },
    function(wallpapers, files, screens)
        local first = screens and screens[1]
        return first and wallpaper.path_in(wallpapers, first.name, files) or ""
    end, "")
local entries = mantle.folders:map(function(files)
    local folder = wallpaper.folder_in(files)
    return folder and folder.entries or {}
end, {})
local is_image = wallpaper.mode:map(function(mode) return mode == "image" end)

local thumbs = list {
    direction = "horizontal",
    width = "fill",
    height = S.thumb_height,
    spacing = S.row_gap,
    scroll = scroll("pond_appearance_thumbs"),
    visible = is_image,
    items = entries,
    key = function(entry)
        return entry.path
    end,
    each = function(entry)
        local on = current_path:map(function(path) return path == entry.path end)
        return rect {
            width = S.thumb_width,
            height = S.thumb_height,
            radius = theme.panel.row_radius,
            clip = "rounded",
            border_width = util.choose(on, 2, 0),
            border_color = theme.color("accent"),
            cursor = "pointer",
            accessible_name = entry.name,
            on_click = function()
                wallpaper.set(wallpaper.outputs(), entry.path)
            end,
            children = {
                image {
                    id = "pond_thumb_" .. entry.path,
                    source = entry.path,
                    width = "fill",
                    height = "fill",
                    fit = "cover",
                    async = true,
                },
            },
        }
    end,
}

local fields = column {
    width = "fill",
    padding = { left = S.inset, right = S.inset, bottom = S.inset },
    spacing = S.row_gap,
    children = {
        setting_row {
            id = "wallpaper_mode",
            title = "Wallpaper",
            trailing = switcher {
                id = "wallpaper_mode",
                framed = false,
                align_v = "center",
                options = { { key = "daylight", label = "Daylight" }, { key = "image", label = "Picture" } },
                value = wallpaper.mode,
                on_select = wallpaper.set_mode,
            },
        },
        thumbs,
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
}
