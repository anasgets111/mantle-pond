-- Pond select field (`wifi/SelectField.qml`) and option menu (`wifi/SecurityMenu.qml` / `settings/Dropdown.qml`).
local theme = require("config.theme")
local icons = require("config.icons")
local disclosure = require("lib.disclosure")
local scrim = require("components.scrim")
local util = require("lib.util")

local seq = 0
local function next_id(id)
    if id then
        return "pond_dropdown_" .. id
    end
    seq = seq + 1
    return "pond_dropdown_" .. tostring(seq)
end

---@class PondDropdownOption
---@field value? string
---@field label? string
---@field disabled? boolean
---@field checked? boolean
---@field submenu? boolean
---@field separator? boolean

---@class PondDropdownTriggerOpts
---@field id? string
---@field label string|Signal<string>
---@field width? Length|Bound Default `"fill"`.
---@field height? number Default `44`.
---@field open? Signal<boolean> Rotates chevron when open.
---@field accessible_name? string
---@field on_click fun(rect: Rect)

---@class PondDropdownMenuOpts
---@field id? string
---@field options PondDropdownOption[]|Signal<PondDropdownOption[]>
---@field current_value string|Signal<string>
---@field open Signal<boolean>
---@field width? Length|Bound Default `276`.
---@field max_height? number Default `272`.
---@field margin? number|Edges|Bound
---@field align_h? Align|Bound
---@field align_v? Align|Bound
---@field z? number|Bound
---@field accessible_name? string
---@field focus_target? FocusHandle
---@field autofocus? boolean
---@field on_select fun(option: PondDropdownOption)
---@field on_dismiss? fun()

---@class PondDropdownOverlayOpts: PondDropdownMenuOpts
---@field anchor_rect? Signal<Rect> Positions the menu below the trigger when `margin` is omitted.

---@class PondDropdownPopupOpts: PondDropdownMenuOpts
---@field parent string Parent surface id for `popup`.
---@field anchor_rect Signal<Rect>
---@field anchor? PopupAnchor
---@field gravity? PopupAnchor
---@field offset? { x?: number, y?: number }
---@field constraint_adjustment? ("slide_x"|"slide_y"|"flip_x"|"flip_y"|"resize_x"|"resize_y")[]
---@field grab? boolean

---@class PondDropdownOpts
---@field id? string
---@field parent? string When set, hosts the menu in a Wayland `popup` surface; else an in-surface `overlay` node.
---@field options PondDropdownOption[]|Signal<PondDropdownOption[]>
---@field value string|Signal<string>
---@field open? StateSignal<boolean> Optional external open state; defaults to a deduplicated `disclosure.state`.
---@field placeholder? string
---@field width? Length|Bound Default `"fill"`.
---@field menu_width? Length|Bound Default `276`.
---@field max_height? number Default `272`.
---@field accessible_name? string
---@field grab? boolean
---@field on_select fun(option: PondDropdownOption)

---@class PondDropdown
---@field trigger Node
---@field overlay? Node
---@field popup? Surface
---@field open StateSignal<boolean>

local M = {}

---@param opts PondDropdownTriggerOpts
---@return Node
function M.trigger(opts)
    local key = next_id(opts.id)
    local trig_hover = hover(key .. "_trig")

    return row {
        id = opts.id,
        width = opts.width or "fill",
        height = opts.height or theme.panel.field_height,
        radius = theme.panel.row_radius,
        padding = { left = 14, right = 14 },
        spacing = 8,
        hover = trig_hover,
        background = computed({ theme.current, trig_hover }, function(palette, hovered)
            return hovered and palette.drawerHover or palette.selectFill
        end),
        animate = {
            background = { duration = theme.panel.control_duration, easing = "out_cubic" },
        },
        accessible_name = opts.accessible_name or "Select option",
        on_click = function(box)
            opts.on_click(box)
        end,
        children = {
            text {
                content = opts.label,
                width = "fill",
                align_v = "center",
                elide = "end",
                font = theme.font.body,
                font_size = theme.font.md,
                font_weight = 500,
                foreground = theme.color("text"),
            },
            image {
                source = icons.asset.wifi_chevron,
                width = 16,
                height = 16,
                fit = "contain",
                align_v = "center",
                rotate = opts.open and opts.open:map(function(is_open)
                    return is_open and 180 or 0
                end) or 0,
                animate = { rotate = { duration = theme.panel.control_duration, easing = "out_cubic" } },
            },
        },
    }
