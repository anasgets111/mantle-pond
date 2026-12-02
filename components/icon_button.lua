-- Pond 40x40 morphing-radius control button (`IconButton.qml` / `BottomControls.qml`)
-- plus Pond's floating corner close button (`PanelCloseButton.qml`).
local theme = require("config.theme")
local icons = require("config.icons")

local seq = 0
local function next_hover(prefix, id)
    seq = seq + 1
    return hover(prefix .. (id or tostring(seq)))
end

---@class PondIconButtonOpts
---@field id? string
---@field icon? string|Bound Absolute SVG path (drawn via `image` or `icon` when `symbolic = true`).
---@field symbolic? boolean Draw via `icon` with `foreground` tinting (needs `-symbolic.svg`).
---@field glyph? string|Bound Fallback Nerd Font glyph drawn via `text` when `icon` is omitted.
---@field foreground? Color|Bound Tint colour for `symbolic` or `glyph`.
---@field width? Length|Bound Default `40`.
---@field height? Length|Bound Default `40`.
---@field icon_size? number Default `14`.
---@field icon_width? number
---@field icon_height? number
---@field radius? number|Corners|Bound Default `12`.
---@field selected? boolean|Signal<boolean>
---@field resting_opacity? number|Signal<number> Glyph opacity at rest (default `0.6`).
---@field background? Color|Bound Override computed hover/selected background.
---@field border_width? number|Bound
---@field border_color? Color|Bound
---@field margin? number|Edges|Bound
---@field align_h? Align|Bound
---@field align_v? Align|Bound
---@field z? number|Bound
---@field visible? boolean|Bound
---@field opacity? number|Bound
---@field rotate? number|Bound
---@field hover? Signal<boolean>
---@field on_hover? fun(hovered: boolean)
---@field on_click? fun(rect: Rect, button: "left"|"right"|"middle"|"back"|"forward", pointer: { x: number, y: number }, modifiers: Modifiers)
---@field accessible_name? string|Bound
---@field animate? RectAnimations|Bound

local M = {}

---@param opts PondIconButtonOpts
---@return Node
local function build(opts)
    local btn_hover = opts.hover or next_hover("pond_icon_btn_", opts.id)
    local selected = opts.selected or false
    local resting = opts.resting_opacity ~= nil and opts.resting_opacity or 0.6

    local background = opts.background or computed({
        theme.current,
        selected,
        btn_hover,
    }, function(palette, is_selected, is_hovered)
        if is_selected then
            return palette.sidebarButtonSelected
        end
        return is_hovered and palette.sidebarButtonHover or palette.sidebarButtonRest
    end)

    local glyph_opacity = computed({ btn_hover, resting }, function(is_hovered, rest)
        return is_hovered and 1 or (rest or 0.6)
    end)

    local icon_w = opts.icon_width or opts.icon_size or 14
    local icon_h = opts.icon_height or opts.icon_size or 14
    local glyph_node
    if opts.icon and opts.symbolic then
        glyph_node = icon {
            name = opts.icon,
            size = math.max(icon_w, icon_h),
            foreground = opts.foreground or theme.color("text"),
            align_h = "center",
            align_v = "center",
            opacity = glyph_opacity,
            rotate = opts.rotate,
            animate = { opacity = { duration = theme.sidebar.hover_duration, easing = "out_cubic" } },
        }
    elseif opts.icon then
        glyph_node = image {
            source = opts.icon,
            width = icon_w,
            height = icon_h,
            fit = "contain",
            align_h = "center",
            align_v = "center",
            opacity = glyph_opacity,
            rotate = opts.rotate,
            animate = { opacity = { duration = theme.sidebar.hover_duration, easing = "out_cubic" } },
        }
    else
        glyph_node = text {
            content = opts.glyph or "",
            font_size = opts.icon_size or 14,
            foreground = opts.foreground or theme.color("text"),
            align_h = "center",
            align_v = "center",
            opacity = glyph_opacity,
            rotate = opts.rotate,
            animate = { opacity = { duration = theme.sidebar.hover_duration, easing = "out_cubic" } },
        }
    end

    ---@type table<string, any>
    local animate = {
        background = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
        radius = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
    }
    local extra_animate = opts.animate
    if type(extra_animate) == "table" then
        for key, value in pairs(extra_animate) do
            animate[key] = value
        end
    end

    return rect {
        id = opts.id,
        width = opts.width or theme.workspace.control_size,
        height = opts.height or theme.workspace.control_size,
        radius = opts.radius or theme.panel.close_radius,
        margin = opts.margin,
        align_h = opts.align_h,
        align_v = opts.align_v,
        z = opts.z,
        visible = opts.visible,
        opacity = opts.opacity,
        background = background,
        border_width = opts.border_width,
        border_color = opts.border_color,
        hover = btn_hover,
        on_hover = opts.on_hover,
        on_click = opts.on_click,
        accessible_name = opts.accessible_name,
        animate = opts.animate and type(opts.animate) ~= "table" and opts.animate or animate,
        children = { glyph_node },
    }
end

---@class PondCloseButtonOpts
---@field id? string
---@field accessible_name? string|Bound
---@field margin? number|Edges|Bound
---@field align_h? Align|Bound
---@field align_v? Align|Bound
---@field z? number|Bound
---@field visible? boolean|Bound
---@field animate? RectAnimations|Bound
---@field on_click fun()

-- Floating 40x40 corner close button (`PanelCloseButton.qml`), shared by CardStack and Modal.
---@param opts PondCloseButtonOpts
---@return Node
function M.close(opts)
    local close_hover = next_hover("pond_close_", opts.id)

    local background = computed({ theme.current, close_hover }, function(palette, hovered)
        return hovered and palette.closeHover or palette.closeFill
    end)

    local rest_border = theme.panel_border("closeBorder")
    local border_color = computed({ theme.current, close_hover, rest_border }, function(palette, hovered, rest)
        return hovered and palette.closeHoverBorder or rest
    end)

    local glyph_color = computed({ theme.current, close_hover }, function(palette, hovered)
        return (palette.translucent and hovered) and palette.closeHoverGlyph or palette.closeGlyph
    end)

    ---@type table<string, any>
    local animate = {
        background = { duration = theme.panel.control_duration, easing = "out_cubic" },
    }
    local extra_animate = opts.animate
    if type(extra_animate) == "table" then
        for key, value in pairs(extra_animate) do
            animate[key] = value
        end
    end

    return rect {
        id = opts.id,
        width = theme.panel.close_size,
        height = theme.panel.close_size,
        radius = theme.panel.close_radius,
        margin = opts.margin,
        align_h = opts.align_h,
        align_v = opts.align_v,
        z = opts.z,
        visible = opts.visible,
        background = background,
        border_width = 1,
        border_color = border_color,
        hover = close_hover,
        accessible_name = opts.accessible_name or "Close",
        on_click = function()
            opts.on_click()
        end,
        animate = opts.animate and type(opts.animate) ~= "table" and opts.animate or animate,
        children = {
            icon {
                name = icons.asset.wifi_close,
                size = 20,
                foreground = glyph_color,
                align_h = "center",
                align_v = "center",
            },
        },
    }
end

return setmetatable(M, {
    __call = function(_, opts)
        return build(opts)
    end,
})
