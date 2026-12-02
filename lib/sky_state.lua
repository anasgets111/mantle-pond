-- Solar/time Oklab gradient solver for `shaders/daylight_sky.frag`.
-- Port of Pond Interface's wallpaper/daylight/SkyState.js, driven by `mantle.clock`.
local store = require("lib.store")

local M = {}

M.DEFAULTS = {
    brightness = 0.65,
    saturation = 0.70,
    warmth = 0.012,
    horizon = 0.84,
    twilight = 1.95,
    sunrise = 6.5,
    sunset = 18.5,
}

M.LIMITS = {
    brightness = { 0.42, 0.78 },
    saturation = { 0.0, 1.15 },
    warmth = { -0.025, 0.025 },
    horizon = { 0.68, 0.96 },
    twilight = { 0.5, 2.0 },
    sunrise = { 4.0, 9.0 },
    sunset = { 15.0, 22.0 },
}

local function wrap(hour)
    return ((hour % 24) + 24) % 24
end

local function is_finite(value)
    return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function cbrt(x)
    return x < 0 and -((-x) ^ (1 / 3)) or x ^ (1 / 3)
end

---@param settings? table
function M.sanitize(settings)
    settings = type(settings) == "table" and settings or {}
    local options = {}
    for key, fallback in pairs(M.DEFAULTS) do
        local value = settings[key]
        local limits = M.LIMITS[key]
        if is_finite(value) then
            options[key] = math.max(limits[1], math.min(limits[2], value))
        else
            options[key] = fallback
        end
    end
    return options
end

-- Oklab conversion: Bjorn Ottosson, https://bottosson.github.io/posts/oklab/ (public domain).
local function hex_to_lab(hex)
    local r = (tonumber(hex:sub(1, 2), 16) or 0) / 255
    local g = (tonumber(hex:sub(3, 4), 16) or 0) / 255
    local b = (tonumber(hex:sub(5, 6), 16) or 0) / 255
    r = r <= 0.04045 and r / 12.92 or ((r + 0.055) / 1.055) ^ 2.4
    g = g <= 0.04045 and g / 12.92 or ((g + 0.055) / 1.055) ^ 2.4
    b = b <= 0.04045 and b / 12.92 or ((b + 0.055) / 1.055) ^ 2.4
    local l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    local m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    local s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    return {
        0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
        1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
        0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s,
    }
end

-- Six vertical bands per anchor: zenith, upper sky, middle sky, haze, horizon, lower edge.
local RAW_ANCHORS = {
    { 0,    { 0, 0.33, 0.59, 0.78, 0.90, 1 },   { "080b16", "0d1220", "141d2d", "1c2939", "26313e", "1b2331" } },
    { 3,    { 0, 0.40, 0.64, 0.80, 0.92, 1 },   { "090d1b", "111a2b", "21324a", "334958", "514c50", "262c3b" } },
    { 4.8,  { 0, 0.355, 0.61, 0.79, 0.91, 1 },  { "172036", "2d3e56", "515c6d", "796d76", "a3797e", "504e62" } },
    { 6.5,  { 0, 0.28, 0.515, 0.74, 0.905, 1 }, { "2e3b52", "4c596d", "76757f", "a6868f", "bf948a", "87717a" } },
    { 8.5,  { 0, 0.25, 0.49, 0.73, 0.905, 1 },  { "405368", "5b6c7c", "7e888e", "a39b9b", "bca4a0", "a99193" } },
    { 12,   { 0, 0.25, 0.52, 0.75, 0.93, 1 },   { "4d697b", "617d8b", "7a929c", "94a4a7", "b3b1bc", "aba8b2" } },
    { 15,   { 0, 0.27, 0.52, 0.76, 0.93, 1 },   { "4e6575", "687d88", "879698", "aba3a8", "bdaba3", "ad9795" } },
    { 17.3, { 0, 0.25, 0.49, 0.73, 0.905, 1 },  { "405368", "5b6c7c", "7e888e", "a39b9b", "bca4a0", "a99193" } },
    { 18.5, { 0, 0.28, 0.515, 0.74, 0.905, 1 }, { "2e3b52", "4c596d", "76757f", "a6868f", "bf948a", "87717a" } },
    { 19.6, { 0, 0.355, 0.61, 0.79, 0.91, 1 },  { "172036", "2d3e56", "515c6d", "796d76", "a3797e", "504e62" } },
    { 21,   { 0, 0.38, 0.63, 0.81, 0.93, 1 },   { "0f1529", "1c2942", "2e4059", "475369", "62586b", "2d334b" } },
    { 23,   { 0, 0.35, 0.60, 0.80, 0.92, 1 },   { "090d1b", "10192a", "1b2b3f", "293b4e", "3d4655", "232d3e" } },
}

local ANCHORS = {}
for idx, raw in ipairs(RAW_ANCHORS) do
    local values = {}
    for i = 1, 6 do
        values[i] = raw[2][i]
    end
    for i = 1, 6 do
        local lab = hex_to_lab(raw[3][i])
        local base = 6 + (i - 1) * 3
        values[base + 1] = lab[1]
        values[base + 2] = lab[2]
        values[base + 3] = lab[3]
    end
    ANCHORS[idx] = { hour = raw[1], values = values }
