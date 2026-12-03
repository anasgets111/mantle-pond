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

local util = require("lib.util")
local ui_state = require("lib.ui_state")
local minimap = require("lib.minimap")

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

-- The focused workspace's id, and whether a window sits there. Hyprland can focus a workspace it has
-- not listed yet: unlisted is empty.
---@param workspaces WorkspacesState?
---@return string?, boolean
local function focused_workspace(workspaces)
    for _, out in ipairs(workspaces and workspaces.outputs or {}) do
        if out.focused_workspace then
            local entry = util.find(out.workspaces or {}, function(candidate)
                return candidate.id == out.focused_workspace
            end)
            return out.focused_workspace, entry ~= nil and entry.populated
        end
    end
    return nil, false
end

-- Pond's `NiriMsg.qml:254-258,297-301`: focusing an empty workspace opens the launcher; a window
-- landing there, or the overview opening, closes the launcher it opened.
local opened_launcher = false
ui_state.on_modal_close("launcher", function()
    opened_launcher = false
end)
mantle.workspaces:on_change(function(workspaces, previous)
    local id, populated = focused_workspace(workspaces)
    if opened_launcher and (workspaces.overview_open or populated) then
        return ui_state.active_modal:set("")
    end
    local before = focused_workspace(previous)
    if id == nil or before == nil or id == before or populated or workspaces.overview_open
        or minimap.is_dragging:get() or ui_state.active_modal:get() ~= "" then
        return
    end
    ui_state.active_modal:set("launcher")
    opened_launcher = true
end)

return compositor
