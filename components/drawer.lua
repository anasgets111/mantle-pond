-- Pond drawer chrome shared by the Wi-Fi, Audio and Bluetooth drawers: `PanelBackground` title,
-- `DetailLine`, `ActionButton`, `DeviceList` (footer row inside a fixed list + `ScrollShade`) and
-- the full-screen panel holding the scrim and `CardStack`.
local theme = require("config.theme")
local util = require("lib.util")
local displays = require("lib.displays")
local ui_state = require("lib.ui_state")
local card_stack = require("components.card_stack")
local scrim = require("components.scrim")

local M = {}

local fade = { duration = theme.panel.control_duration, easing = "out_cubic" }

function M.divider()
    return rect {
        width = theme.panel.field_width,
        height = 1,
        margin = { left = 20 },
        background = theme.color("outline"),
    }
end

---@param content string|Bound
---@param width? Length
function M.title(content, width)
    return text {
        content = content,
        width = width,
        elide = "end",
        font = theme.font.title,
        font_size = theme.font.heading,
        font_weight = 400,
        foreground = theme.color("text"),
        align_v = "center",
    }
end

-- The title row above every page's divider, centred on y 33.5 (`DeviceList.qml:29-38`); `right`
-- leaves room for the close button, `height` 64 drops the divider to Pond's 63.5 (`wifi/Join.qml:6`).
---@param children Node[]
---@param right? number
---@param height? number Default `60`.
function M.header(children, right, height)
    return row {
        width = "fill",
        height = height or 60,
        padding = { left = 20, right = right or 20, top = 7, bottom = (height or 60) - 60 },
        spacing = 8,
        align_v = "center",
        children = children,
    }
end

---@param content string|Bound
---@param opts? { size?: number, weight?: number, font?: string, color?: Color|Bound, opacity?: number, align?: "start"|"center"|"end", visible?: boolean|Bound }
function M.paragraph(content, opts)
    opts = opts or {}
    return text {
        width = "fill",
        content = content,
        wrap = "word",
        font = opts.font or theme.font.body,
        font_size = opts.size or theme.font.md,
        font_weight = opts.weight,
        foreground = opts.color or theme.color("text"),
        opacity = opts.opacity,
        text_align = opts.align,
        visible = opts.visible,
    }
end

function M.detail_line(label, value)
    return column {
        width = theme.panel.field_width,
        spacing = 2,
        children = {
            text {
                content = label,
                font = theme.font.body,
                font_size = theme.font.label,
                font_weight = 500,
                foreground = theme.color("text"),
            },
            text {
                content = value,
                width = "fill",
                elide = "end",
                font = theme.font.body,
                font_size = theme.font.md,
                font_weight = 400,
                foreground = theme.color("text"),
                opacity = 0.7,
            },
        },
    }
end

---@param id string Unique per caller (hover key).
---@param label string|Bound
---@param enabled boolean|Signal<boolean>
---@param on_click fun()
function M.action_button(id, label, enabled, on_click)
    local btn_hover = hover("pond_drawer_act_" .. id)
    return rect {
        width = "fill",
        height = 40,
        radius = 10,
        hover = btn_hover,
        opacity = util.lift(enabled, function(en) return en and 1 or 0.4 end),
        cursor = util.lift(enabled, function(en) return en and "pointer" or "default" end),
        background = computed({ theme.current, btn_hover, enabled }, function(palette, hovered, en)
            return (hovered and en) and palette.drawerHover or palette.drawerFill
        end),
        animate = { background = fade },
        accessible_name = label,
        on_click = function()
            local on = enabled
            if type(on) ~= "boolean" then
                on = on:get()
            end
            if on then
                on_click()
            end
        end,
        children = {
            text {
                content = label,
                font = theme.font.body,
                font_size = theme.font.md,
                font_weight = 500,
                foreground = theme.color("text"),
                opacity = 0.8,
                align_h = "center",
                align_v = "center",
            },
        },
    }
end

-- A `DeviceList` footer row such as "Add a network" (`wifi/Networks.qml:36-79`).
---@param id string
---@param source string Icon path.
---@param label string
---@param on_click fun()
function M.footer_row(id, source, label, on_click)
    local row_hover = hover("pond_drawer_footer_" .. id)
    return row {
        width = theme.panel.row_width,
        height = theme.panel.row_height,
        radius = theme.panel.row_radius,
        padding = { left = 12, right = 12 },
        spacing = 12,
        hover = row_hover,
        background = computed({ theme.current, row_hover }, function(palette, hovered)
            return hovered and palette.drawerRowHover or theme.transparent
        end),
        animate = { background = fade },
        accessible_name = label,
        on_click = on_click,
        children = {
            image { source = source, width = 20, height = 20, fit = "contain", opacity = 0.5, align_v = "center" },
            text {
                content = label,
                font = theme.font.body,
                font_size = theme.font.label,
                font_weight = 500,
                foreground = theme.color("text"),
                opacity = 0.5,
                align_v = "center",
            },
        },
    }
