-- Pond sidebar workspace minimap (`minimap/Map.qml`, `WindowIcon.qml`, `PlusButton.qml`).
-- Supports both Niri and Hyprland via `lib/minimap.lua` (`mantle.workspaces` + `mantle.windows`).
-- Cross-workspace window drag hides the dragged slot with `opacity = 0` to avoid engine issue #218.
local theme = require("config.theme")
local icons = require("config.icons")
local ui_state = require("lib.ui_state")
local minimap = require("lib.minimap")
local card = require("components.card")
local util = require("lib.util")
local displays = require("lib.displays")

local DRAG_THRESHOLD = 6
-- Shared by every sidebar: Pond keeps `openDisplays` per map, but only the first sidebar has sections.
local open_displays = state("pond_minimap_open_displays", {})
-- Outputs whose collapsed strip already follows the active workspace.
local revealing = {}

-- Pond eases a collapsed row only once fully collapsed (`Map.qml:730-731`), so rows built while
-- hidden snap into place on reveal.
local collapsed_settled = computed({
    ui_state.sidebar_expanded,
    delay(ui_state.sidebar_expanded, theme.sidebar.collapse.swap + theme.sidebar.collapse.height.duration),
}, function(exp, was)
    return not exp and not was
end)
local switch_motion = { duration = theme.sidebar.workspace_switch_duration, easing = "out_cubic" }
local pill_motion = collapsed_settled:map(function(on)
    return on and { background = switch_motion, height = switch_motion } or { background = switch_motion }
end)
local number_motion = collapsed_settled:map(function(on)
    return on and { opacity = switch_motion } or nil
end)

-- Classic themes dim the glyph to 0.9 until hovered (`WindowIcon.qml:66`).
local glyph_fade = { opacity = { duration = theme.sidebar.hover_duration, easing = "out_cubic" } }

local function window_icon_glyph(win, size, opacity)
    if win.icon ~= "" then
        return icon {
            name = win.icon,
            size = size,
            opacity = opacity,
            align_h = "center",
            align_v = "center",
            animate = glyph_fade,
        }
    end
    return text {
        content = win.glyph,
        font = theme.font.body,
        font_size = theme.font.xs,
        font_weight = 600,
        foreground = theme.color("sidebarForeground"),
        opacity = opacity,
        align_h = "center",
        align_v = "center",
        animate = glyph_fade,
    }
end

-- Classic themes hide a slot's placeholder dot during a drag (`Map.qml:406`).
local slot_dots = computed({ minimap.is_dragging, theme.translucent }, function(dragging, translucent)
    return translucent or not dragging
end)

