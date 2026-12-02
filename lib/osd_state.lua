-- Shared OSD pulse state and `osd.*` actions: the sidebar's inline volume and
-- `modules/osd/feedback.lua`'s brightness, volume, keyboard-layout and charger cards.
local audio_lib = require("lib.audio")
local util = require("lib.util")
local theme = require("config.theme")

local M = {}

local volume_tick = state("pond_osd_volume_tick", 0)
local brightness_tick = state("pond_osd_brightness_tick", 0)

-- Pond `BottomControls.qml` keeps the inline keyboard volume slider open for 1200ms.
M.volume_active = pulse(volume_tick, 1200)
M.brightness_active = pulse(brightness_tick, 1200)

local function bump(sig)
    sig:set((sig:get() or 0) + 1)
end

local layout_tick = state("pond_osd_layout_tick", 0)
M.layout_active = pulse(layout_tick, 1200)
-- ponytail: `mantle.keyboard` names only the active layout (engine #215), so names are learned as
-- each layout becomes active and the rest read "Layout N". Upgrade: `keyboard.layouts[]` once shipped.
M.layout_names = state("pond_osd_layout_names", {})

-- The lock and polkit switch to English and back (`util.auto_english_layout`): no card for those
-- switches, while either shows and for a moment after (whole seconds, so 1 to 2 s).
local AUTO_SWITCHERS = { mantle.lock, mantle.polkit }
local quiet_until = 0
for _, capability in ipairs(AUTO_SWITCHERS) do
    capability:on_change(function(current, previous)
        if previous ~= nil and previous.active and not (current ~= nil and current.active) then
            quiet_until = os.time() + 2
        end
    end)
end
local function auto_switching()
    for _, capability in ipairs(AUTO_SWITCHERS) do
        local current = capability:get()
        if current ~= nil and current.active then
            return true
        end
    end
    return os.time() < quiet_until
end

mantle.keyboard:on_change(function(current, previous)
    local key = tostring(current.active_layout_index)
    if current.active_layout ~= "" and M.layout_names:get()[key] ~= current.active_layout then
        M.layout_names:set(util.with(M.layout_names:get(), key, current.active_layout))
    end
    if previous ~= nil and current.active_layout_index ~= previous.active_layout_index and not auto_switching() then
        bump(layout_tick)
    end
end)

-- Charger edges, as text plus whether the card reads as charging. Low-battery warnings, the
-- brightness step and suspend belong to `power_events` (Phase 5), not this card.
M.charger = state("pond_osd_charger", { text = "", charging = false })
local charger_tick = state("pond_osd_charger_tick", 0)
M.charger_active = pulse(charger_tick, theme.feedback.charger_ms)

local function charger(text, charging)
    M.charger:set({ text = text, charging = charging })
    bump(charger_tick)
end

-- Mains state is `mantle.power` (UPower `OnBattery`); the first push is not an edge.
mantle.power:on_change(function(power, previous)
    if previous == nil or power.on_battery == nil or power.on_battery == previous.on_battery then
        return
    end
    local battery = mantle.battery:get()
    if battery and battery.present then
        charger(power.on_battery and "Charger disconnected" or "Charger connected", not power.on_battery)
    end
end)

-- `charging` to `pending_charge` proves only that charging stopped (limit, weak charger, thermal
-- pause); `pending_charge` also follows `discharging` at every plug-in, so gate on leaving `charging`.
mantle.battery:on_change(function(battery, previous)
    if previous == nil or not battery.present or previous.state ~= "charging" then
        return
    end
    if battery.state == "pending_charge" then
        charger("Charging paused", true)
    elseif battery.state ~= "charging" and (battery.state == "fully_charged" or battery.percent >= 100) then
        charger("Fully charged", true)
    end
end)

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