end

local function slope(d0, d1, h0, h1)
    if d0 * d1 <= 0 then
        return 0
    end
    local w1 = 2 * h1 + h0
    local w2 = h1 + 2 * h0
    return (w1 + w2) / (w1 / d0 + w2 / d1)
end

local function cubic(y0, y1, m0, m1, h, u)
    local u2 = u * u
    local u3 = u2 * u
    return (2 * u3 - 3 * u2 + 1) * y0
        + (u3 - 2 * u2 + u) * h * m0
        + (-2 * u3 + 3 * u2) * y1
        + (u3 - u2) * h * m1
end

local function periodic_sample(hour)
    local count = #ANCHORS
    local idx = count
    for j = 1, count do
        if ANCHORS[j].hour > hour then
            idx = j - 1
            break
        end
    end
    if idx < 1 then
        idx = count
    end
    local function at(k)
        local wrapped = ((k - 1) % count) + 1
        local anchor = ANCHORS[wrapped]
        local offset = k < 1 and -24 or (k > count and 24 or 0)
        return { hour = anchor.hour + offset, values = anchor.values }
    end
    local a, b, c, d = at(idx - 1), at(idx), at(idx + 1), at(idx + 2)
    local h0 = b.hour - a.hour
    local h = c.hour - b.hour
    local h2 = d.hour - c.hour
    local u = (hour - b.hour) / h
    local out = {}
    for k = 1, #b.values do
        local d0 = (b.values[k] - a.values[k]) / h0
        local d1 = (c.values[k] - b.values[k]) / h
        local d2 = (d.values[k] - c.values[k]) / h2
        out[k] = cubic(b.values[k], c.values[k], slope(d0, d1, h0, h), slope(d1, d2, h, h2), h, u)
    end
    return out
end

local PALETTE_TIMES = { 4.8, 6.5, 8.5, 17.3, 18.5, 19.6 }

local function solar_time(hour, options)
    local dawn, dusk = options.sunrise, options.sunset
    local twilight = math.min(options.twilight, (24 - dusk + dawn) / 3)
    local times = { dawn - twilight, dawn, dawn + twilight, dusk - twilight, dusk, dusk + twilight }
    local time = wrap(hour)
    if time < times[1] then
        time = time + 24
    end
    local count = #times
    local idx = count
    for j = 1, count do
        if times[j] > time then
            idx = j - 1
            break
        end
    end
    if idx < 1 then
        idx = count
    end
    local function at(k)
        local wrapped = ((k - 1) % count) + 1
        local offset = k < 1 and -24 or (k > count and 24 or 0)
        return { x = times[wrapped] + offset, y = PALETTE_TIMES[wrapped] + offset }
    end
    local a, b, c, d = at(idx - 1), at(idx), at(idx + 1), at(idx + 2)
    local h0 = b.x - a.x
    local h = c.x - b.x
    local h2 = d.x - c.x
    local d0 = (b.y - a.y) / h0
    local d1 = (c.y - b.y) / h
    local d2 = (d.y - c.y) / h2
    return wrap(cubic(b.y, c.y, slope(d0, d1, h0, h), slope(d1, d2, h, h2), h, (time - b.x) / h))
end

---@param hour number Local hour in [0, 24)
---@param settings? table
function M.compute(hour, settings)
    local options = M.sanitize(settings)
    local solar_hour = solar_time(hour, options)
    local values = periodic_sample(solar_hour)
    local exponent = math.log(options.horizon) / math.log(0.9)
    local stops = {}
    for i = 1, 6 do
        local pos = math.max(0, values[i]) ^ exponent
        local base = 6 + (i - 1) * 3
        stops[i] = {
            position = pos,
            color = { values[base + 1], values[base + 2], values[base + 3] },
        }
    end
    return {
        hour = wrap(hour),
        solar_hour = solar_hour,
        options = options,
        stops = stops,
    }
end

---@param hour number
---@param settings? table
---@return table<string, number[]>
function M.shader_params(hour, settings)
    local sky = M.compute(hour, settings)
    local params = {
        settings = { sky.options.brightness, sky.options.saturation, sky.options.warmth, 0 },
    }
    for i = 1, 6 do
        local band = sky.stops[i]
        params["stop" .. (i - 1)] = { band.color[1], band.color[2], band.color[3], band.position }
    end
    return params
end

local function hour_from_epoch(epoch)
    local dt = os.date("*t", epoch)
    return dt.hour + dt.min / 60 + dt.sec / 3600
end

-- Quantize `mantle.clock` to 30-second steps (matching Pond's 30s Sky.qml timer) so downstream
-- shader uniforms only recompute twice a minute instead of every second.
local clock_bucket = mantle.clock:map(function(clock)
    return math.floor(clock.time / 30) * 30
end, math.floor(os.time() / 30) * 30)

M.params = computed({ clock_bucket, store.daylight_atmosphere }, function(epoch, atmosphere)
    return M.shader_params(hour_from_epoch(epoch), atmosphere)
end, M.shader_params(hour_from_epoch(os.time()), M.DEFAULTS))

return M
