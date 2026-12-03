-- Minimap data model and cross-workspace drag state for both Niri and Hyprland.
-- ponytail: `mantle.windows` does not expose window position/size (#180) or process `pid`, so window
-- slots follow backend order and terminal agent-status dots are omitted. Upgrade: sort by geometry
-- once #180 lands.
-- ponytail: `mantle.windows` / `mantle.workspaces` lack Niri `move_column_to_index` and
-- `move_workspace_to_index`, so dragging moves windows across workspaces via `move_to_workspace`
-- only (no intra-row column reorder or workspace row reorder). Upgrade: wire once engine adds them.
local util = require("lib.util")
local theme = require("config.theme")

local M = {}

---@class MinimapWindow
---@field id string
---@field workspace_id string
---@field app_id string
---@field title string
---@field focused boolean
---@field urgent boolean
---@field icon string
---@field glyph string

---@class MinimapWorkspaceRow
---@field id string
---@field output string
---@field number? integer
---@field name? string
---@field ordinal integer
---@field active boolean
---@field urgent boolean
---@field populated boolean
---@field is_last boolean
---@field creation? boolean Pond's creation row (`NiriMsg.qml:420-453`): the trailing empty workspace.
---@field output_empty? boolean No windows on the whole output.
---@field windows MinimapWindow[]

-- Shared drag state across sidebar outputs.
-- The dragged source slot hides with `opacity = 0` rather than `visible = false` to avoid
-- terminating its active `on_drag` handler mid-gesture (engine issue #218).
---@type StateSignal<MinimapWindow|false>
M.drag_window = state("pond_minimap_drag_window", false)
M.drag_target = state("pond_minimap_drag_target", "")
M.drag_output = state("pond_minimap_drag_output", "")
M.drag_pos = state("pond_minimap_drag_pos", { x = -200, y = -200 })

M.is_dragging = M.drag_window:map(function(win)
    return win ~= false and win ~= nil
end)

local function fallback_glyph(app_id, title)
    local raw = (app_id ~= nil and app_id ~= "" and app_id) or (title ~= nil and title ~= "" and title) or "?"
    local segment = raw:match("([^.]+)$") or raw
    return string.upper(segment:sub(1, 1))
end

local function find_output(workspaces, output_name)
    local outputs = workspaces and workspaces.outputs or {}
    if output_name and output_name ~= "" then
        for _, out in ipairs(outputs) do
            if out.name == output_name then
                return out
            end
        end
    end
    return outputs[1]
end

--- Build per-output workspace rows with grouped, icon-resolved windows.
---@param output_name string
---@return Signal<MinimapWorkspaceRow[]>
function M.rows_for(output_name)
    return computed({ mantle.workspaces, mantle.windows, mantle.applications }, function(workspaces, windows, apps)
        if workspaces == nil then
            return {}
        end
        local out = find_output(workspaces, output_name)
        if out == nil then
            return {}
        end

        local by_ws = {}
        for _, win in ipairs((windows and windows.windows) or {}) do
            local ws_id = win.workspace_id
            if ws_id ~= nil and ws_id ~= "" then
                local bucket = by_ws[ws_id]
                if not bucket then
                    bucket = {}
                    by_ws[ws_id] = bucket
                end
                local entry = util.app_entry(apps, win.app_id)
                bucket[#bucket + 1] = {
                    id = win.id,
                    workspace_id = ws_id,
                    app_id = win.app_id or "",
                    title = win.title or "",
                    focused = win.focused == true,
                    urgent = win.urgent == true,
                    icon = (entry and entry.icon) or "",
                    glyph = fallback_glyph(win.app_id, win.title),
                }
            end
        end

        local rows = {}
        local all_populated = true
        for index, ws in ipairs(out.workspaces or {}) do
            local list = by_ws[ws.id] or {}
            local populated = ws.populated == true or #list > 0
            if not populated then
                all_populated = false
            end
            rows[#rows + 1] = {
                id = ws.id,
                output = out.name,
                number = ws.number,
                name = ws.name,
                ordinal = index,
                active = out.active_workspace == ws.id,
                urgent = ws.urgent == true,
                populated = populated,
                is_last = false,
                windows = list,
            }
        end

        -- Hyprland omits empty workspaces except the active one; append one creation row using
        -- the highest workspace number across all outputs so multi-monitor numbers never collide.
        if workspaces.compositor == "hyprland" and (#rows == 0 or all_populated) then
            local highest_number = 0
            for _, candidate in ipairs(workspaces.outputs or {}) do
                for _, ws in ipairs(candidate.workspaces or {}) do
                    if ws.number and ws.number > highest_number then
                        highest_number = ws.number
                    end
                end
            end
            local next_num = highest_number + 1
            rows[#rows + 1] = {
                id = tostring(next_num),
                output = out.name,
                number = next_num,
                name = nil,
                ordinal = #rows + 1,
                active = false,
                urgent = false,
                populated = false,
                is_last = false,
                windows = {},
            }
        end

        local output_empty = not util.find(rows, function(row) return #row.windows > 0 end)
        for _, row in ipairs(rows) do
            row.output_empty = output_empty
        end
        if #rows > 0 then
            local last = rows[#rows]
            last.is_last = true
            last.creation = #last.windows == 0
        end

        return rows
    end, {})
end

--- Surface-local geometry signal key for a workspace row.
---@param output_name string
---@param workspace_id string
function M.row_geometry(output_name, workspace_id)
    return geometry("pond_minimap_row_" .. output_name .. "_" .. workspace_id)
end

---@param win MinimapWindow
---@param output_name string
---@param cx number
---@param cy number
function M.begin_drag(win, output_name, cx, cy)
    local half = theme.workspace.control_size / 2
    M.drag_window:set(win)
    M.drag_output:set(output_name)
    M.drag_target:set(win.workspace_id)
    M.drag_pos:set({ x = cx - half, y = cy - half })
end

---@param rows MinimapWorkspaceRow[]
---@param output_name string
---@param cx number
---@param cy number
function M.update_drag(rows, output_name, cx, cy)
    local half = theme.workspace.control_size / 2
    M.drag_pos:set({ x = cx - half, y = cy - half })

    local best_id, best_dist = "", math.huge
    for _, row_data in ipairs(rows or {}) do
        local geom = M.row_geometry(output_name, row_data.id):get()
        if geom and geom.width and geom.width > 0 and geom.height and geom.height > 0 then
            local row_cy = geom.y + geom.height / 2
            local dy = math.abs(cy - row_cy)
            if cx >= geom.x - 16 and cx <= geom.x + geom.width + 16
                and dy <= theme.workspace.row_pitch * 0.65
                and dy < best_dist
            then
                best_dist = dy
                best_id = row_data.id
            end
        end
    end
    M.drag_target:set(best_id)
end

function M.cancel_drag()
    M.drag_window:set(false)
    M.drag_target:set("")
    M.drag_output:set("")
    M.drag_pos:set({ x = -200, y = -200 })
end

--- Finish a window drag or click.
---@param win MinimapWindow
---@param dragged boolean
---@param released_on_source boolean
function M.end_drag(win, dragged, released_on_source)
    if not dragged then
        if released_on_source then
            mantle.windows:focus(win.id)
        end
        return
    end
    local target = M.drag_target:get()
    M.cancel_drag()
    if target ~= nil and target ~= "" and target ~= win.workspace_id then
        mantle.windows:move_to_workspace(win.id, target)
    elseif released_on_source then
        mantle.windows:focus(win.id)
    end
end

-- Clear any drag interrupted by a shell reload so exclusive keyboard / ghost cannot stay stuck.
M.cancel_drag()

return M
