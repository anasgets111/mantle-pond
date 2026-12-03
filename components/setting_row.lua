-- Pond settings row (`settings/Field.qml`): 51 px, title left, then a value, a chevron that opens a
-- page, or a trailing control.
local theme = require("config.theme")
local icons = require("config.icons")

local S = theme.settings

---@class PondSettingRowOpts
---@field id string
---@field title string|Bound
---@field value? string|Bound
---@field trailing? Node A control in place of the value.
---@field trailing_inset? number Right padding past `trailing`. Default `S.trailing_inset` (a switcher's 7).
---@field on_click? fun() Makes the row a navigation row with a chevron.
---@field menu? boolean `on_click` opens a menu beside the row: no chevron.
---@field visible? boolean|Bound

---@param opts PondSettingRowOpts
---@return Node
return function(opts)
    local row_hover = opts.on_click and hover("pond_setting_" .. opts.id) or nil
    local children = {
        text {
            content = opts.title,
            align_v = "center",
            font_size = theme.font.label,
            foreground = theme.color("text"),
            opacity = 0.7,
        },
        rect { width = "fill" },
    }
    if opts.value then
        children[#children + 1] = text {
            content = opts.value,
            align_v = "center",
            max_width = S.body_width / 2,
            elide = "end",
            font_size = theme.font.label,
            foreground = theme.color("text"),
            opacity = 0.7,
        }
    end
    if opts.trailing then
        children[#children + 1] = opts.trailing
    end
    if opts.on_click and not opts.menu then
        children[#children + 1] = image {
            source = icons.asset.appearance_chevron,
            width = S.chevron,
            height = S.chevron,
            fit = "contain",
            align_v = "center",
            rotate = -90,
        }
    end
    return row {
        width = "fill",
        height = S.row_height,
        radius = theme.panel.row_radius,
        padding = { left = theme.dialog.inset, right = opts.trailing and (opts.trailing_inset or S.trailing_inset) or theme.dialog.inset },
        spacing = theme.dialog.gap,
        visible = opts.visible,
        background = row_hover and computed({ theme.current, row_hover }, function(palette, hovered)
            return hovered and palette.controlHover or palette.settingsRow
        end) or theme.color("settingsRow"),
        animate = { background = { duration = theme.modal.hover_duration, easing = "out_cubic" } },
        hover = row_hover,
        cursor = opts.on_click and "pointer" or nil,
        accessible_name = opts.on_click and opts.title or nil,
        on_click = opts.on_click and function()
            opts.on_click()
        end or nil,
        children = children,
    }
end
