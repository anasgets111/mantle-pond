-- One surface for the scrim, outside-click catcher and every centred modal (carried from `mantle/`):
-- a surface per modal doubled the scrim while cross-fading, and a separate scrim ate clicks.
local theme = require("config.theme")
local util = require("lib.util")
local ui_state = require("lib.ui_state")
local scrim = require("components.scrim")

local modals = {
    (require("modules.global.launcher")),
    (require("modules.global.clipboard")),
    (require("modules.global.settings")),
}

local MS = theme.modal.close_duration

-- Only cards open or fading out are children: a hidden card would be frozen, not dropped.
local showing, lingering, reset = {}, {}, {}
for index, entry in ipairs(modals) do
    showing[index] = entry.showing
    lingering[index] = util.linger(entry.showing, MS)
    reset = util.concat(reset, entry.reset_on_close)
end

local function any(...)
    for index = 1, select("#", ...) do
        if select(index, ...) then
            return true
        end
    end
    return false
end

-- Known kinds only: an unknown `modal` value must not map a card-less surface that takes the keyboard.
local any_modal = computed(showing, any, false)

local cards = computed(lingering, function(...)
    local open = {}
    for index, entry in ipairs(modals) do
        if select(index, ...) then
            open[#open + 1] = entry.node
        end
    end
    return open
end)

-- Mapped through the last card's exit fade; `keyboard_interactivity` reads the same signal, since
-- `none` on a still-mapped host makes Hyprland refocus the last window.
local shown = util.linger(any_modal, MS)

local function close()
    ui_state.active_modal:set("")
end

-- Escape no field took: the open modal's own step back, else close.
local function escape()
    for _, entry in ipairs(modals) do
        if entry.showing:get() then
            return (entry.on_escape or close)()
        end
    end
    close()
end

return panel {
    id = "pond_modal_host",
    on_escape = escape,
    -- One instance, on the output the compositor picks at each show.
    output = "active",
    namespace = "mantle-pond-modal-host",
    layer = "top",
    anchor = { top = true, bottom = true, left = true, right = true },
    -- Over the sidebar's zone, so cards centre on the screen as Pond's do.
    exclusive_zone = "ignore",
    width = "fill",
    height = "fill",
    visible = shown,
    reset_on_close = reset,
    -- `exclusive`: a niri workspace switch hands an on-demand layer's keys to a window.
    keyboard_interactivity = util.choose(shown, "exclusive", "none"),
    child = rect {
        width = "fill",
        height = "fill",
        children = {
            -- Dims, not blurs: cards blur themselves, and a blur region cannot fade. Settings only:
            -- Pond's launcher and clipboard (Vicinae) leave the wallpaper undimmed.
            scrim { showing = ui_state.settings_showing },
            -- The catcher contains the cards: `hit::descend` stops at the first child containing the point.
            rect {
                width = "fill",
                height = "fill",
                cursor = "default",
                on_click = close,
                children = cards,
            },
        },
    },
}
