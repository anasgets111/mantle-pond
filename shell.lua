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

local sidebar = require("modules.sidebar")
local wifi_drawer = require("modules.drawers.wifi")
local audio_drawer = require("modules.drawers.audio")
local bluetooth_drawer = require("modules.drawers.bluetooth")
local calendar_popup = require("modules.popups.calendar")
local battery_popup = require("modules.popups.battery")
local notification_center = require("modules.popups.notification_center")
local notification_toasts = require("modules.notification.toasts")

return {
    sidebar,
    wifi_drawer,
    audio_drawer,
    bluetooth_drawer,
    calendar_popup,
    battery_popup,
    notification_center,
    notification_toasts,
}