local function window_circle(win, output, rows_sig, control_size, draggable)
    local slot_hover = hover("pond_win_" .. output .. "_" .. win.id)

    local background = computed({ slot_hover, theme.current }, function(hovered, palette)
        return hovered and palette.workspaceControlHover or theme.with_opacity(palette.workspaceControlHover, 0)
    end)

    local border_width = slot_hover:map(function(hovered)
        return hovered and 0 or theme.sidebar.stroke_width
    end)

    -- Keep node mounted and hittable while dragged (`opacity = 0`) so `on_drag` survives (#218).
    local slot_opacity = minimap.drag_window:map(function(dragged)
        return (dragged and dragged.id == win.id) and 0 or 1
    end)

    local on_drag_fn = nil
    local on_click_fn = nil
    if draggable then
        local start_x, start_y = 0, 0
        local armed = false
        on_drag_fn = function(box, pointer, phase)
            local cx, cy = box.x + pointer.x, box.y + pointer.y
            if phase == "start" then
                start_x, start_y = cx, cy
                armed = false
            elseif phase == "move" then
                local dx, dy = cx - start_x, cy - start_y
                if not armed and math.sqrt(dx * dx + dy * dy) >= DRAG_THRESHOLD then
                    armed = true
                    minimap.begin_drag(win, output, cx, cy)
                end
                if armed then
                    minimap.update_drag(rows_sig:get(), output, cx, cy)
                end
            elseif phase == "end" then
                local on_source = cx >= box.x and cx <= box.x + box.width
                    and cy >= box.y and cy <= box.y + box.height
                local was_armed = armed
                armed = false
                minimap.end_drag(win, was_armed, on_source)
            end
        end
    else
        on_click_fn = function()
            mantle.windows:focus(win.id)
        end
    end

    return rect {
        id = "win_" .. win.id,
        width = control_size,
        height = control_size,
        radius = control_size / 2,
        background = background,
        border_width = border_width,
        border_color = theme.color("workspaceIconOutline"),
        opacity = slot_opacity,
        hover = slot_hover,
        cursor = draggable and minimap.is_dragging:map(function(d)
            return d and "grabbing" or "pointer"
        end) or "pointer",
        accessible_name = win.title ~= "" and win.title or win.app_id,
        on_drag = on_drag_fn,
        on_click = on_click_fn,
        animate = {
            background = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
        },
        children = {
            window_icon_glyph(win, theme.workspace.icon_size,
                computed({ slot_hover, theme.translucent }, function(hovered, translucent)
                    return (hovered or translucent) and 1 or 0.9
                end)),
        },
    }
end

local function plus_slot(ws, output, row_hover, is_empty_active, is_drop_target)
    local btn_hover = hover("pond_plus_" .. output .. "_" .. ws.id)

    -- An output with no windows shows its creation row's `+` unhovered (`Map.qml:369-371`).
    local invite = ws.creation and ws.output_empty
    local revealed = computed({ row_hover, minimap.is_dragging }, function(hovered, dragging)
        return (hovered or invite) and not dragging
    end)

    local plus_bg = computed({ btn_hover, theme.current }, function(hovered, palette)
        return hovered and palette.workspaceControlHover or theme.transparent
    end)

    return rect {
        width = theme.workspace.control_size,
        height = theme.workspace.control_size,
        children = {
            -- Active empty workspace ring on slot 1 (`Map.qml:393-401`).
            rect {
                width = theme.workspace.control_size,
                height = theme.workspace.control_size,
                radius = theme.workspace.control_size / 2,
                visible = is_drop_target:map(function(drop)
                    return is_empty_active and not drop
                end),
                background = theme.color("workspaceLauncherActive"),
                border_width = theme.sidebar.stroke_width,
                border_color = theme.color("workspaceActiveRing"),
                hittable = false,
            },
            -- Placeholder dot when not hovered and not empty-active.
            rect {
                width = theme.workspace.placeholder_dot_size,
                height = theme.workspace.placeholder_dot_size,
                radius = theme.workspace.placeholder_dot_size / 2,
                align_h = "center",
                align_v = "center",
                visible = computed({ is_drop_target, slot_dots }, function(drop, shown)
                    return shown and not is_empty_active and not drop
                end),
                opacity = revealed:map(function(show)
                    return show and 0 or 1
                end),
                background = theme.color("workspacePlaceholderColor"),
                hittable = false,
                animate = {
                    opacity = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
                },
            },
            -- Drop target circle while dragging a window over this row.
            rect {
                width = theme.workspace.control_size,
                height = theme.workspace.control_size,
                radius = theme.workspace.control_size / 2,
                visible = is_drop_target,
                background = theme.color("workspaceDropFill"),
                border_width = 1,
                border_color = theme.color("workspaceDropStroke"),
                border_dash = theme.translucent:map(function(t)
                    return t and {} or { 3, 3 }
                end),
                hittable = false,
            },
            -- Hover `+` launcher button (`PlusButton.qml`).
            rect {
                width = theme.workspace.control_size,
                height = theme.workspace.control_size,
                radius = theme.workspace.control_size / 2,
                opacity = revealed:map(function(show)
                    return show and 1 or 0
                end),
                scale = revealed:map(function(show)
                    return show and 1 or 0.65
                end),
                hittable = revealed,
                hover = btn_hover,
                background = plus_bg,
                border_width = btn_hover:map(function(hovered)
                    return hovered and 0 or theme.sidebar.stroke_width
                end),
                border_color = theme.color("workspaceIconOutline"),
                accessible_name = "Open launcher on workspace",
                on_click = function()
                    mantle.workspaces:focus(ws.id)
                    ui_state.open_modal("launcher")
                end,
                animate = {
                    opacity = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
                    scale = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
                    background = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
                },
                children = {
                    image {
                        source = icons.asset.nav_plus,
                        width = theme.workspace.icon_size,
                        height = theme.workspace.icon_size,
                        fit = "contain",
                        align_h = "center",
                        align_v = "center",
                    },
                },
            },
        },
    }
end

local function placeholder_dot_cell(shown)
    return rect {
        width = theme.workspace.control_size,
        height = theme.workspace.control_size,
        hittable = false,
        children = {
            rect {
                width = theme.workspace.placeholder_dot_size,
                height = theme.workspace.placeholder_dot_size,
                radius = theme.workspace.placeholder_dot_size / 2,
                align_h = "center",
                align_v = "center",
                visible = shown,
                background = theme.color("workspacePlaceholderColor"),
            },
        },
    }
end

local function placeholder_dot_row(index)
    local cells = {}
    for col = 1, theme.workspace.grid_columns do
        cells[col] = placeholder_dot_cell()
    end
    return row {
        id = "placeholder_row_" .. tostring(index),
        width = theme.sidebar.expanded_width,
        height = theme.workspace.control_size,
        padding = { left = theme.workspace.content_padding, right = theme.workspace.content_padding },
        spacing = theme.workspace.control_gap,
        margin = { left = theme.sidebar.outer_margin },
        hittable = false,
        children = cells,
    }
end

local function slice_windows(windows, cols)
    if #windows <= cols then
        return windows
    end
    local focused_idx = 1
    for i, win in ipairs(windows) do
        if win.focused then
            focused_idx = i
            break
        end
    end
    local start_idx = math.max(1, math.min(focused_idx - cols + 1, #windows - cols + 1))
    local sliced = {}
    for i = start_idx, math.min(#windows, start_idx + cols - 1) do
        sliced[#sliced + 1] = windows[i]
    end
    return sliced
end

local function expanded_workspace_row(ws, output, rows_sig, map_hover)
    local row_hover = hover("pond_ws_row_" .. output .. "_" .. ws.id)
    local cols = theme.workspace.grid_columns

    local is_drop_target = computed({ minimap.drag_window, minimap.drag_target, minimap.drag_output },
        function(dragged, target, drag_out)
            return dragged ~= false and dragged ~= nil
                and drag_out == output
                and target == ws.id
                and dragged.workspace_id ~= ws.id
        end)

    local indicator_bg = computed({ is_drop_target, theme.current }, function(drop, palette)
        if ws.active or drop then
            return palette.workspaceActiveIndicatorColor
        end
        return theme.with_opacity(palette.workspaceActiveIndicatorColor, 0)
    end)

    local visible_windows = slice_windows(ws.windows, cols)
    local slots = {}
    for _, win in ipairs(visible_windows) do
        slots[#slots + 1] = window_circle(win, output, rows_sig, theme.workspace.control_size, true)
    end
    if #slots < cols then
        local is_empty_active = #ws.windows == 0 and ws.active
        slots[#slots + 1] = plus_slot(ws, output, row_hover, is_empty_active, is_drop_target)
    end
    while #slots < cols do
        slots[#slots + 1] = placeholder_dot_cell(slot_dots)
    end

    -- Numbers show on hover, or during a drag in translucent themes (`Map.qml:40-42`).
    local number_revealed = computed({ map_hover, minimap.is_dragging, theme.translucent },
        function(hovered, dragging, translucent)
            return hovered or (dragging and translucent)
        end)

    local number_label = ws.number and tostring(ws.number) or tostring(ws.ordinal)
    -- Hover swaps the number for the drag handle (`Map.qml:536-559`).
    -- ponytail: no reorder on drag; neither the workspaces capability nor `lib/compositor.lua` moves
    -- a workspace. Upgrade: niri's `move-workspace-to-index` behind a compositor verb.
    local number_hover = hover("pond_ws_number_" .. output .. "_" .. ws.id)
    local number_text = text {
        content = number_label,
        font = theme.font.mono,
        font_size = theme.font.xs,
        font_weight = 500,
        letter_spacing = 0.11,
        foreground = theme.color("workspaceNumberText"),
        align_h = "center",
        align_v = "center",
    }
    local drag_handle = image { source = icons.asset.nav_drag_handle, width = 2, height = 10, align_h = "center", align_v = "center" }

    local children = {
        -- The whole card-width band focuses the workspace; the indicator insets 5 (`Map.qml:303-332`).
        rect {
            width = theme.sidebar.expanded_width,
            height = theme.workspace.row_pitch,
            margin = { left = theme.sidebar.outer_margin },
            geometry = minimap.row_geometry(output, ws.id),
            accessible_name = "Workspace " .. number_label,
            on_click = function()
                mantle.workspaces:focus(ws.id)
            end,
            children = {
                rect {
                    width = theme.sidebar.expanded_width - theme.workspace.active_indicator_inset * 2,
                    height = theme.workspace.row_pitch,
                    margin = { left = theme.workspace.active_indicator_inset },
                    radius = 10,
                    background = indicator_bg,
                    animate = {
                        background = { duration = theme.sidebar.workspace_switch_duration, easing = "out_cubic" },
                    },
                },
            },
        },
        -- 3-column window icon row.
        row {
            width = theme.sidebar.expanded_width,
            height = theme.workspace.control_size,
            margin = { left = theme.sidebar.outer_margin, top = theme.workspace.row_gap / 2 },
            padding = { left = theme.workspace.content_padding, right = theme.workspace.content_padding },
            spacing = theme.workspace.control_gap,
            children = slots,
        },
    }
    -- Pond numbers every row but an inactive creation row (`NiriMsg.qml:485-489`, `Map.qml:529`).
    if ws.active or not ws.creation then
        -- A 20 x 50 hit band holds the pill straddling the card edge (`Map.qml:524-567`).
        children[#children + 1] = rect {
            width = 20,
            height = theme.workspace.row_pitch,
            z = 10,
            visible = number_revealed,
            hover = number_hover,
            cursor = "grab",
            accessible_name = "Workspace " .. number_label,
            on_click = function()
                mantle.workspaces:focus(ws.id)
            end,
            children = {
                rect {
                    width = 14,
                    height = 20,
                    radius = 10,
                    margin = { left = 3 },
                    align_v = "center",
                    background = computed({ number_hover, minimap.is_dragging, theme.current },
                        function(hovered, dragging, palette)
                            return (hovered or (palette.translucent and dragging)) and
                                palette.workspaceNumberDragBackground
                                or palette.workspaceNumberBackground
                        end),
                    animate = {
                        background = { duration = theme.sidebar.hover_duration, easing = "out_cubic" },
                    },
                    children = number_hover:map(function(hovered)
                        return { hovered and drag_handle or number_text }
                    end),
                },
            },
        }
    end

    return rect {
        id = "ws_row_" .. ws.id,
        width = theme.sidebar.outer_margin + theme.sidebar.expanded_width,
        height = theme.workspace.row_pitch,
        hover = row_hover,
        children = children,
    }
end

local function collapsed_workspace_row(ws, output)
    local row_hover = hover("pond_ws_collapsed_" .. output .. "_" .. ws.id)
    local display_num = ws.number or ws.ordinal
    local num_text = display_num < 10 and ("0" .. tostring(display_num)) or tostring(display_num)

    local pill_bg = computed({ row_hover, theme.current }, function(hovered, palette)
        return (ws.active or hovered) and palette.workspaceCollapsedActive or theme.transparent
    end)

    -- Pond cap tops: 16 alone or over windows, 12 over dots (`Map.qml:715-824`).
    local has_dots = not ws.active and #ws.windows > 0
    local body_children = {
        text {
            id = "ws_num_" .. ws.id,
            content = num_text,
            font = theme.font.mono,
            font_size = theme.font.md,
            line_height = 1.0,
            foreground = theme.color("sidebarForeground"),
            opacity = ws.active and 1 or 0.5,
            align_h = "center",
            animate = number_motion,
        },
    }

    if ws.active and #ws.windows > 0 then
        local win_nodes = {}
        for i, win in ipairs(ws.windows) do
            win_nodes[i] = window_circle(win, output, nil, theme.workspace.collapsed_control_size, false)
        end
        body_children[#body_children + 1] = column {
            spacing = theme.workspace.collapsed_control_gap,
            align_h = "center",
            margin = { top = 10 },
            children = win_nodes,
        }
    elseif has_dots then
        local dots = {}
        local dot_count = math.min(4, #ws.windows)
        for i = 1, dot_count do
            local win = ws.windows[i]
            dots[i] = rect {
                width = 4,
                height = 4,
                radius = 2,
                background = win.urgent and theme.color("accent") or theme.color("sidebarForeground"),
                opacity = win.urgent and 1 or 0.65,
            }
        end
        body_children[#body_children + 1] = row {
            spacing = 2,
            align_h = "center",
            margin = { top = 2 },
            children = dots,
        }
    end

    local parts = {
        rect {
            id = "ws_pill_" .. ws.id,
            width = theme.sidebar.collapsed_width - 8,
            height = (ws.active and #ws.windows > 0)
                and theme.workspace.collapsed_header_height + #ws.windows * theme.workspace.collapsed_control_pitch
                - theme.workspace.collapsed_control_gap + 4
                or 41,
            padding = { top = has_dots and 10 or 14 },
            radius = 12,
            align_h = "center",
            background = pill_bg,
            hover = row_hover,
            accessible_name = "Workspace " .. num_text,
            on_click = function()
                mantle.workspaces:focus(ws.id)
            end,
            clip = "box",
            animate = pill_motion,
            children = {
                column {
                    width = "fill",
                    children = body_children,
                },
            },
        },
    }

    if not ws.is_last then
        parts[#parts + 1] = rect {
            width = 16,
            height = 1,
            margin = { top = 3, bottom = 4 },
            align_h = "center",
            background = theme.color("sidebarDivider"),
        }
    end

    return column {
        id = "ws_col_" .. ws.id,
        width = theme.sidebar.collapsed_width,
        align_h = "center",
        children = parts,
    }
end

local M = {}

---@param output string
---@return Node
function M.card(output)
    local rows_sig = minimap.rows_for(output)
    local map_hover = hover("pond_minimap_" .. output)
    local collapsed_scroll = scroll("pond_minimap_collapsed_scroll_" .. output)

    -- The first sidebar also lists outputs without one, under "Display N" headers (`Map.qml:28-31`).
    local pinned = computed({ displays.sidebars, displays.order }, function(sidebars, names)
        local has = {}
        for _, name in ipairs(sidebars) do
            has[name] = true
        end
        return sidebars[1] == output and util.filter(names, function(name) return not has[name] end) or {}
    end, {})
    local headed = pinned:map(function(names) return #names > 0 end)

    -- `Map.qml:183-222`: own section open by default, the others closed.
    local function open_of(name)
        return computed({ open_displays, headed }, function(open, has_header)
            local on = open[name]
            if on == nil then
                on = name == output
            end
            return on or (name == output and not has_header)
        end)
    end

    local function header(name, shown)
        local header_hover = hover("pond_minimap_display_" .. output .. "_" .. name)
        local open = open_of(name)
        return row {
            width = theme.sidebar.expanded_width,
            height = open:map(function(on) return on and 28 or 40 end),
            margin = { left = theme.sidebar.outer_margin },
            -- Pond pins the chevron at y 12 and the caps at y 15 in both heights (`Map.qml:189-208`).
            padding = { left = 12, right = 12, top = 12 },
            visible = shown,
            hover = header_hover,
            cursor = "pointer",
            accessible_name = "Display " .. name,
            on_click = function()
                open_displays:set(util.with(open_displays:get(), name, not open:get()))
            end,
            children = {
                text {
                    width = "fill",
                    content = displays.order:map(function(names)
                        for index, entry in ipairs(names) do
                            if entry == name then
                                return "Display " .. index
                            end
                        end
                        return "Display"
                    end),
                    font = theme.font.body,
                    font_size = 13,
                    font_weight = 500,
                    margin = { top = 1 },
                    foreground = theme.color("sidebarForeground"),
                    opacity = header_hover:map(function(on) return on and 1 or 0.7 end),
                },
                image {
                    source = icons.asset.appearance_chevron,
                    width = 16,
                    height = 16,
                    rotate = open:map(function(on) return on and 180 or 0 end),
                },
            },
        }
    end

    local function grid(rows, name)
        local pad_rows = rows:map(function(list)
            local out = {}
            for i = 1, math.max(0, theme.workspace.grid_min_rows - #list) do
                out[i] = i
            end
            return out
        end)
        return column {
            width = "fill",
            visible = open_of(name),
            padding = { top = theme.workspace.row_gap / 2, bottom = theme.workspace.row_gap / 2 },
            children = {
                list {
                    direction = "vertical",
                    width = "fill",
                    items = rows,
                    key = function(ws)
                        return ws.id
                    end,
                    each = function(ws)
                        return expanded_workspace_row(ws, output, rows, map_hover)
                    end,
                },
                list {
                    direction = "vertical",
                    width = "fill",
                    visible = pad_rows:map(function(items)
                        return #items > 0
                    end),
                    spacing = theme.workspace.row_gap,
                    margin = { top = theme.workspace.row_gap / 2 },
                    items = pad_rows,
                    key = function(index)
                        return "pad_" .. tostring(index)
                    end,
                    each = placeholder_dot_row,
                },
            },
        }
    end

    -- Expanded wrapper spans `outer_margin + expanded_width` so workspace number pills can straddle
    -- the card's left edge without being clipped.
    local expanded_layer = rect {
        width = theme.sidebar.outer_margin + theme.sidebar.expanded_width,
        visible = ui_state.sidebar_shown,
        hover = map_hover,
        children = {
            -- Background card sitting at `x = outer_margin` (10px).
            card {
                id = "pond_minimap_bg_" .. output,
                width = theme.sidebar.expanded_width,
                height = "fill",
                min_height = theme.workspace.grid_min_height,
                margin = { left = theme.sidebar.outer_margin },
                radius = theme.translucent:map(function(t)
                    return t and 12 or theme.sidebar.card_radius
                end),
                -- Rows sit above the card, so the layer's hover tints it, as does a window drag (`Map.qml:86-87`).
                tinted = computed({ map_hover, minimap.is_dragging }, function(hovered, dragging)
                    return hovered or dragging
                end),
            },
            -- Interactive workspace rows + placeholder dot rows layered over the card.
            column {
                width = "fill",
                children = {
                    header(output, headed),
                    grid(rows_sig, output),
                    list {
                        direction = "vertical",
                        width = "fill",
                        items = pinned,
                        key = function(name)
                            return name
                        end,
                        each = function(name)
                            return column {
                                width = "fill",
                                children = {
                                    rect {
                                        width = theme.sidebar.expanded_width - 24,
                                        height = 1,
                                        margin = { left = theme.sidebar.outer_margin + 12 },
                                        background = theme.color("sidebarDivider"),
                                    },
                                    header(name, true),
                                    grid(minimap.rows_for(name), name),
                                },
                            }
                        end,
                    },
                },
            },
        },
    }

    -- Collapsed strip: as tall as the stacks leave free, scrolled to the active workspace (`Map.qml:652-668`).
    -- The strip's own height is in the top stack's, so it cancels out.
    local strip_geo = geometry("pond_minimap_strip_" .. output)
    local strip_max = computed(
        { geometry("pond_sidebar_top_" .. output), geometry("pond_sidebar_bottom_" .. output), strip_geo },
        function(top, bottom, strip)
            if not (top and bottom and strip) or bottom.height == 0 then
                return 512
            end
            return math.max(56, bottom.y - theme.sidebar.card_gap - top.y - (top.height - strip.height))
        end, 512)
    if not revealing[output] then
        revealing[output] = true
        -- Keyed on the height too, so a resize reveals again; once now for a reload.
        local follow = computed({ rows_sig, strip_max, ui_state.sidebar_shown }, function(rows, max, exp)
            for index, ws in ipairs(rows) do
                if ws.active and not exp then
                    return index .. ":" .. max
                end
            end
            return ""
        end, "")
        local function reveal(key)
            local index = tonumber(key:match("^%d+"))
            if index then
                collapsed_scroll:reveal(index)
            end
        end
        follow:on_change(reveal)
        reveal(follow:get())
    end

    -- Collapsed numbered strip card (48px wide, placed at `x = outer_margin`).
    local collapsed_layer = card {
        id = "pond_minimap_collapsed_" .. output,
        width = theme.sidebar.collapsed_width,
        margin = { left = theme.sidebar.outer_margin },
        padding = { top = 4, bottom = 4 },
        visible = ui_state.sidebar_shown:map(function(exp)
            return not exp
        end),
        child = list {
            direction = "vertical",
            width = "fill",
            max_height = strip_max,
            geometry = strip_geo,
            scroll = collapsed_scroll,
            items = rows_sig,
            key = function(ws)
                return ws.id
            end,
            each = function(ws)
                return collapsed_workspace_row(ws, output)
            end,
        },
    }

    return rect {
        id = "pond_minimap_host_" .. output,
        children = { expanded_layer, collapsed_layer },
    }
end

--- Floating lifted window circle shown while dragging across workspaces.
---@param output string
---@return Node
function M.drag_ghost(output)
    local visible = computed({ minimap.drag_window, minimap.drag_output }, function(win, drag_out)
        return win ~= false and win ~= nil and drag_out == output
    end)

    return rect {
        id = "pond_minimap_ghost_" .. output,
        width = theme.workspace.control_size,
        height = theme.workspace.control_size,
        radius = theme.workspace.control_size / 2,
        z = 100,
        hittable = false,
        visible = visible,
        translate = minimap.drag_pos,
        background = theme.color("workspaceDragBackground"),
        border_width = theme.sidebar.stroke_width,
        border_color = theme.color("accent"),
        shadows = theme.translucent:map(function(translucent)
            return translucent and theme.control_shadows or theme.lift_shadows
        end),
        -- Translucent themes shrink the lifted glyph to 13.9 px (`Theme.qml`, `workspaceDragGlyphScale`).
        children = computed({ minimap.drag_window, theme.translucent }, function(win, translucent)
            if not win then
                return {}
            end
            return { window_icon_glyph(win, translucent and theme.workspace.drag_glyph_size or theme.workspace.icon_size) }
        end),
    }
end

return M
