-- The one player the media card and the media keys act on (`media/State.qml`). A pick is kept by
-- id, so a player quitting never shifts the choice onto another. A player that starts playing takes
-- over unless the chosen one is playing too.
local util = require("lib.util")

local media = {}

local chosen = state("media_player_id", "")

-- Players with two of a title, an artist or album, and cover art (`State.qml:9-12`).
local function available(players)
    return util.filter(players or {}, function(player)
        local count = 0
        for _, field in ipairs({ player.title, player.artist .. player.album, player.art_url }) do
            if util.trim(field) ~= "" then
                count = count + 1
            end
        end
        return count >= 2
    end)
end

local function pick(players, id)
    return util.find(players, function(player) return player.id == id end)
        or util.find(players, function(player) return player.play_state == "playing" end)
        or players[1]
        or false
end

media.selected = computed({ mantle.mpris, chosen }, function(mpris, id)
    return pick(available(mpris and mpris.players), id)
end, false)

-- Shown while any player, rich or not, plays and for ten minutes after (`State.qml:16,33-40`).
-- `delay` caps at 60 s, so the stop is stamped.
local any_playing = mantle.mpris:map(function(mpris)
    return util.find((mpris and mpris.players) or {}, function(player)
        return player.play_state == "playing"
    end) ~= nil
end, false)
local stopped_at = state("media_stopped_at", 0)
any_playing:on_change(function(playing)
    if not playing then
        stopped_at:set(os.time())
    end
end)
media.shown = computed({ media.selected, any_playing, stopped_at, mantle.clock },
    function(player, playing, stopped, clock)
        return player ~= false and (playing or (clock ~= nil and clock.time - stopped < 600))
    end, false)

local was_playing = {}
mantle.mpris:on_change(function(mpris)
    local players = available(mpris and mpris.players)
    local current = pick(players, chosen:get())
    local now = {}
    for _, player in ipairs(players) do
        now[player.id] = player.play_state == "playing"
        if now[player.id] and not was_playing[player.id] and not (current and current.play_state == "playing") then
            current = player
            chosen:set(player.id)
        end
    end
    was_playing = now
end)

action("media.control", function(command)
    local player = media.selected:get()
    if player then
        mantle.mpris:control(player.id, command)
    end
end)

return media
