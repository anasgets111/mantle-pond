-- Session commands that Niri and Hyprland spell differently.
-- `systemctl reboot`/`poweroff`/`suspend` go through logind on both.
local COMMANDS = {
    niri = {
        logout = { cmd = "niri", args = { "msg", "action", "quit", "--skip-confirmation" } },
        displays_on = { cmd = "niri", args = { "msg", "action", "power-on-monitors" } },
        displays_off = { cmd = "niri", args = { "msg", "action", "power-off-monitors" } },
    },
    hyprland = {
        logout = { cmd = "hyprctl", args = { "dispatch", "hl.dsp.exit()" } },
        displays_on = { cmd = "hyprctl", args = { "dispatch", 'hl.dsp.dpms({ action = "on" })' } },
        displays_off = { cmd = "hyprctl", args = { "dispatch", 'hl.dsp.dpms({ action = "off" })' } },
    },
}

local compositor = {}

---@return string?
function compositor.name()
    local workspaces = mantle.workspaces:get()
    return workspaces and workspaces.compositor or nil
end

---@return boolean
function compositor.is_niri()
    return compositor.name() == "niri"
end

---@return boolean
function compositor.is_hyprland()
    return compositor.name() == "hyprland"
end

---@param verb "logout"|"displays_on"|"displays_off"
---@return boolean ran
function compositor.detach(verb)
    local name = compositor.name()
    local command = name and COMMANDS[name] and COMMANDS[name][verb]
    if command == nil then
        log.warn(("no `%s` command for compositor %s; nothing ran"):format(verb, tostring(name)))
        return false
    end
    process.detach(command.cmd, command.args)
    return true
end

return compositor
