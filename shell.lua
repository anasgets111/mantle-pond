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

return {
    sidebar,
}
