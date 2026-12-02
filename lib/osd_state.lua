-- Shared OSD pulse state and `osd.*` actions used by sidebar inline volume (Phase 2)
-- and floating feedback pills (Phase 4).
local audio_lib = require("lib.audio")

local M = {}

local volume_tick = state("pond_osd_volume_tick", 0)
local brightness_tick = state("pond_osd_brightness_tick", 0)

-- Pond `BottomControls.qml` keeps the inline keyboard volume slider open for 1200ms.
M.volume_active = pulse(volume_tick, 1200)
M.brightness_active = pulse(brightness_tick, 1200)

local function bump(sig)
    sig:set((sig:get() or 0) + 1)
end

-- External volume changes (hardware keys, `wpctl`, etc.) also reveal the inline slider.
mantle.audio:on_change(function(current, previous)
    if previous == nil then
        return
    end
    local sink = audio_lib.default_sink(current)
    local prev_sink = audio_lib.default_sink(previous)
    if sink == nil or prev_sink == nil then
        return
    end
    local vol = sink.volume and math.floor(sink.volume + 0.5)
    local prev_vol = prev_sink.volume and math.floor(prev_sink.volume + 0.5)
    if sink.muted ~= prev_sink.muted or (vol ~= nil and prev_vol ~= nil and vol ~= prev_vol) then
        bump(volume_tick)
    end
end)

mantle.brightness:on_change(function(current, previous)
    if previous ~= nil and current ~= nil and current.percent ~= previous.percent then
        bump(brightness_tick)
    end
end)

local function step_volume(delta)
    local sink = audio_lib.default_sink(mantle.audio:get())
    if sink == nil or sink.volume == nil then
        return
    end
    local next_vol = math.max(0, math.min(audio_lib.MAX_VOLUME, math.floor(sink.volume + 0.5) + delta))
    mantle.audio:set_volume(sink.id, next_vol)
    bump(volume_tick)
end

local function step_brightness(delta)
    local brightness = mantle.brightness:get()
    if brightness == nil or brightness.percent == nil then
        return
    end
    local next_pct = math.max(0, math.min(100, brightness.percent + delta))
    mantle.brightness:set(next_pct)
    bump(brightness_tick)
end

action("osd.volume_up", function(amount)
    step_volume(tonumber(amount) or 5)
end)

action("osd.volume_down", function(amount)
    step_volume(-(tonumber(amount) or 5))
end)

action("osd.volume_mute", function()
    local sink = audio_lib.default_sink(mantle.audio:get())
    if sink ~= nil then
        mantle.audio:toggle_mute(sink.id)
        bump(volume_tick)
    end
end)

action("osd.mic_mute", function()
    local source = audio_lib.active_device((mantle.audio:get() or {}).sources)
    if source ~= nil then
        mantle.audio:toggle_mute(source.id)
    end
end)

action("osd.brightness_up", function(amount)
    step_brightness(tonumber(amount) or 5)
end)

action("osd.brightness_down", function(amount)
    step_brightness(-(tonumber(amount) or 5))
end)

function M.trigger_volume()
    bump(volume_tick)
end

function M.trigger_brightness()
    bump(brightness_tick)
end

return M
