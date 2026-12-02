-- Pond push/pop stacked drawer container (`CardStack.qml` + `CardLayer.qml` + `PanelCloseButton.qml`).
local theme = require("config.theme")
local icon_button = require("components.icon_button")
local util = require("lib.util")

---@class PondCardStackOpts
---@field id string
---@field open Signal<boolean>
---@field stack Signal<DrawerEntry[]> Stack of `{ page, selection }` entries; top is the front card.
---@field pages table<string, Node|fun(entry: DrawerEntry): Node> Page builders or pre-built nodes keyed by `page`.
---@field on_pop fun() Called by the floating close button (pops one page, or closes at depth 1).
---@field header_divider? boolean Show Pond's 276px divider at y = 59.5 (default `true`).
---@field max_height? number Optional ceiling for the front card.

local function make_divider()
    return rect {
        width = 276,
        height = 1,
        margin = { left = 20, top = 59.5 },
        align_h = "start",
        align_v = "start",
        z = 2,
        hittable = false,
        background = theme.color("outline"),
    }
end

---@param opts PondCardStackOpts
---@return Node
return function(opts)
    local open = opts.open
    local stack = opts.stack
    local show_divider = opts.header_divider ~= false
    local front_geo = geometry(opts.id .. "_front_geo")

    -- Cache built page nodes by page key so push/pop preserves page subtree state and avoids
    -- rebuilding nodes inside `stack:map`.
    local page_cache = {}
    local function get_page(entry)
        if not entry then
            return nil
        end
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
            width = theme.panel.width,
            children = { built },
        }
        page_cache[entry.page] = wrapped
        return wrapped
    end

    local depth = stack:map(function(entries)
        return type(entries) == "table" and #entries or 0
    end)

    local front_inset = depth:map(function(count)
        return count > 1 and 32 or 22
    end)

    local open_anim = { duration = theme.panel.open_duration, easing = theme.panel.ease_out_expo }
    local page_anim = { duration = theme.panel.page_duration, easing = theme.panel.ease_out_expo }

    local front_effect = computed({ theme.current, depth }, function(palette, count)
        local effect = {}
        if palette.translucent and count > 1 then
            effect.backdrop = { blur = 12 }
        end
        if palette.panelGradient then
            effect.shader = { source = theme.dither_shader, input = "content" }
        end
        return effect
    end)

    local back_divider = show_divider and make_divider() or nil
    local front_divider = show_divider and make_divider() or nil

    local back_children = stack:map(function(entries)
        if type(entries) ~= "table" or #entries < 2 then
            return {}
        end
        local page = get_page(entries[#entries - 1])
        if not page then
            return {}
        end
        return back_divider and { page, back_divider } or { page }
    end)

    local front_children = stack:map(function(entries)
        if type(entries) ~= "table" or #entries == 0 then
            return {}
        end
        local page = get_page(entries[#entries])
        if not page then
            return {}
        end
        return front_divider and { page, front_divider } or { page }
    end)

    local back_card = rect {
        width = theme.panel.back_width,
        -- Keep rear card flush with front card bottom (`CardStack.qml:239`): front top is 32, back top is 16.
        height = front_geo:map(function(geo)
            return (geo and geo.height and geo.height > 0) and (geo.height + 16) or 64
        end),
        radius = theme.panel.back_radius,
        margin = { left = 16, top = 16 },
        align_h = "start",
        align_v = "start",
        visible = depth:map(function(count) return count > 1 end),
        hittable = false,
        clip = "rounded",
        compositor_blur = theme.translucent,
        border_width = 1,
        border_color = theme.panel_border("panelBorder"),
        shadows = theme.back_shadows,
        children = {
            rect {
                width = "fill",
                height = "fill",
                radius = theme.panel.back_radius,
                background = computed({ theme.current }, function(palette)
                    return palette.panelGradient or (palette.translucent and palette.panelSurface or palette.backSurface)
                end),
                effect = theme.dither_for("panelGradient"),
                hittable = false,
            },
            -- Lay out page at full 316px width and scale down to 284px (`CardLayer.qml:84`).
            rect {
                width = theme.panel.width,
                align_h = "start",
                align_v = "start",
                scale = theme.panel.back_width / theme.panel.width,
                origin = { x = 0, y = 0 },
                children = back_children,
            },
        },
    }

    local front_card = rect {
        width = theme.panel.width,
        max_height = opts.max_height,
        radius = theme.panel.radius,
        margin = front_inset:map(function(inset)
            return { top = inset }
        end),
        align_h = "start",
        align_v = "start",
        z = 2,
        clip = "rounded",
        compositor_blur = theme.translucent,
        border_width = 1,
        border_color = theme.panel_border("panelBorder"),
        shadows = theme.front_shadows,
        geometry = front_geo,
        -- Swallow clicks on card padding so they never reach the dismiss scrim underneath.
        on_click = function() end,
        cursor = "default",
        animate = {
            margin = page_anim,
        },
        children = {
            rect {
                width = "fill",
                height = "fill",
                radius = theme.panel.radius,
                background = theme.fill("panelGradient", "panelSurface"),
                effect = front_effect,
                hittable = false,
            },
            rect {
                width = theme.panel.width,
                children = front_children,
            },
        },
    }

    local close_btn = icon_button.close {
        id = opts.id .. "_close",
        z = 10,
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

    return rect {
        id = opts.id,
        width = theme.panel.stack_width,
        visible = util.linger(open, theme.panel.collapse_all_duration),
        opacity = open:map(function(is_open) return is_open and 1 or 0 end),
        scale = open:map(function(is_open) return is_open and 1 or 0.9 end),
        origin = { x = 0, y = 1 },
        animate = {
            opacity = open_anim,
            scale = open_anim,
        },
        children = {
            back_card,
            front_card,
            close_btn,
        },
    }
end
