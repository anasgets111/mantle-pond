-- Pond SVG asset paths (`icons.asset`) plus Nerd Font / Unicode fallback glyphs (`icons.<name>`).
-- Symbolic SVG copies (`*-symbolic.svg`) support `icon { foreground = ... }` tinting natively.
local assets = mantle.config_dir .. "/assets/"

local function svg(rel)
    return assets .. rel
end

local icons = {}

icons.asset = {
    -- Core / sidebar controls
    wifi = svg("wifi.svg"),
    sound = svg("sound.svg"),
    volume_mute = svg("volume-mute.svg"),
    settings = svg("settings.svg"),
    bell = svg("bell.svg"),
    brightness = svg("brightness.svg"),
    check = svg("check.svg"),
    close = svg("close-symbolic.svg"),
    eye_open = svg("eye-open.svg"),
    eye_closed = svg("eye-closed.svg"),
    lock = svg("lock.svg"),
    rotate = svg("rotate.svg"),
    search = svg("search.svg"),

    -- Wi-Fi drawer
    wifi_add = svg("wifi/add.svg"),
    wifi_chevron = svg("wifi/chevron.svg"),
    wifi_close = svg("wifi/close-symbolic.svg"),
    wifi_disconnected = svg("wifi/disconnected.svg"),
    wifi_download = svg("wifi/download.svg"),
    wifi_upload = svg("wifi/upload.svg"),
    wifi_ethernet = svg("wifi/ethernet.svg"),
    wifi_ethernet_no_internet = svg("wifi/ethernet-no-internet.svg"),
    wifi_lock = svg("wifi/lock.svg"),
    wifi_no_internet = svg("wifi/no-internet.svg"),
    wifi_signal = {
        svg("wifi/signal-1.svg"),
        svg("wifi/signal-2.svg"),
        svg("wifi/signal-3.svg"),
        svg("wifi.svg"),
    },

    -- Audio drawer
    audio_mixer = svg("audio/mixer.svg"),

    -- Navigation
    nav_chevron_down = svg("navigation/chevron-down.svg"),
    nav_chevron_up = svg("navigation/chevron-up.svg"),
    nav_collapse = svg("navigation/collapse.svg"),
    nav_drag_handle = svg("navigation/drag-handle.svg"),
    nav_plus = svg("navigation/plus.svg"),
    nav_return = svg("navigation/return.svg"),

    -- Media
    media_play = svg("media/play.svg"),
    media_play_hover = svg("media/play-hover.svg"),
    media_pause = svg("media/pause.svg"),
    media_next = svg("media/next.svg"),
    media_next_hover = svg("media/next-hover.svg"),
    media_previous = svg("media/previous.svg"),
    media_previous_hover = svg("media/previous-hover.svg"),

    -- Battery & power profiles
    battery_outline = svg("battery/outline-symbolic.svg"),
    battery_bolt = svg("battery/bolt.svg"),
    battery_dismiss = svg("battery/dismiss.svg"),
    battery_plus = svg("battery/plus.svg"),
    battery_eco = svg("battery/eco.svg"),
    battery_eco_active = svg("battery/eco-active.svg"),
    battery_balanced = svg("battery/balanced.svg"),
    battery_balanced_active = svg("battery/balanced-active.svg"),
    battery_performance = svg("battery/performance.svg"),
    battery_performance_active = svg("battery/performance-active.svg"),

    -- Bluetooth
    bt_logo = svg("bluetooth/bluetooth.svg"),
    bt_check = svg("bluetooth/check.svg"),
    bt_connecting_1 = svg("bluetooth/connecting-1.svg"),
    bt_connecting_2 = svg("bluetooth/connecting-2.svg"),
    bt_failed = svg("bluetooth/failed.svg"),
    bt_headphone = svg("bluetooth/headphone.svg"),
    bt_info = svg("bluetooth/info.svg"),
    bt_keyboard = svg("bluetooth/keyboard.svg"),
    bt_mouse = svg("bluetooth/mouse.svg"),
    bt_phone = svg("bluetooth/phone.svg"),
    bt_search = svg("bluetooth/search.svg"),
    bt_searching_1 = svg("bluetooth/searching-1.svg"),
    bt_searching_2 = svg("bluetooth/searching-2.svg"),
    bt_speaker = svg("bluetooth/speaker.svg"),

    -- Appearance & theme symbols (symbolic for tinting)
    add_wallpaper = svg("appearance/add-wallpaper.svg"),
    appearance_chevron = svg("appearance/chevron.svg"),
    theme_symbol = {
        daylight = svg("appearance/daylight-symbol-symbolic.svg"),
        hazel = svg("appearance/hazel-symbol-symbolic.svg"),
        wisteria = svg("appearance/wisteria-symbol-symbolic.svg"),
        north = svg("appearance/north-symbol-symbolic.svg"),
        unthemed = svg("appearance/unthemed-symbol-symbolic.svg"),
    },

    -- Settings hub & session actions
    settings_appearance = svg("settings/appearance.svg"),
    settings_bluetooth = svg("settings/bluetooth.svg"),
    settings_information = svg("settings/information.svg"),
    settings_system = svg("settings/system.svg"),
    settings_power = svg("settings/power.svg"),
    settings_power_dot = svg("settings/power-dot.svg"),
    settings_restart = svg("settings/restart.svg"),
    settings_sleep = svg("settings/sleep.svg"),

    -- Updates (symbolic for tinting)
    updates_available = svg("updates/available-symbolic.svg"),
    updates_complete = svg("updates/complete-symbolic.svg"),
    updates_restart = svg("updates/restart-symbolic.svg"),

    -- Dropdown / install marks & keys
    install_check = svg("installs/check.svg"),
    install_cross = svg("installs/cross.svg"),
    key_enter = svg("keys/enter.svg"),
    key_minus = svg("keys/minus.svg"),
    key_plus = svg("keys/plus.svg"),
    key_space = svg("keys/space.svg"),

    -- Information
    info_book = svg("information/book.svg"),
    info_arch = svg("information/arch.svg"),
    info_icons = svg("information/icons.svg"),
    info_pond = svg("information/pond.svg"),

    -- Manual (`settings/manual/`): the page is one pre-rendered SVG; `-active` marks are recoloured
    -- for a hovered footer button (Pond's `MultiEffect` colorization).
    manual = svg("manual/manual.svg"),
    manual_note = svg("manual/super-note-hover.svg"),
    manual_tip = svg("manual/super-tip.svg"),
    manual_discord = svg("manual/discord.svg"),
    manual_discord_active = svg("manual/discord-active.svg"),
    manual_x = svg("manual/x.svg"),
    manual_x_active = svg("manual/x-active.svg"),
    manual_mail = svg("manual/mail.svg"),
    manual_mail_active = svg("manual/mail-active.svg"),

    -- Lock screen
    lock_enter = svg("lock/enter-glyph.svg"),
    lock_power = svg("lock/power.svg"),
    lock_power_hover = svg("lock/power-hover.svg"),
    lock_restart = svg("lock/restart.svg"),
    lock_restart_hover = svg("lock/restart-hover.svg"),
    lock_reveal = svg("lock/reveal.svg"),
    lock_reveal_hover = svg("lock/reveal-hover.svg"),
    lock_reveal_open = svg("lock/reveal-open.svg"),
    lock_user_chevron = svg("lock/user-chevron.svg"),
    lock_wifi = svg("lock/wifi.svg"),
    lock_moon = svg("lock/moon.png"),

    -- Screenshot preview
    screenshot_close = svg("screenshot/close.svg"),
    screenshot_copy = svg("screenshot/copy.svg"),
}

-- Nerd Font fallback glyphs (matches `mantle/config/icons.lua` for carried-over modules).
icons.power = "\u{EAD2}"
icons.logout = "\u{F0343}"
icons.shutdown = "\u{23FB}"
icons.lock = "\u{F033E}"
icons.sleep = "\u{F04B2}"
icons.settings = "\u{F0493}"
icons.launcher = "\u{F035C}"
icons.web = "\u{F059F}"
icons.search = "\u{F0349}"
icons.calc = "\u{F00EC}"
icons.wallpaper = "\u{F02E9}"
icons.updating = "\u{F0996}"
icons.update_err = "\u{F0159}"
icons.checking = "\u{F085}"
icons.updates = "\u{F019}"
icons.up_to_date = "\u{F00AA}"
icons.battery_ac = "\u{F1E6}"
icons.battery_pending = "\u{F0084}"
icons.battery_levels = { "\u{F244}", "\u{F243}", "\u{F242}", "\u{F241}", "\u{F240}" }
icons.brightness = "\u{F00DE}"
icons.keyboard = "\u{F030C}"
icons.enter = "\u{F0311}"
icons.caps_lock = "\u{F0A9B}"
icons.num_lock = "\u{F03A0}"
icons.speaker = "\u{F04C3}"
icons.check = "\u{F012C}"
icons.mixer = "\u{F04E1}"
icons.music_note = "\u{F075A}"
icons.headphones = "\u{F02CB}"
icons.headset = "\u{F02CE}"
icons.phone = "\u{F03F2}"
icons.television = "\u{F0502}"
icons.usb = "\u{F0553}"
icons.webcam = "\u{F05A0}"
icons.lan = "\u{F0317}"
icons.lan_off = "\u{F0318}"
icons.vol_muted = "\u{F075F}"
icons.vol_zero = "\u{F0581}"
icons.vol_low = "\u{F057F}"
icons.vol_mid = "\u{F0580}"
icons.vol_high = "\u{F057E}"
icons.mic = "\u{F036C}"
icons.mic_muted = "\u{F036D}"
icons.wifi = { "\u{F091F}", "\u{F0922}", "\u{F0925}", "\u{F0928}" }
icons.wifi_off = "\u{F092E}"
icons.wifi_none = "\u{F092D}"
icons.wifi_hidden = "\u{F05AA}"
icons.ethernet = "\u{F0200}"
icons.bt_off = "\u{F00B2}"
icons.bt_on = "\u{F00AF}"
icons.bt_conn = "\u{F00B1}"
icons.bell = "\u{F0A2}"
icons.bell_active = "\u{F116B}"
icons.bell_off = "\u{F009B}"
icons.mic_on = "\u{F130}"
icons.mic_off = "\u{F131}"
icons.camera = "\u{F030}"
icons.screenshare = "\u{F108}"
icons.play = "\u{F040A}"
icons.pause = "\u{F03E4}"
icons.media = "\u{F0386}"
icons.previous = "\u{F04AE}"
icons.next = "\u{F04AD}"
icons.stop = "\u{F04DB}"
icons.cpu = "\u{F035B}"
icons.ram = "\u{F061A}"
icons.gpu = "\u{F08AE}"
icons.disk = "\u{F02CA}"
icons.idle = "\u{F0FAA}"
icons.awake = "\u{F0176}"
icons.display = "\u{F0379}"
icons.refresh = "\u{F0450}"
icons.copy = "\u{F018F}"
icons.weather_sunny = "\u{F0599}"
icons.weather_fog = "\u{F0591}"
icons.weather_rain = "\u{F0597}"
icons.weather_snow = "\u{F0598}"
icons.weather_storm = "\u{F0593}"
icons.weather_cloud = "\u{F0590}"
icons.clear_all = "\u{F0234}"
icons.trash = "\u{F0A7A}"
icons.disconnect = "\u{F1616}"
icons.record_start = "\u{F07A1}"
icons.record_paused = "\u{F03E7}"
icons.region = "\u{F019E}"
icons.warning = "\u{F0026}"
icons.close = "\u{F0156}"
icons.chevron_up = "\u{F0143}"
icons.chevron_down = "\u{F0140}"
icons.chevron_right = "\u{F0142}"
icons.plus = "\u{F0415}"

-- Clipboard entry kinds and session glyphs.
icons.clip_text = "\u{F09A8}"
icons.clip_link = "\u{F0337}"
icons.clip_image = "\u{F02E9}"
icons.clip_filter = "\u{F0233}"

return icons
