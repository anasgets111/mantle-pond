-- Pond 580px centered modal (`settings/Modal.qml`): radius 32, serif title, floating corner close X.
local theme = require("config.theme")
local ui_state = require("lib.ui_state")
local icon_button = require("components.icon_button")
local util = require("lib.util")

---@class PondModalCardOpts
---@field id? string
---@field title? string|Bound Serif masthead title (omit for search modals with their own header).
---@field width? number Default `580`.
---@field max_height? number Default `820`.
---@field radius? number Default `32`.
---@field show_outline? boolean Default `true`.
---@field show_close? boolean Default `true`.
---@field shadow? boolean Default `true`; settings pages have none (`Modal.qml`).
---@field body_top? number Title header height. Default `theme.modal.body_top`.
---@field close_label? string Default `"Close"`.
---@field on_close? fun()
---@field body Node|Node[] Modal body placed below the title header (or full card when `title` is omitted).

---@class PondModalOpts: PondModalCardOpts
---@field kind string Value of `ui_state.active_modal` that shows this modal.
---@field showing? Signal<boolean> Override visibility signal (default `ui_state.modal_showing(kind)`).
---@field card? Node Pre-built custom card instead of building the standard Pond modal card.
---@field reset_on_close? ScrollSignal[] Scrolls returned to top when closed.
---@field overlay? Node Full-screen layer beside the centred card (the settings tray strip).

---@class PondModal
---@field kind string
---@field showing Signal<boolean>
---@field on_escape? fun() Escape with no field taking it; the host closes the modal without it.
---@field node Node
---@field reset_on_close ScrollSignal[]

local M = {}

---@param opts PondModalCardOpts
---@return Node
function M.card(opts)
    local width = opts.width or theme.modal.width
    local radius = opts.radius or theme.modal.radius
    local show_outline = opts.show_outline ~= false
    local show_close = opts.show_close ~= false and opts.on_close ~= nil

    local content_children = {}
    if opts.title then
        content_children[#content_children + 1] = rect {
            width = "fill",
            height = opts.body_top or theme.modal.body_top,
            padding = {
                left = theme.modal.title_x,
                top = theme.modal.title_y,
                right = 60,
            },
            children = {
                text {
                    content = opts.title,
                    font = theme.font.title,
                    font_size = theme.modal.title_size,
                    letter_spacing = theme.modal.title_letter_spacing,
                    foreground = theme.color("text"),
                },
            },
        }
    end
    if type(opts.body) == "table" and opts.body[1] ~= nil then
        for _, child in ipairs(opts.body) do
            content_children[#content_children + 1] = child
        end
    elseif opts.body then
        content_children[#content_children + 1] = opts.body
    end

    local surface = rect {
        id = opts.id,
        width = width,
        max_height = opts.max_height or 820,
        radius = radius,
        clip = "rounded",
        compositor_blur = theme.translucent,
        border_width = show_outline and theme.translucent:map(function(t) return t and 1 or 0 end) or 0,
        border_color = show_outline and theme.panel_border("modalBorder") or nil,
        shadows = opts.shadow ~= false and theme.front_shadows or nil,
        -- Swallow clicks on card padding so they do not bubble to the outside-dismiss scrim.
        on_click = function() end,
        cursor = "default",
        children = {
            -- Background-only rect so `dither.frag` never runs over text or child controls.
            rect {
                width = "fill",
                height = "fill",
                radius = radius,
                background = theme.fill("modalGradient", "modalSurface"),
                effect = theme.dither_for("modalGradient"),
                hittable = false,
            },
            column {
                width = "fill",
                children = content_children,
            },
        },
    }

    if not show_close then
        return surface
    end

    -- Symmetric wrapper margins keep the modal card dead-centre while giving the floating 40x40
    -- close button room to hang 20px right / 13px above the card (`x: width - 20; y: -13`).
    local top_pad = math.max(0, -theme.modal.close_y)
    return rect {
        width = width + 40,
        children = {
            rect {
                margin = { top = top_pad, bottom = top_pad, left = 20, right = 20 },
                children = { surface },
            },
            icon_button.close {
                id = (opts.id or "modal") .. "_close",
                accessible_name = opts.close_label or "Close",
                align_h = "end",
                align_v = "start",
                z = 5,
                on_click = opts.on_close,
            },
        },
    }
end

---@param opts PondModalOpts
---@return PondModal
local function build(opts)
    local showing = opts.showing or ui_state.modal_showing(opts.kind)
    local on_close = opts.on_close or function()
        ui_state.close_modal(opts.kind)
    end
    local card_node = opts.card or M.card {
        id = opts.id or opts.kind,
        title = opts.title,
        width = opts.width,
        max_height = opts.max_height,
        radius = opts.radius,
        show_outline = opts.show_outline,
        show_close = opts.show_close,
        close_label = opts.close_label,
        on_close = on_close,
        body = opts.body,
    }

    local motion = { duration = theme.modal.close_duration, easing = "out_cubic" }

    return {
        kind = opts.kind,
        showing = showing,
        node = rect {
            id = opts.kind,
            width = "fill",
            height = "fill",
            visible = util.linger(showing, theme.modal.close_duration),
            opacity = showing:map(function(on) return on and 1 or 0 end),
            scale = showing:map(function(on) return on and 1 or 0.96 end),
            animate = {
                opacity = motion,
                scale = motion,
            },
            children = {
                rect {
                    align_h = "center",
                    align_v = "center",
                    children = { card_node },
                },
                opts.overlay,
            },
        },
        reset_on_close = opts.reset_on_close or {},
    }
end

return setmetatable(M, {
    __call = function(_, opts)
        return build(opts)
    end,
})