end

---@class PondDeviceListOpts
---@field id string
---@field header Node[] Title row children.
---@field items Signal<table[]> Rows keyed by `key`; `each` builds them.
---@field each fun(item: table): Node
---@field footer fun(): Node Last list item (`ListView.InlineFooter`).
---@field empty_text string|Bound Shown under the footer when `items` is empty.
---@field viewport number Page height (`DeviceList.viewportHeight`).
---@field bottom? number `listBottomPadding`, default `0`.
---@field message? Signal<string> Error line below the page.

-- `DeviceList.qml`: header, divider, then a fixed-height list from y = 64 whose last item is the footer.
---@param opts PondDeviceListOpts
function M.device_list(opts)
    local LIST_TOP = 64
    local scroller = scroll(opts.id .. "_scroll")
    local items = opts.items:map(function(rows)
        local out = {}
        for i, item in ipairs(rows) do
            out[i] = item
        end
        out[#out + 1] = { key = "footer", footer = true }
        if #rows == 0 then
            out[#out + 1] = { key = "empty", empty = true }
        end
        return out
    end)
    local body = {
        list {
            width = theme.panel.row_width,
            height = opts.viewport - LIST_TOP - (opts.bottom or 0),
            scroll = scroller,
            items = items,
            key = function(item) return item.key end,
            each = function(item)
                if item.footer then
                    return opts.footer()
                elseif item.empty then
                    return text {
                        content = opts.empty_text,
                        width = theme.panel.field_width,
                        margin = { left = 12, top = 8 },
                        wrap = "word",
                        font = theme.font.body,
                        font_size = theme.font.md,
                        foreground = theme.color("text"),
                        opacity = 0.5,
                    }
                end
                return opts.each(item)
            end,
        },
    }
    if opts.message then
        body[2] = text {
            content = opts.message,
            visible = opts.message:map(function(msg) return msg ~= "" end),
            width = theme.panel.field_width,
            margin = { left = 12, top = 6, bottom = 6 },
            wrap = "word",
            font = theme.font.body,
            font_size = theme.font.sm,
            foreground = theme.color("errorText"),
        }
    end
    return rect {
        width = theme.panel.width,
        children = {
            column {
                width = "fill",
                children = {
                    M.header(opts.header),
                    M.divider(),
                    column {
                        width = "fill",
                        padding = { left = 8, top = LIST_TOP - 61, bottom = opts.bottom },
                        children = body,
                    },
                },
            },
            rect {
                width = "fill",
                height = 16,
                margin = { top = LIST_TOP - 4 },
                align_v = "start",
                hittable = false,
                background = theme.scroll_shade,
                opacity = scroller:map(function(offset) return offset > 0.5 and 1 or 0 end),
                animate = { opacity = fade },
            },
        },
    }
end

---@class PondDrawerSurfaceOpts
---@field kind string
---@field open Signal<boolean>
---@field stack Signal<DrawerEntry[]>
---@field pages table<string, fun(entry: DrawerEntry): Node>
---@field on_pop? fun() Escape and the close button; default pops one page.
---@field keyboard? "none"|"on_demand"|"exclusive"|Bound Default `"on_demand"`.

-- Full-screen click-away panel holding one drawer's card stack above the bottom controls, on the
-- focused output's sidebar (`Sidebar.qml`), one panel per output (`lib/displays.lua`).
---@param opts PondDrawerSurfaceOpts
function M.surface(opts)
    local on_pop = opts.on_pop or ui_state.pop_drawer_page
    local stack = rect {
        align_h = "start",
        align_v = "end",
        margin = { left = theme.sidebar.card_gap, bottom = theme.sidebar.outer_margin },
        children = {
            card_stack {
                id = "pond_" .. opts.kind .. "_stack",
                open = opts.open,
                stack = opts.stack,
                on_pop = on_pop,
                pages = opts.pages,
            },
        },
    }
    local id = "pond_" .. opts.kind .. "_drawer"
    local shown = util.linger(opts.open, theme.panel.collapse_all_duration)
    return displays.each_output(function(name)
        return panel {
            id = name and id .. "_" .. name or id,
            namespace = "mantle-pond-" .. opts.kind .. "-drawer",
            layer = "top",
            output = name or "active",
            anchor = { top = true, bottom = true, left = true, right = true },
            exclusive_zone = false,
            -- Back over the sidebar's `window_gap`, so cards keep Pond's x.
            margin = { left = -theme.sidebar.window_gap },
            width = "fill",
            height = "fill",
            visible = displays.on_target(name, shown),
            keyboard_interactivity = opts.keyboard or "on_demand",
            on_escape = on_pop,
            child = rect {
                width = "fill",
                height = "fill",
                children = {
                    scrim { showing = opts.open, transparent = true, on_dismiss = ui_state.close_drawer },
                    stack,
                },
            },
        }
    end)
end

return M
