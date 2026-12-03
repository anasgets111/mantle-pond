-- Battery side effects: the low-battery alert (`battery/State.qml:15-31`; its card is in `modules/osd/feedback.lua`)
-- and the mains brightness step. The charger card's edges live in `lib/osd_state.lua`.
local M = {}

local ALERT_MS = 5000

-- The alert tier showing (10, 5 or 3), or 0; `alerted` is the lowest shown this discharge.
M.alert = state("pond_battery_alert", 0)
local alerted = state("pond_battery_alerted", 0)

---@param level number
---@return integer
function M.tier(level)
    return level <= 3 and 3 or level <= 5 and 5 or 10
end

local alert_timer = nil
local function arm(tier)
    if alert_timer then
        alert_timer:cancel()
    end
    -- 10 and 5 hide after five seconds; 3 stays until dismissed or charging.
    alert_timer = tier ~= 3 and timer(ALERT_MS, function()
        alert_timer = nil
        M.alert:set(0)
    end) or nil
end

-- Pond's `charging` counts mains power, not only the `Charging` state.
local function update()
    local battery, power = mantle.battery:get(), mantle.power:get()
    if battery == nil or not battery.present then
        return
    end
    if battery.state == "charging" or (power ~= nil and power.on_battery == false) then
        alerted:set(0)
        return M.alert:set(0)
    end
    local level = math.floor(math.max(0, math.min(100, battery.percent or 0)) + 0.5)
    local tier = level <= 10 and M.tier(level) or 0
    if tier == 0 or (alerted:get() > 0 and tier >= alerted:get()) then
        return
    end
    alerted:set(tier)
    M.alert:set(tier)
    arm(tier)
end

mantle.battery:on_change(update)

-- Mains state is `mantle.power` (UPower manager `OnBattery`), not the battery capability.
mantle.power:on_change(function(power, previous)
    update()
    if previous == nil or power.on_battery == nil or power.on_battery == previous.on_battery then
        return
    end
    local battery = mantle.battery:get()
    if battery and battery.present then
        -- Two brightness levels, not dimming. Keyboard backlight has no capability for it.
        mantle.brightness:set(power.on_battery and 10 or 100)
    end
end)

-- Timers die on reload while named state persists.
if M.alert:get() > 0 then
    arm(M.alert:get())
end

return M
