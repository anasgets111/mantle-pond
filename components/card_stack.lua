-- Pond push/pop stacked drawer container (`CardStack.qml` + `CardLayer.qml` + `PanelCloseButton.qml`).
-- One layer per stack index, like Pond's Repeater: a push adds a layer, a pop drops one, and the
-- layer in between morphs from front to back card (or back again) on the same node.
local theme = require("config.theme")
local icon_button = require("components.icon_button")
local util = require("lib.util")

local P = theme.panel
local BACK_SCALE = P.back_width / P.width

---@class PondCardStackOpts
---@field id string
---@field open Signal<boolean>
---@field stack Signal<DrawerEntry[]> Stack of `{ page, selection }` entries; top is the front card.
---@field pages table<string, Node|fun(entry: DrawerEntry): Node> Page builders or pre-built nodes keyed by `page`.
---@field on_pop fun() Called by the floating close button (pops one page, or closes at depth 1).

---@param opts PondCardStackOpts
---@return Node
return function(opts)
    local open = opts.open
    local stack = opts.stack
    -- Pond clears the stack once closed (`CardStack.qml:184-191`); dropping layers while hidden
    -- plays no exit, so a reopen starts from fresh layers.
    local shown = util.linger(open, P.collapse_all_duration)

    local depth = stack:map(function(entries)
        return type(entries) == "table" and #entries or 0
    end)
    local front_inset = depth:map(function(count)
        return count > 1 and 32 or 22
    end)

    -- Each page's natural height, so a layer's height is always a number and tweens both ways.
    local geo_keys, geo_signals, page_geo = {}, {}, {}
    for key in pairs(opts.pages) do
        page_geo[key] = geometry(opts.id .. "_geo_" .. key)
        geo_keys[#geo_keys + 1] = key
        geo_signals[#geo_signals + 1] = page_geo[key]
    end
    local page_heights = computed(geo_signals, function(...)
        local rects, heights = { ... }, {}
        for i, key in ipairs(geo_keys) do
            local h = rects[i] and rects[i].height or 0
            heights[key] = h > 0 and h or nil
        end
        return heights
    end, {})

    -- Cache built page nodes by page key so push/pop preserves page subtree state.
    local page_cache = {}
    local function get_page(entry)
        local cached = page_cache[entry.page]
        if cached then
            return cached
        end
        local page = opts.pages[entry.page]
        if not page then
            return nil
        end
        local built ---@type Node
        if type(page) == "function" then
            built = page(entry)
        else
            built = page
        end
        local wrapped = rect {
            id = opts.id .. "_page_" .. tostring(entry.page),
            width = P.width,
            geometry = page_geo[entry.page],
            children = { built },
        }
        page_cache[entry.page] = wrapped
        return wrapped
    end

    local page_anim = { duration = P.page_duration, easing = P.ease_out_expo }
    -- A page's own resize eases 220 ms OutCubic (`wifi/Join.qml`, `AddNetwork.qml`); a push or pop
    -- keeps the stack's motion. The window outlasts the push, since a new entry retimes a running tween.
    local height_anim = pulse(depth, 2 * P.page_duration):map(function(moving)
        return moving and page_anim or { duration = P.open_duration, easing = "out_cubic" }
    end)

    local layer_cache = {}
    local function layer(index, entry)
        local cache_key = index .. ":" .. entry.page
        if layer_cache[cache_key] then
            return layer_cache[cache_key]
        end
        local page = get_page(entry)
        if not page then
            return nil
        end
        local rel = depth:map(function(count)
            return count - index
        end)
        local is_back = rel:map(function(r)
            return r > 0
        end)
        local function pick(front, back)
            return is_back:map(function(b)
                return b and back or front
            end)
        end
        -- Front: its page's height. Back: flush with the front card's bottom (`CardStack.qml:239`).
        local last_height
        local height = computed({ stack, page_heights, front_inset }, function(entries, heights, inset)
            if type(entries) ~= "table" or not entries[index] then
                return last_height
            end
            local own = heights[entries[index].page]
            local front = heights[entries[#entries].page]
            last_height = (#entries > index and front) and (front + inset - 16) or own
            return last_height
        end)
        local anim = {
            margin = page_anim,
            width = page_anim,
            height = height_anim,
            radius = page_anim,
            shadows = page_anim,
            background = page_anim,
            -- Pop: the front card shrinks to nothing about 40 ms into Pond's 350 ms expo progress.
            exit = { duration = 40, easing = "linear", scale = 0 },
        }
        if index > 1 then
            -- Push: the new card grows from 0.92 and fades in (`CardStack.qml:52-54,249`).
            anim.scale = { duration = P.page_duration, easing = P.ease_out_expo, from = 0.92 }
            anim.opacity = { duration = P.page_duration, easing = P.ease_out_expo, from = 0 }
        end
        local node = rect {
            id = opts.id .. "_layer_" .. index,
            z = index,
            width = pick(P.width, P.back_width),
            height = height,
            margin = computed({ is_back, front_inset }, function(back, inset)
                return back and { left = 16, top = 16 } or { left = 0, top = inset }
            end),
            align_h = "start",
            align_v = "start",
            radius = pick(P.radius, P.back_radius),
            scale = 1,
            opacity = 1,
            origin = { x = 0.5, y = 1 },
            visible = rel:map(function(r)
                return r <= 1
            end),
            hittable = rel:map(function(r)
                return r == 0
            end),
            clip = "rounded",
            compositor_blur = theme.translucent,
            border_width = 1,
            border_color = theme.panel_border("panelBorder"),
            shadows = pick(theme.front_shadows, theme.back_shadows),
            -- Swallow clicks on card padding so they never reach the dismiss scrim underneath.
            on_click = function() end,
            cursor = "default",
            animate = anim,
            children = {
                rect {
                    width = "fill",
                    height = "fill",
                    hittable = false,
                    background = computed({ theme.current, is_back }, function(palette, back)
                        return palette.panelGradient
                            or ((palette.translucent or not back) and palette.panelSurface or palette.backSurface)
                    end),
                    effect = computed({ theme.current, is_back }, function(palette, back)
                        local effect = {}
                        if palette.translucent and index > 1 and not back then
                            effect.backdrop = { blur = 12 }
                        end
                        if palette.panelGradient then
                            effect.shader = { source = theme.dither_shader, input = "content" }
                        end
                        return effect
                    end),
                    animate = { background = page_anim },
                },
                -- Lay out the page at full 316px width and scale it to the card (`CardLayer.qml:363`).
                rect {
                    width = P.width,
                    align_h = "start",
                    align_v = "start",
                    scale = pick(1, BACK_SCALE),
                    origin = { x = 0, y = 0 },
                    animate = { scale = page_anim },
                    children = { page },
                },
            },
        }
        layer_cache[cache_key] = node
        return node
    end

    local close_btn = icon_button.close {
        id = opts.id .. "_close",
        z = 100,
        align_h = "start",
        align_v = "start",
        margin = front_inset:map(function(inset)
            return { left = 296, top = inset - 20 }
        end),
        animate = {
            margin = page_anim,
        },
        on_click = opts.on_pop,
    }

    local layers = computed({ stack, shown }, function(entries, is_shown)
        local out = { close_btn }
        if is_shown and type(entries) == "table" then
            for i, entry in ipairs(entries) do
                out[#out + 1] = layer(i, entry)
            end
        end
        return out
    end, {})

    -- Open 220 ms InOutCubic, close 200 ms expo (`CardStack.qml:66-81`).
    local open_anim = open:map(function(is_open)
        return is_open and { duration = P.open_duration, easing = "in_out_cubic" }
            or { duration = P.collapse_all_duration, easing = P.ease_out_expo }
    end)

    return rect {
        id = opts.id,
        width = P.stack_width,
        visible = shown,
        opacity = open:map(function(is_open) return is_open and 1 or 0 end),
        scale = open:map(function(is_open) return is_open and 1 or 0.9 end),
        origin = { x = 0, y = 1 },
        animate = {
            opacity = open_anim,
            scale = open_anim,
        },
        children = layers,
    }
end
