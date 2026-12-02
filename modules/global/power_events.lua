-- Battery side effects with no surface: low-battery notices, the mains brightness step and critical
-- suspend. The charger card's edges live in `lib/osd_state.lua`. Each acts on a crossing; the first
-- push (`previous == nil`) is not one.
local util = require("lib.util")

local thresholds = util.battery_thresholds

local function notify(summary, body, critical)
    process.detach("notify-send",
        { "-a", "Battery", "-u", critical and "critical" or "normal", "-t", "5000", "-e", summary, body })
end

-- Mains state is `mantle.power` (UPower manager `OnBattery`), not the battery capability.
mantle.power:on_change(function(power, previous)
    if previous == nil or power.on_battery == nil or power.on_battery == previous.on_battery then
        return
    end
    local battery = mantle.battery:get()
    if battery and battery.present then
        -- Two brightness levels, not dimming. Keyboard backlight has no capability for it.
        mantle.brightness:set(power.on_battery and 10 or 100)
    end
end)

-- Downward crossings; unplugging again at 15% reports `low` again.
mantle.battery:on_change(function(battery, previous)
    if previous == nil or not battery.present then
        return
    end
    local function crossed(percent)
        return util.battery_at_most(battery, percent) and not util.battery_at_most(previous, percent)
    end
    if crossed(thresholds.low) then
        notify("Battery low", "Plug in soon", false)
    end
    if crossed(thresholds.critical) then
        notify("Battery critical", string.format("Suspends at %d%%", thresholds.suspend), true)
    end
    if crossed(thresholds.suspend) then
        process.detach("systemctl", { "suspend" })
    end
end)
