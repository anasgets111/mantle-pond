-- Outside-click dismiss backdrop for modals (dimmed `#101010` at theme `overlayOpacity`)
-- and drawers/popups (`transparent = true`).
local theme = require("config.theme")
local util = require("lib.util")

---@class PondScrimOpts
---@field showing? Signal<boolean> Drives fade opacity, visibility, and hit-testing; omit for a static scrim.
---@field transparent? boolean Click-away catcher with no dimming (`PanelDismissWindow.qml`).
---@field on_dismiss? fun()
---@field z? number|Bound

---@param opts? PondScrimOpts
---@return Node
return function(opts)
    opts = opts or {}

    local opacity
    local visible
    if opts.transparent then
        opacity = 1
        visible = opts.showing
    elseif opts.showing then
        opacity = computed({ opts.showing, theme.current }, function(shown, palette)
            return shown and palette.overlayOpacity or 0
        end)
        visible = util.linger(opts.showing, theme.modal.close_duration)
    else
        opacity = theme.current:map(function(palette)
            return palette.overlayOpacity
        end)
    end

    return rect {
        width = "fill",
        height = "fill",
        z = opts.z,
        visible = visible,
        hittable = opts.showing,
        cursor = "default",
        background = opts.transparent and theme.transparent or theme.overlay,
        opacity = opacity,
        animate = (not opts.transparent and opts.showing) and {
            opacity = { duration = theme.modal.close_duration, easing = "out_cubic" },
        } or nil,
        on_click = opts.on_dismiss and function()
            opts.on_dismiss()
        end or nil,
    }
end