end

---@param opts PondDropdownMenuOpts
---@return Node
function M.menu(opts)
    local key = next_id(opts.id)
    local menu_scroll = scroll(key .. "_scroll")
    local open = opts.open
    local current = opts.current_value
    local fade_anim = { duration = 100, easing = "out_cubic" }

    -- Attach unique per-item keys so multiple separators never collide in `list.key`.
    local keyed_options = util.lift(opts.options, function(options)
        local out = {}
        for i, option in ipairs(options or {}) do
            local item_key = option.separator and ("sep_" .. tostring(i))
                or (option.value ~= nil and tostring(option.value) or ("opt_" .. tostring(i)))
            out[i] = { key = item_key, option = option }
        end
        return out
    end)

    return rect {
        id = opts.id,
        width = opts.width or theme.panel.field_width,
        max_height = opts.max_height or 272,
        margin = opts.margin,
        align_h = opts.align_h,
        align_v = opts.align_v,
        z = opts.z,
        radius = theme.panel.radius,
        padding = 8,
        background = theme.color("menuSurface"),
        -- ponytail: 1px logical border instead of Pond's 0.5px hairline (stays crisp at 1x DPI;
        -- upgrade to 0.5 if HiDPI-only hairline fidelity is wanted).
        border_width = 1,
        border_color = theme.color("menuBorder"),
        shadows = theme.control_shadows,
        visible = util.linger(open, 100),
        hittable = open,
        opacity = open:map(function(is_open) return is_open and 1 or 0 end),
        scale = open:map(function(is_open) return is_open and 1 or 0.96 end),
        origin = { x = 0.5, y = 0 },
        accessible_name = opts.accessible_name or "Options",
        focus_target = opts.focus_target,
        autofocus = opts.autofocus ~= false,
        focus_ring = false,
        cursor = "default",
        -- Swallow clicks on menu padding so they never reach a dismiss scrim underneath.
        on_click = function() end,
        animate = {
            opacity = fade_anim,
            scale = fade_anim,
        },
        on_key = function(press)
            if press.name == "Escape" and opts.on_dismiss then
                opts.on_dismiss()
                return true
            end
            return false
        end,
        children = {
            list {
                width = "fill",
                max_height = (opts.max_height or 272) - 16,
                scroll = menu_scroll,
                items = keyed_options,
                key = function(entry)
                    return entry.key
                end,
                each = function(entry)
                    local option = entry.option
                    if option.separator then
                        return rect {
                            width = "fill",
                            height = 9,
                            children = {
                                rect {
                                    width = "fill",
                                    height = 1,
                                    margin = { left = 12, right = 12 },
                                    align_v = "center",
                                    background = theme.color("sidebarDivider"),
                                },
                            },
                        }
                    end

                    local row_hover = hover(key .. "_opt_" .. entry.key)
                    local row_bg = computed({ theme.current, row_hover, current }, function(palette, hovered, selected)
                        if not option.disabled and (hovered or tostring(selected) == tostring(option.value)) then
                            return palette.menuRowHover
                        end
                        return theme.transparent
                    end)

                    local row_children = {
                        text {
                            content = option.label or "",
                            width = "fill",
                            align_v = "center",
                            elide = "end",
                            font = theme.font.body,
                            font_size = theme.font.md,
                            font_weight = 500,
                            foreground = theme.color("text"),
                            opacity = option.disabled and 0.3 or 1,
                        },
                    }
                    if option.submenu or option.checked then
                        row_children[2] = image {
                            source = option.submenu and icons.asset.appearance_chevron or icons.asset.install_check,
                            width = 16,
                            height = 16,
                            fit = "contain",
                            align_v = "center",
                            rotate = option.submenu and -90 or 0,
                        }
                    end

                    return row {
                        width = "fill",
                        height = 40,
                        radius = theme.panel.row_radius,
                        padding = { left = 12, right = 12 },
                        spacing = 8,
                        hover = row_hover,
                        background = row_bg,
                        cursor = option.disabled and "default" or "pointer",
                        accessible_name = option.label or entry.key,
                        on_click = function()
                            if not option.disabled then
                                opts.on_select(option)
                            end
                        end,
                        children = row_children,
                    }
                end,
            },
        },
    }
end

