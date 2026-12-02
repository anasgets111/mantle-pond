-- Pond clipboard (Vicinae in Pond's screenshots): serif search masthead, history grouped by
-- Today/Yesterday/Earlier on the left, the selected entry's full text or image on the right.
-- Up/Down select, Enter copies and closes, Ctrl+D deletes; Wipe asks once more before clearing.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local ui_state = require("lib.ui_state")
local clipboard = require("lib.clipboard")
local modal = require("components.modal")
local text_button = require("components.text_button")
local search_masthead = require("components.search_masthead")

local KIND = "clipboard"
local C = theme.clipboard
local SCROLL = scroll("pond_clipboard_list")
local KIND_GLYPH = { text = icons.clip_text, link = icons.clip_link, image = icons.clip_image }

local query = state("pond_clipboard_query", "")
local selected_id = state("pond_clipboard_selected", "")
local confirm_wipe = state("pond_clipboard_wipe", false)
local search_focus = focus_target("pond_clipboard_search")
local showing = ui_state.modal_showing(KIND)

local matches = computed({ clipboard.entries, query }, function(entries, text)
    local needle = util.trim(text):lower()
    if needle == "" then
        return entries
    end
    return util.filter(entries, function(entry)
        return entry.label:lower():find(needle, 1, true) ~= nil
    end)
end, {})

-- Headers and rows in one list, so the groups scroll with their entries.
local bounds = util.today:map(clipboard.day_bounds)
local rows = computed({ matches, bounds }, function(entries, days)
    local out, last = {}, nil
    for _, entry in ipairs(entries) do
        local group = clipboard.group_of(entry.seen, days)
        if group ~= last then
            out[#out + 1] = { header = group }
            last = group
        end
        out[#out + 1] = { entry = entry }
    end
    return out
end, {})

local selected = computed({ selected_id, matches }, function(id, entries)
    return util.find(entries, function(entry) return entry.id == id end) or entries[1]
end)

-- Entries fill on open, so the first selection loads too.
selected:on_change(function(entry)
    if showing:get() then
        clipboard.load_preview(entry)
    end
end)

ui_state.on_modal_close(KIND, function()
    query:set("")
    selected_id:set("")
    confirm_wipe:set(false)
    search_focus:set_text("")
end)

local function close()
    ui_state.close_modal(KIND)
end

local function copy(entry)
    if entry then
        clipboard.copy(entry.id)
        close()
    end
end

local function row_index(id)
    for index, item in ipairs(rows:get()) do
        if item.entry and item.entry.id == id then
            return index
        end
    end
end

local function move(step)
    local entries = matches:get()
    local current = selected:get()
    for index, entry in ipairs(entries) do
        if current and entry.id == current.id and entries[index + step] then
            local target = entries[index + step]
            selected_id:set(target.id)
            SCROLL:reveal(row_index(target.id) or 1)
            return
        end
    end
end

local function dim_text(content, size, opts)
    local node = {
        content = content,
        font_size = size,
        foreground = theme.color("text"),
        opacity = theme.dialog.meta_opacity,
    }
    for key, value in pairs(opts or {}) do
        node[key] = value
    end
    return text(node)
end

local function entry_row(item)
    if item.header then
        return rect {
            width = "fill",
            height = C.group_height,
            padding = { left = theme.dialog.gap, top = C.group_top },
            children = { dim_text(item.header, theme.font.sm) },
        }
    end
    local entry = item.entry
    local on = selected:map(function(current)
        return current ~= nil and current.id == entry.id
    end)
    local row_hover = hover("pond_clip_row_" .. entry.id)
    return row {
        width = "fill",
        height = C.row_height,
        radius = C.row_radius,
        padding = { left = theme.dialog.gap, right = theme.dialog.gap },
        spacing = theme.dialog.gap,
        background = computed({ theme.current, on, row_hover }, function(palette, is_on, hovered)
            return is_on and palette.controlHover or hovered and palette.rowHover or theme.transparent
        end),
        animate = { background = { duration = theme.modal.hover_duration, easing = "out_cubic" } },
        hover = row_hover,
        cursor = "pointer",
        accessible_name = entry.label,
        on_click = function(_, button)
            if button == "left" then
                selected_id:set(entry.id)
            end
        end,
        children = {
            text {
                content = KIND_GLYPH[entry.kind],
                width = C.icon,
                align_v = "center",
                font_size = C.icon,
                foreground = theme.color("text"),
            },
            text {
                content = entry.label,
                width = "fill",
                align_v = "center",
                elide = "end",
                max_lines = 1,
                font_size = theme.font.md,
                font_weight = 500,
                foreground = theme.color("text"),
            },
        },
    }
end

local entry_list = list {
    width = "fill",
    height = "fill",
    scroll = SCROLL,
    items = rows,
    key = function(item)
        return item.header and ("h:" .. item.header) or item.entry.id
    end,
    each = entry_row,
}

local empty_text = computed({ clipboard.status, clipboard.entries, matches }, function(status, all, shown)
    if status == "missing" then
        return "cliphist is not installed"
    elseif status == "error" then
        return "Couldn't read clipboard history"
    elseif #all == 0 then
        return status == "ready" and "Clipboard history is empty" or "Loading…"
    end
    return #shown == 0 and "No matches" or ""
end, "Loading…")
local has_rows = empty_text:map(function(message)
    return message == ""
end)

local preview = clipboard.preview
local preview_path = computed({ preview, selected }, function(shown, entry)
    return entry and shown.id == entry.id and shown.path or ""
end)
local preview_text = computed({ preview, selected }, function(shown, entry)
    if not entry or entry.kind == "image" then
        return ""
    end
    return shown.id == entry.id and shown.text or entry.preview
end)
local is_image = selected:map(function(entry)
    return entry ~= nil and entry.kind == "image"
end)

local preview_pane = column {
    width = "fill",
    height = "fill",
    padding = { left = theme.dialog.inset, right = theme.dialog.inset, top = theme.dialog.gap, bottom = theme.dialog.inset },
    spacing = theme.dialog.gap,
    visible = has_rows,
    children = {
        rect {
            width = "fill",
            height = "fill",
            children = {
                image {
                    id = "pond_clip_preview_image",
                    width = "fill",
                    height = "fill",
                    source = preview_path,
                    fit = "contain",
                    async = true,
                    radius = C.preview_radius,
                    visible = is_image,
                },
                text {
                    content = preview_text,
                    width = "fill",
                    wrap = "word",
                    max_lines = 14,
                    elide = "end",
                    font_size = theme.font.md,
                    foreground = theme.color("text"),
                    visible = is_image:map(function(on) return not on end),
                },
            },
        },
        text {
            content = selected:map(function(entry) return entry and entry.label or "" end),
            width = "fill",
            elide = "end",
            max_lines = 1,
            font_size = theme.font.sm,
            font_weight = 500,
            foreground = theme.color("text"),
        },
        dim_text(computed({ selected, bounds }, function(entry, days)
            if not entry then
                return ""
            end
            local group = clipboard.group_of(entry.seen, days)
            return entry.seen > 0 and (group .. ", " .. (os.date("%I:%M %p", entry.seen):gsub("^0", ""))) or group
        end), theme.font.sm),
        row {
            spacing = theme.dialog.button_gap,
            children = {
                text_button {
                    id = "clip_copy",
                    label = "Copy",
                    height = C.button_height,
                    on_click = function() copy(selected:get()) end,
                },
                text_button {
                    id = "clip_delete",
                    label = "Delete",
                    tint = theme.status_red,
                    height = C.button_height,
                    on_click = function()
                        local entry = selected:get()
                        if entry then
                            clipboard.delete(entry.id)
                        end
                    end,
                },
            },
        },
    },
}

-- Wipe: one click arms, the second clears everything; Cancel shows only while armed.
local cancel_wipe = text_button {
    id = "clip_wipe_cancel",
    label = "Cancel",
    height = C.button_height,
    on_click = function() confirm_wipe:set(false) end,
}
cancel_wipe.visible = confirm_wipe
local wipe = row {
    align_v = "center",
    visible = clipboard.entries:map(function(entries) return #entries > 0 end),
    spacing = theme.dialog.button_gap,
    children = {
        dim_text("Clear all history?", theme.font.md, {
            align_v = "center",
            visible = confirm_wipe,
        }),
        cancel_wipe,
        text_button {
            id = "clip_wipe",
            label = "Wipe",
            tint = theme.status_red,
            height = C.button_height,
            on_click = function()
                if confirm_wipe:get() then
                    confirm_wipe:set(false)
                    clipboard.wipe()
                else
                    confirm_wipe:set(true)
                end
            end,
        },
    },
}
local search = search_masthead {
    field = {
        id = "pond_clipboard_input",
        focus_target = search_focus,
        placeholder = "Search clipboard",
        accessible_name = "Search clipboard",
        on_change = function(text)
            query:set(text)
            selected_id:set("")
            SCROLL:scroll_to(0)
        end,
        on_submit = function()
            copy(selected:get())
        end,
        on_cancel = function(cleared)
            if confirm_wipe:get() then
                confirm_wipe:set(false)
            elseif not cleared then
                return close()
            end
            search_focus:request()
        end,
        on_key = function(press)
            if press.name == "Up" or press.name == "Down" then
                move(press.name == "Up" and -1 or 1)
                return true
            end
            if press.modifiers.ctrl and press.name == "d" then
                local entry = selected:get()
                if entry then
                    clipboard.delete(entry.id)
                end
                return true
            end
            return false
        end,
    },
    trailing = wipe,
}

local clipboard_modal = modal {
    kind = KIND,
    width = C.width,
    show_close = false,
    reset_on_close = { SCROLL },
    body = {
        search,
        row {
            width = "fill",
            height = C.body_height,
            children = {
                rect {
                    width = C.list_width,
                    height = "fill",
                    padding = { left = theme.dialog.gap, right = theme.dialog.gap, bottom = theme.dialog.gap },
                    children = {
                        rect { width = "fill", height = "fill", visible = has_rows, children = { entry_list } },
                        dim_text(empty_text, theme.font.md, {
                            margin = { left = theme.dialog.gap, top = theme.dialog.gap },
                        }),
                    },
                },
                rect {
                    width = 1,
                    height = "fill",
                    margin = { top = theme.dialog.gap, bottom = theme.dialog.inset },
                    background = theme.color("outline"),
                },
                preview_pane,
            },
        },
    },
}
-- A click on a button leaves the field, so Escape reaches the host: disarm Wipe before closing.
clipboard_modal.on_escape = function()
    if confirm_wipe:get() then
        return confirm_wipe:set(false)
    end
    close()
end

return clipboard_modal
