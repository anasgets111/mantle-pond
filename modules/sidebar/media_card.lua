-- Pond hover-expanding media player card (`media/Player.qml`).
local theme = require("config.theme")
local icons = require("config.icons")
local ui_state = require("lib.ui_state")
local media = require("lib.media")
local util = require("lib.util")
local card = require("components.card")

local function control_button(opts)
    local btn_hover = hover(opts.hover_id)
    local size = theme.sidebar.media_control_size

    local src = computed({ btn_hover, opts.icon, opts.hover_icon or opts.icon }, function(hovered, normal, hov)
        return hovered and hov or normal
    end)

    local opacity = computed({ opts.available, btn_hover, opts.resting_opacity or 1 }, function(avail, hovered, rest)
        if not avail then
            return 0.35
        end
        return hovered and 1 or rest
    end)

    -- 20x20 layout box with enlarged unclipped hit area (`Player.qml:177-203`) so controls fit
    -- inside Pond's 92px expanded / 116px collapsed hovered card heights without clipping.
    return rect {
        width = size,
        height = size,
        clip = "none",
        children = {
            rect {
                width = opts.hit_w or (size + 4),
                height = opts.hit_h or (size + 8),
                align_h = "center",
                align_v = "center",
                hover = btn_hover,
                cursor = opts.available:map(function(avail)
                    return avail and "pointer" or "default"
                end),
                accessible_name = opts.accessible_name,
                on_click = function()
                    if opts.available:get() then
                        opts.on_click()
                    end
                end,
            },
            image {
                source = src,
                width = size,
                height = size,
                fit = "contain",
                align_h = "center",
                align_v = "center",
                hittable = false,
                opacity = opacity,
                animate = {
                    opacity = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
                },
            },
        },
    }
end

-- Pond `MarqueeText.qml`: overflow fades over the last 14 px and, while playing, scrolls 22 px/s
-- after 900 ms, with a second copy 24 px behind.
-- ponytail: no left-edge fade as the text leaves; keyframes cannot feed an offset-driven mask.
local MARQUEE_WIDTH = 84
local MARQUEE_FADE = {
    gradient = "linear",
    angle = 90,
    stops = { { 0, "#000000" }, { 1 - 14 / MARQUEE_WIDTH, "#000000" }, { 1, "#00000000" } },
}

local function marquee(name, content, playing, props)
    local geo = geometry(name)
    local overflow = geo:map(function(rect)
        return rect.width > MARQUEE_WIDTH + 0.5
    end)
    local cycle = computed({ geo, overflow, playing }, function(rect, over, on)
        return (over and on) and rect.width + 24 or 0
    end)
    local function line(extra)
        local node = { content = content, font = theme.font.body, font_size = theme.font.md, line_height = 1.45 }
        for key, value in pairs(props) do
            node[key] = value
        end
        for key, value in pairs(extra) do
            node[key] = value
        end
        return text(node)
    end
    return rect {
        width = MARQUEE_WIDTH,
        clip = "box",
        mask = overflow:map(function(over)
            return over and MARQUEE_FADE or nil
        end),
        children = {
            row {
                spacing = 24,
                translate = { x = 0, y = 0 },
                animate = cycle:map(function(width)
                    if width == 0 then
                        return nil
                    end
                    local frames = {
                        { x = 0,                         y = 0 },
                        { value = { x = 0, y = 0 },      duration = 900 },
                        { value = { x = -width, y = 0 }, duration = math.max(3200, math.floor(width / 22 * 1000 + 0.5)) },
                    }
                    return { translate = { duration = 900, easing = "linear", keyframes = frames, loops = "infinite" } }
                end),
                children = {
                    line { geometry = geo },
                    line {
                        visible = cycle:map(function(width)
                            return width > 0
                        end),
                    },
                },
            },
        },
    }
end