--- In-surface overlay host: transparent click-outside dismiss scrim + floating menu (no sibling reflow).
---@param opts PondDropdownOverlayOpts
---@return Node
function M.overlay(opts)
    local open = opts.open
    local margin = opts.margin or (opts.anchor_rect and opts.anchor_rect:map(function(box)
        return { left = box.x or 0, top = (box.y or 0) + (box.height or 0) + 6 }
    end) or nil)

    return rect {
        width = "fill",
        height = "fill",
        z = opts.z or 20,
        visible = util.linger(open, 100),
        hittable = open,
        children = {
            scrim {
                showing = open,
                transparent = true,
                on_dismiss = opts.on_dismiss,
            },
            M.menu {
                id = opts.id,
                options = opts.options,
                current_value = opts.current_value,
                open = open,
                width = opts.width,
                max_height = opts.max_height,
                margin = margin,
                align_h = opts.align_h or "start",
                align_v = opts.align_v or "start",
                z = 2,
                accessible_name = opts.accessible_name,
                focus_target = opts.focus_target,
                autofocus = opts.autofocus,
                on_select = opts.on_select,
                on_dismiss = opts.on_dismiss,
            },
        },
    }
end

--- Wayland `xdg_popup` host with compositor grab dismiss and native Escape handling.
---@param opts PondDropdownPopupOpts
---@return Surface
function M.popup(opts)
    local key = next_id(opts.id)
    local open = opts.open

    return popup {
        id = key .. "_popup",
        parent = opts.parent,
        anchor_rect = opts.anchor_rect,
        anchor = opts.anchor or "bottom_left",
        gravity = opts.gravity or "bottom_right",
        offset = {
            x = opts.offset and opts.offset.x or 0,
            y = opts.offset and opts.offset.y or 6,
        },
        constraint_adjustment = opts.constraint_adjustment or { "flip_y", "slide_x" },
        grab = opts.grab ~= false,
        visible = util.linger(open, 100),
        on_dismiss = opts.on_dismiss,
        on_escape = opts.on_dismiss,
        child = M.menu {
            id = opts.id,
            options = opts.options,
            current_value = opts.current_value,
            open = open,
            width = opts.width,
            max_height = opts.max_height,
            accessible_name = opts.accessible_name,
            focus_target = opts.focus_target,
            autofocus = opts.autofocus,
            on_select = opts.on_select,
            on_dismiss = opts.on_dismiss,
        },
    }
end

---@param opts PondDropdownOpts
---@return PondDropdown
local function build(opts)
    local key = next_id(opts.id)
    local open = opts.open or disclosure.state(key .. "_open", false)
    local anchor_rect = state(key .. "_anchor", { x = 0, y = 0, width = 1, height = 1 })
    local menu_focus = focus_target(key .. "_menu_focus")

    local label = computed({ opts.options, opts.value }, function(options, selected)
        for _, opt in ipairs(options or {}) do
            if not opt.separator and tostring(opt.value) == tostring(selected) then
                return opt.label or ""
            end
        end
        return opts.placeholder or tostring(selected or "")
    end)

    local function dismiss()
        open:set(false)
    end

    local function select_option(option)
        open:set(false)
        opts.on_select(option)
    end

    local trigger = M.trigger {
        id = key .. "_trigger",
        label = label,
        width = opts.width or "fill",
        open = open,
        accessible_name = opts.accessible_name,
        on_click = function(box)
            anchor_rect:set(box)
            local opening = not open:get()
            open:set(opening)
            if opening then
                menu_focus:request()
            end
        end,
    }

    if opts.parent then
        return {
            trigger = trigger,
            popup = M.popup {
                id = key .. "_menu",
                parent = opts.parent,
                anchor_rect = anchor_rect,
                options = opts.options,
                current_value = opts.value,
                open = open,
                width = opts.menu_width or theme.panel.field_width,
                max_height = opts.max_height,
                accessible_name = opts.accessible_name,
                focus_target = menu_focus,
                grab = opts.grab,
                on_select = select_option,
                on_dismiss = dismiss,
            },
            open = open,
        }
    end

    return {
        trigger = trigger,
        overlay = M.overlay {
            id = key .. "_menu",
            anchor_rect = anchor_rect,
            options = opts.options,
            current_value = opts.value,
            open = open,
            width = opts.menu_width or theme.panel.field_width,
            max_height = opts.max_height,
            accessible_name = opts.accessible_name,
            focus_target = menu_focus,
            on_select = select_option,
            on_dismiss = dismiss,
        },
        open = open,
    }
end

return setmetatable(M, {
    __call = function(_, opts)
        return build(opts)
    end,
})
