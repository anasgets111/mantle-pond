-- Restart-persistent Pond shell state, isolated from `mantle/state.json`.
local state_home = os.getenv("XDG_STATE_HOME")
if not state_home or state_home == "" then
    state_home = (os.getenv("HOME") or "") .. "/.local/state"
end

return persistent_table {
    path = state_home .. "/mantle-pond/state.json",
    defaults = {
        -- Active Pond theme id: "daylight", "hazel", "wisteria", "north", or "unthemed".
        theme = "daylight",
        sidebar_expanded = true,
        -- Connector -> whether it shows a sidebar; unlisted ones follow `lib/displays.lua`'s primary rule.
        sidebar_outputs = {},
        -- "daylight" renders `shaders/daylight_sky.frag`; "image" renders per-output `wallpapers`.
        wallpaper_mode = "daylight",
        wallpapers = {},
        wallpaper_transition = "fade",
        daylight_atmosphere = {
            brightness = 0.65,
            saturation = 0.70,
            warmth = 0.012,
            horizon = 0.84,
            twilight = 1.95,
            sunrise = 6.5,
            sunset = 18.5,
        },
        clock_24h = false,
        weather_code = -1,
        weather_temperature = 0,
        weather_daily = {},
        weather_updated_at = 0,
        weather_location = {},
        currency_rates = {},
        currency_updated_at = 0,
        app_usage = {},
        updates_checked_at = 0,
        updates_packages = {},
        updates_notified = "",
        updates_dev_tools = {},
        updates_aur = true,
        screen_recorder = { audio = "desktop", quality = "high", fps = 60, container = "mp4" },
        notifications_dnd_while_sharing = true,
        -- `lib/idle.lua` fills it; its `enabled` (false unless set true) gates every blank, lock and suspend.
        idle = {},
        -- cliphist id -> first-seen Unix time; `_` marks the first listing (entries before it are "Earlier").
        clipboard_seen = {},
        -- Pond's `manual-shown` mark: the first start opens the manual (`settings/manual.lua`).
        manual_shown = false,
    },
}