---@param output string
---@return Node
return function(output)
    local expanded = ui_state.sidebar_expanded
    local card_hover = hover("pond_media_" .. output)

    local is_playing = media.selected:map(function(player)
        return player and player.play_state == "playing" or false
    end)

    local title_text = media.selected:map(function(player)
        if not player then
            return ""
        end
        if player.title ~= "" then
            return player.title
        end
        return player.identity ~= "" and player.identity or "Unknown track"
    end)

    local subtitle_text = media.selected:map(function(player)
        if not player then
            return ""
        end
        -- "album • artist" (`media/State.qml:20-24`).
        local parts = {}
        for _, field in ipairs({ player.album, player.artist }) do
            field = util.trim(field:gsub("[\r\n]+", " "))
            if field ~= "" then
                parts[#parts + 1] = field
            end
        end
        return table.concat(parts, " • ")
    end)

    local art_path = media.selected:map(function(player)
        return (player and player.album_art_path) or ""
    end)

    local has_art = art_path:map(function(path)
        return path ~= ""
    end)

    local can_prev = media.selected:map(function(player)
        return player and player.can_go_previous == true or false
    end)
    local can_next = media.selected:map(function(player)
        return player and player.can_go_next == true or false
    end)
    local can_toggle = media.selected:map(function(player)
        return player and (player.can_play == true or player.can_pause == true) or false
    end)

    local play_pause_icon = is_playing:map(function(playing)
        return playing and icons.asset.media_pause or icons.asset.media_play
    end)
    local play_pause_hover = is_playing:map(function(playing)
        return playing and icons.asset.media_pause or icons.asset.media_play_hover
    end)
    local play_pause_rest = is_playing:map(function(playing)
        return playing and 0.5 or 1.0
    end)

    local function send(command)
        local player = media.selected:get()
        if player then
            mantle.mpris:control(player.id, command)
        end
    end

    local function album_cover(size)
        return rect {
            width = size,
            height = size,
            radius = 4,
            clip = "rounded",
            background = theme.color("sidebarBorder"),
            children = {
                text {
                    content = icons.music_note,
                    visible = has_art:map(function(ok)
                        return not ok
                    end),
                    font_size = size * 0.45,
                    foreground = theme.color("sidebarForeground"),
                    opacity = 0.5,
                    align_h = "center",
                    align_v = "center",
                },
                image {
                    id = "pond_media_art_" .. output .. "_" .. tostring(size),
                    source = art_path,
                    visible = has_art,
                    width = size,
                    height = size,
                    radius = 4,
                    fit = "cover",
                    async = true,
                    retain = true,
                },
            },
        }
    end

    local expanded_view = column {
        width = theme.sidebar.expanded_width,
        visible = ui_state.sidebar_shown,
        padding = { top = 12, left = 12, right = 12, bottom = 12 },
        spacing = 8,
        children = {
            row {
                width = "fill",
                spacing = 8,
                children = {
                    album_cover(40),
                    column {
                        width = "fill",
                        align_v = "center",
                        children = {
                            marquee("pond_media_title_" .. output, title_text, is_playing, {
                                font_weight = 500,
                                foreground = theme.color("sidebarForeground"),
                            }),
                            marquee("pond_media_subtitle_" .. output, subtitle_text, is_playing, {
                                font_weight = 400,
                                foreground = theme.color("sidebarForeground"),
                                opacity = 0.5,
                            }),
                        },
                    },
                },
            },
            row {
                align_h = "center",
                spacing = 4,
                opacity = card_hover:map(function(hovered)
                    return hovered and 1 or 0
                end),
                hittable = card_hover,
                animate = {
                    opacity = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
                },
                children = {
                    control_button {
                        hover_id = "pond_media_prev_exp_" .. output,
                        icon = icons.asset.media_previous,
                        hover_icon = icons.asset.media_previous_hover,
                        available = can_prev,
                        accessible_name = "Previous track",
                        on_click = function() send("previous") end,
                    },
                    control_button {
                        hover_id = "pond_media_toggle_exp_" .. output,
                        icon = play_pause_icon,
                        hover_icon = play_pause_hover,
                        resting_opacity = play_pause_rest,
                        available = can_toggle,
                        accessible_name = "Play or pause",
                        on_click = function() send("play_pause") end,
                    },
                    control_button {
                        hover_id = "pond_media_next_exp_" .. output,
                        icon = icons.asset.media_next,
                        hover_icon = icons.asset.media_next_hover,
                        available = can_next,
                        accessible_name = "Next track",
                        on_click = function() send("next") end,
                    },
                },
            },
        },
    }

    local collapsed_view = column {
        width = theme.sidebar.collapsed_width,
        visible = ui_state.sidebar_shown:map(function(exp)
            return not exp
        end),
        padding = 8,
        spacing = 8,
        children = {
            album_cover(32),
            column {
                spacing = 0,
                align_h = "center",
                opacity = card_hover:map(function(hovered)
                    return hovered and 1 or 0
                end),
                hittable = card_hover,
                animate = {
                    opacity = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
                },
                children = {
                    control_button {
                        hover_id = "pond_media_prev_col_" .. output,
                        icon = icons.asset.media_previous,
                        hover_icon = icons.asset.media_previous_hover,
                        available = can_prev,
                        hit_w = theme.sidebar.media_control_size + 8,
                        hit_h = theme.sidebar.media_control_size,
                        accessible_name = "Previous track",
                        on_click = function() send("previous") end,
                    },
                    control_button {
                        hover_id = "pond_media_toggle_col_" .. output,
                        icon = play_pause_icon,
                        hover_icon = play_pause_hover,
                        resting_opacity = play_pause_rest,
                        available = can_toggle,
                        hit_w = theme.sidebar.media_control_size + 8,
                        hit_h = theme.sidebar.media_control_size,
                        accessible_name = "Play or pause",
                        on_click = function() send("play_pause") end,
                    },
                    control_button {
                        hover_id = "pond_media_next_col_" .. output,
                        icon = icons.asset.media_next,
                        hover_icon = icons.asset.media_next_hover,
                        available = can_next,
                        hit_w = theme.sidebar.media_control_size + 8,
                        hit_h = theme.sidebar.media_control_size,
                        accessible_name = "Next track",
                        on_click = function() send("next") end,
                    },
                },
            },
        },
    }

    local card_height = computed({ ui_state.sidebar_layout, card_hover }, function(exp, hovered)
        if exp then
            return hovered and 92 or 64
        end
        return hovered and 116 or 48
    end)

    local classic_fill = computed({ card_hover, theme.current }, function(hovered, palette)
        return hovered and theme.media_hover_bg or palette.sidebarBackground
    end)

    return card {
        id = "pond_media_" .. output,
        margin = { left = theme.sidebar.outer_margin },
        visible = media.shown,
        width = expanded:map(function(exp)
            return exp and theme.sidebar.expanded_width or theme.sidebar.collapsed_width
        end),
        height = card_height,
        clip = "rounded",
        hover = card_hover,
        classic_color = classic_fill,
        animate = {
            width = ui_state.sidebar_width_motion,
            -- Hover reveal: Motion.qml at mediaRevealDuration (Player.qml:36-43).
            height = ui_state.sidebar_height_motion({ duration = theme.sidebar.media_reveal_duration, easing = { 0.2, 0, 0, 1 } }),
        },
        children = { expanded_view, collapsed_view },
    }
end
