-- Pond-inspired desktop shell for the Mantle engine.
-- Test standalone: `mantle check -c mantle-pond/.config/mantle` or `mantle -c mantle-pond/.config/mantle`.
-- Switch from `mantle`: `stow -D mantle && stow mantle-pond`.

fonts {
    "Inter",
    "CaskaydiaCove Nerd Font Propo",
    "Noto Sans",
    "Noto Color Emoji",
}

local audio_config = require("config.audio")
mantle.audio:set_virtual_devices(audio_config.virtual_devices)

local wallpaper = require("modules.global.wallpaper")
local sidebar = require("modules.sidebar")
local wifi_drawer = require("modules.drawers.wifi")
local audio_drawer = require("modules.drawers.audio")
local bluetooth_drawer = require("modules.drawers.bluetooth")
local calendar_popup = require("modules.popups.calendar")
local battery_popup = require("modules.popups.battery")
local updates_popup = require("modules.popups.updates")
local notification_center = require("modules.popups.notification_center")
local notification_toasts = require("modules.notification.toasts")
local feedback = require("modules.osd.feedback")
local polkit = require("modules.global.polkit")
local bluetooth_pairing = require("modules.global.bluetooth_pairing")
local lock_screen = require("modules.global.lock")
local modal_host = require("modules.global.modal_host")
local idle_fade = require("modules.global.idle")
-- Not a surface: battery side effects.
require("modules.global.power_events")

-- `sidebar`, `notification_center` and `notification_toasts` are lists, one panel per output.
local surfaces = {}
for _, entry in ipairs({
    wallpaper.desktop,
    wallpaper.overview,
    sidebar,
    wifi_drawer,
    audio_drawer,
    bluetooth_drawer,
    calendar_popup,
    battery_popup,
    updates_popup,
    notification_center,
    notification_toasts,
    feedback.surface,
    polkit,
    bluetooth_pairing,
    lock_screen.screen,
    lock_screen.reveal,
    idle_fade,
    modal_host,
}) do
    if entry[1] then
        table.move(entry, 1, #entry, #surfaces + 1, surfaces)
    else
        surfaces[#surfaces + 1] = entry
    end
end
return surfaces
