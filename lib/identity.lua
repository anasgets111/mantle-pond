-- The logged-in user's display name: GECOS from `getent passwd`, read once per session. Draws
-- `$USER` until it answers. Named state so a reload spawns nothing.
local util = require("lib.util")

local USER = os.getenv("USER") or "user"
local gecos = state("pond_identity_name", "")

if gecos:get() == "" then
    -- Field five is GECOS; its first comma-separated part is the full name.
    process.capture("getent", { "passwd", USER }, function(out)
        local name = util.trim((out or ""):match("^[^:]*:[^:]*:[^:]*:[^:]*:([^,:]*)") or "")
        if name ~= "" then
            gecos:set(name)
        end
    end)
end

return {
    full_name = gecos:map(function(name)
        return name ~= "" and name or USER
    end),
}
