-- Pond translucent/classic sidebar card (`Card.qml`): compositor blur + hairline outline + hover fill.
local theme = require("config.theme")

local seq = 0
local function next_hover(id)
    seq = seq + 1
    return hover("pond_card_" .. (id or tostring(seq)))
end

---@class PondCardOpts
---@field id? string
---@field width? Length|Bound
---@field height? Length|Bound
---@field min_width? number|Bound
---@field min_height? number|Bound
---@field max_width? number|Bound
---@field max_height? number|Bound
---@field padding? number|Edges|Bound
---@field margin? number|Edges|Bound
---@field align_h? Align|Bound
---@field align_v? Align|Bound
---@field radius? number|Corners|Bound
---@field clip? "box"|"rounded"|"none"|Bound
---@field shadows? ShadowLayer[]|Bound
---@field classic_color? Color|Bound Override opaque fill for `unthemed` (default `sidebarBackground`).
---@field hoverable? boolean|Bound Default `true`.
---@field hover? Signal<boolean>
---@field tinted? Signal<boolean> Hover fill while true, in place of the card's own hover (a layer above it, a drag).
---@field on_hover? fun(hovered: boolean)
---@field on_click? fun(rect: Rect, button: "left"|"right"|"middle"|"back"|"forward", pointer: { x: number, y: number }, modifiers: Modifiers)
---@field accessible_name? string|Bound
---@field geometry? Signal<Rect>
---@field visible? boolean|Bound
---@field opacity? number|Bound
---@field animate? RectAnimations|Bound
---@field children? Node[]|Bound
---@field child? Node

---@param opts PondCardOpts
---@return Node
return function(opts)
    local hoverable = opts.hoverable == nil and true or opts.hoverable
    local card_hover = opts.hover or ((hoverable ~= false or opts.on_hover) and next_hover(opts.id) or nil)
    local classic_fill = opts.classic_color or theme.color("sidebarBackground")

    local background = computed({
        theme.current,
        opts.tinted or card_hover or false,
        hoverable,
        classic_fill,
    }, function(palette, hovered, can_hover, classic)
        if palette.translucent then
            return (can_hover and hovered) and palette.sidebarCardHoverFill or palette.sidebarCardFill
        end
        return classic
    end)

    local border_width = theme.translucent:map(function(translucent)
        return translucent and theme.sidebar.stroke_width or 0
    end)

    ---@type table<string, any>
    local animate = {
        background = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
    }
    local extra_animate = opts.animate
    if type(extra_animate) == "table" then
        for key, value in pairs(extra_animate) do
            animate[key] = value
        end
    end

    return rect {
        id = opts.id,
        width = opts.width,
        height = opts.height,
        min_width = opts.min_width,
        min_height = opts.min_height,
        max_width = opts.max_width,
        max_height = opts.max_height,
        padding = opts.padding,
        margin = opts.margin,
        align_h = opts.align_h,
        align_v = opts.align_v,
        radius = opts.radius or theme.sidebar.card_radius,
        clip = opts.clip or "rounded",
        shadows = opts.shadows,
        compositor_blur = theme.translucent,
        background = background,
        border_width = border_width,
        border_color = theme.color("sidebarCardOutline"),
        hover = card_hover,
        on_hover = opts.on_hover,
        on_click = opts.on_click,
        accessible_name = opts.accessible_name,
        geometry = opts.geometry,
        visible = opts.visible,
        opacity = opts.opacity,
        animate = opts.animate and type(opts.animate) ~= "table" and opts.animate or animate,
        children = opts.children or (opts.child and { opts.child } or nil),
    }
end
