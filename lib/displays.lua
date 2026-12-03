-- Which outputs carry a sidebar (`Displays.qml`). `store.sidebar_outputs` maps a connector to
-- `true`/`false`; an unlisted one has a sidebar only when it is the primary, and with none enabled
-- the first output keeps one, so the only sidebar never hides.
-- ponytail: primary is the first connector by name, Pond's fallback; Pond prefers niri's
-- `focus-at-startup` output. Upgrade: read it once the engine reports a primary output.
local store = require("lib.store")
local util = require("lib.util")

local M = {}

-- Connector names, primary first, as `Displays.order`; "Display N" is a name's place here.
M.order = mantle.screens:map(function(screens)
    local names = {}
    for _, screen in ipairs(screens or {}) do
        names[#names + 1] = screen.name
    end
    table.sort(names)
    return names
end)

M.sidebars = computed({ M.order, store.sidebar_outputs }, function(names, saved)
    local enabled = {}
    for index, name in ipairs(names) do
        local on = (saved or {})[name]
        if on == true or (on == nil and index == 1) then
            enabled[#enabled + 1] = name
        end
    end
    return #enabled > 0 and enabled or { names[1] }
end, {})

local focused = mantle.workspaces:map(function(workspaces)
    local entry = workspaces and util.find(workspaces.outputs or {}, function(out)
        return out.focused_workspace ~= nil
    end)
    return entry and entry.name or ""
end, "")

-- The sidebar the focused output's popups belong to (`Displays.sidebarFor`).
M.target = computed({ M.sidebars, focused }, function(sidebars, name)
    return util.find(sidebars, function(entry) return entry == name end) or sidebars[1] or ""
end, "")

---@param name string
function M.has_sidebar(name)
    return M.sidebars:map(function(sidebars)
        return util.find(sidebars, function(entry) return entry == name end) ~= nil
    end)
end

-- `shown`, on `name` only while it is the target sidebar's output; as is without a name.
---@param name? string
---@param shown Signal<boolean>
function M.on_target(name, shown)
    return name and computed({ shown, M.target }, function(on, target)
        return on and target == name
    end, false) or shown
end

-- `output` is structural, so a surface that follows the choice is one panel per connector, shown
-- by a signal; an output change re-evaluates the config. `build(nil)` stands in while no output is
-- known (`mantle check`, boot).
---@param build fun(output?: string): Surface
---@return Surface[]
function M.each_output(build)
    local surfaces = {}
    for _, screen in ipairs(mantle.screens:get() or {}) do
        surfaces[#surfaces + 1] = build(screen.name)
    end
    return #surfaces > 0 and surfaces or { build(nil) }
end

-- `mantle call sidebar.outputs DP-1 HDMI-A-1`: those outputs get a sidebar, every other none.
-- No names returns to the primary rule.
action("sidebar.outputs", function(...)
    local chosen = {}
    for _, name in ipairs(M.order:get()) do
        chosen[name] = false
    end
    for _, name in ipairs({ ... }) do
        chosen[name] = true
    end
    store:set("sidebar_outputs", select("#", ...) > 0 and chosen or {})
    return M.sidebars:get()
end)

return M
