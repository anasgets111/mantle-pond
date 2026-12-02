-- The launcher's and clipboard's serif search field over a hairline: Vicinae's masthead in Pond's screenshots.
local theme = require("config.theme")

local L = theme.launcher

---@class PondSearchMastheadOpts
---@field field table `textfield` properties past the shared look: id, focus_target, placeholder, callbacks.
---@field trailing Node Beside the field: a glyph or controls.
---@field height? number Default `theme.launcher.search_height`.

---@param opts PondSearchMastheadOpts
---@return Node
return function(opts)
    local field = {
        width = "fill",
        height = "fill",
        autofocus = true,
        font = theme.font.title,
        font_size = L.search_size,
        foreground = theme.color("text"),
        placeholder_color = theme.current:map(function(palette)
            return theme.with_opacity(palette.text, 0.4)
        end),
        selection = { background = theme.accent_text, foreground = theme.color("text") },
    }
    for key, value in pairs(opts.field) do
        field[key] = value
    end
    return column {
        width = "fill",
        children = {
            row {
                width = "fill",
                height = opts.height or L.search_height,
                padding = { left = L.inset, right = L.inset },
                spacing = theme.dialog.gap,
                children = { textfield(field), opts.trailing },
            },
            rect {
                width = "fill",
                height = 1,
                margin = { left = L.inset, right = L.inset },
                background = theme.color("outline"),
            },
        },
    }
end
