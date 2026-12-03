# mantle-pond

A desktop shell for [Mantle](https://github.com/anasgets111/mantle), modelled on the look of the [Pond](https://github.com/bflycomputer/pond-interface) interface: a collapsible sidebar with a workspace minimap, drawers, popups, notifications, a lock screen, a settings hub and the Daylight wallpaper.

Not affiliated with or endorsed by Pond or Butterfly Interaction, Inc. The files in `assets/` are Pond's and keep their BSD-3-Clause licence (`assets/LICENSE`); everything else is MIT.

## Requirements

- Mantle (`mantle-bin` on the AUR), on Hyprland or niri
- Fonts: Inter, Newsreader, Advent Pro, IBM Plex Mono
- Optional, each feature hides or fails quietly without its tool: `cliphist` + `wl-clipboard` (clipboard), `nmcli` (Wi-Fi), `wpctl`, `satty` + `slurp` (screenshots), `gpu-screen-recorder`, `zenity` (file pickers), `yay` (updates), `xdg-user-dirs`

## Run

```sh
git clone https://github.com/anasgets111/mantle-pond
mantle -c mantle-pond
```

- Wallpapers come from `~/Pictures/Wallpapers`.
- State lives in `~/.local/state/mantle-pond/state.json`.
- Screenshots in your Pictures folder's `Screenshots` appear in the sidebar; a screenshot tool can also hand one over with `mantle call screenshot.receive <file>`.
- `config/dev_tools.lua` is an example list of developer tools the Updates popup can update.

## Keybinds

Bind keys in your compositor to `mantle call <name>`:

| Name | Does |
| --- | --- |
| `sidebar.toggle` | Collapse or expand the sidebar |
| `modal.launcher`, `modal.clipboard`, `modal.settings` | Open a modal |
| `drawer.wifi`, `drawer.audio`, `drawer.bluetooth` | Open a sidebar drawer |
| `popup.calendar`, `popup.battery`, `popup.notifications` | Open a popup |
| `osd.volume_up`, `osd.volume_down`, `osd.volume_mute`, `osd.mic_mute` | Volume with feedback |
| `osd.brightness_up`, `osd.brightness_down` | Brightness with feedback |
| `rec.toggle` | Start or stop screen recording |
| `notifications.dnd` | Toggle Do Not Disturb |
| `sidebar.outputs <output>...` | Show the sidebar only on these outputs |

Hyprland example: `hl.bind("SUPER + SPACE", hl.dsp.exec_cmd("mantle call modal.launcher"))`. niri: `Mod+Space { spawn "mantle" "call" "modal.launcher"; }`.

## Develop

`just` runs the gate: parse and format (`tools/luafmt.py`, needs `lua-language-server`), types against the stubs Mantle ships in `/usr/share/mantle/lua-meta`, and `mantle check`. `just fmt` formats.
