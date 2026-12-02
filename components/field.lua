-- Pond text and secure input field (`Field.qml`).
local theme = require("config.theme")
local icons = require("config.icons")
local disclosure = require("lib.disclosure")
local util = require("lib.util")

local seq = 0
local function next_name(id)
    if id then
        return "pond_field_" .. id
    end
    seq = seq + 1
    return "pond_field_" .. tostring(seq)
end

---@class PondFieldOpts
---@field id? string
---@field width? Length|Bound Default `"fill"`.
---@field height? number|Bound Default `44` (`PanelStyle.fieldHeight`).
---@field placeholder? string|Bound
---@field initial_text? string|Bound Plain fields only (refused with `secure_submit`).
---@field password? boolean Password styling/masking; requires `secure_submit` (Mantle only masks `secure_submit` fields).
---@field allow_reveal? boolean Show reveal eye on `secure_submit` fields (note: Mantle scrubs typed text when toggling `masked`).
---@field mask_character? string Default `"■"` (Pond's password character).
---@field secure_submit? { capability: string, action: string }|{ capability: string, action: string, name: string }
---@field focus_target? FocusHandle
---@field autofocus? boolean|Bound
---@field disabled? boolean|Bound
---@field max_length? number
---@field escape? "clear"|"blur"|"pass"
---@field highlighted? boolean|Signal<boolean>
---@field error? Signal<string> Error message below the field; empty hides it.
---@field visible? boolean|Bound
---@field accessible_name? string|Bound
---@field on_change? fun(text: string)
---@field on_submit? fun(text: string)
---@field on_cancel? fun(cleared: boolean)
---@field on_key? fun(key: KeyPress): boolean?

---@param opts PondFieldOpts
---@return Node
return function(opts)
    local is_secure = opts.secure_submit ~= nil
    if opts.password and not is_secure then
        error("components.field: password = true requires secure_submit (Mantle only masks secure_submit fields)", 2)
    end

    local key = next_name(opts.id)
    local field_hover = hover(key .. "_hover")
    local field_focused = focused(key .. "_focus")
    local show_eye = is_secure and opts.allow_reveal == true
    local revealed ---@type StateSignal<boolean>?
    if is_secure then
        revealed = disclosure.state(key .. "_revealed", false)
    end
    local highlighted = opts.highlighted or false

    local background = computed({
        theme.current,
        field_hover,
        field_focused,
        highlighted,
    }, function(palette, hovered, is_focused, is_highlighted)
        if hovered or is_highlighted then
            return palette.drawerHover
        end
        return is_focused and palette.fieldFocus or palette.drawerFill
    end)

    local placeholder_color = computed({ theme.current, field_focused }, function(palette, is_focused)
        return theme.with_opacity(palette.text, is_focused and 0.3 or 0.5)
    end)

    local foreground, font_size, letter_spacing, masked_signal
    if revealed then
        foreground = computed({ theme.current, revealed }, function(palette, is_revealed)
            return not is_revealed and palette.accent or palette.text
        end)
        font_size = revealed:map(function(is_revealed)
            return is_revealed and theme.font.md or 12
        end)
        letter_spacing = revealed:map(function(is_revealed)
            return is_revealed and 0 or 2
        end)
        masked_signal = revealed:map(function(is_revealed)
            return not is_revealed
        end)
    else
        foreground = theme.color("text")
        font_size = theme.font.md
        letter_spacing = 0
    end

    -- Filling the full 44px box with inner padding makes every click in the box focus the field
    -- (plain and `secure_submit` alike) while single-line text stays vertically centred.
    local field_node = textfield {
        width = "fill",
        height = "fill",
        padding = { left = 14, right = show_eye and 52 or 14 },
        font = theme.font.body,
        font_size = font_size,
        font_weight = 500,
        letter_spacing = letter_spacing,
        foreground = foreground,
        placeholder = opts.placeholder or "",
        placeholder_color = placeholder_color,
        selection = {
            background = theme.accent_text,
            foreground = theme.color("text"),
        },
        initial_text = not is_secure and opts.initial_text or nil,
        secure_submit = opts.secure_submit,
        mask_character = is_secure and (opts.mask_character or "■") or nil,
        masked = masked_signal,
        focus_target = opts.focus_target,
        autofocus = opts.autofocus,
        disabled = opts.disabled,
        max_length = opts.max_length,
        escape = not is_secure and opts.escape or nil,
        accessible_name = opts.accessible_name or opts.placeholder or "Text field",
        on_change = not is_secure and opts.on_change or nil,
        on_submit = not is_secure and opts.on_submit or nil,
        on_cancel = opts.on_cancel,
        on_key = opts.on_key,
    }

    local box_children = { field_node }
    if show_eye and revealed then
        local eye_hover = hover(key .. "_eye")
        box_children[2] = rect {
            width = 28,
            height = 28,
            radius = 4,
            align_h = "end",
            align_v = "center",
            margin = { right = 8 },
            z = 2,
            hover = eye_hover,
            background = computed({ theme.current, eye_hover }, function(palette, hovered)
                return hovered and palette.controlHover or theme.with_opacity(palette.controlHover, 0)
            end),
            animate = {
                background = { duration = theme.panel.control_duration, easing = "out_cubic" },
            },
            accessible_name = "Toggle password visibility",
            on_click = function()
                revealed:set(not revealed:get())
            end,
            children = {
                image {
                    source = revealed:map(function(is_revealed)
                        return is_revealed and icons.asset.eye_open or icons.asset.eye_closed
                    end),
                    width = 20,
                    height = 20,
                    fit = "contain",
                    align_h = "center",
                    align_v = "center",
                    opacity = eye_hover:map(function(hovered)
                        return hovered and 1 or 0.7
                    end),
                    animate = { opacity = theme.panel.control_duration },
                },
            },
        }
    end

    local box = rect {
        id = opts.id,
        width = opts.width or "fill",
        height = opts.height or theme.panel.field_height,
        radius = theme.panel.row_radius,
        background = background,
        hover = field_hover,
        focused = field_focused,
        animate = {
            background = { duration = theme.panel.control_duration, easing = "out_cubic" },
        },
        children = box_children,
    }

    if not opts.error then
        box.visible = opts.visible
        return box
    end

    local error_shown = util.shown_when(opts.error, function(message)
        return message ~= ""
    end)

    return column {
        width = opts.width or "fill",
        visible = opts.visible,
        spacing = 6,
        children = {
            box,
            text {
                content = opts.error:map(function(message)
                    return message or ""
                end),
                visible = util.linger(error_shown, theme.panel.control_duration),
                opacity = util.choose(error_shown, 1, 0),
                font_size = theme.font.sm,
                font_weight = 500,
                foreground = theme.color("errorText"),
                wrap = "word",
                width = "fill",
                animate = { opacity = theme.panel.control_duration },
            },
        },
    }
end
