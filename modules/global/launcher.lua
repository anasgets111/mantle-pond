-- Pond launcher (Vicinae in Pond's screenshots): a serif search masthead over one horizontal row of
-- app cards. Arrows and the pointer move one selection, Enter launches, Escape clears then closes.
-- A calculator or currency answer leads the row as a wide card whose Enter copies it.
-- Ranking and the two providers live in `launcher/`, carried from `mantle/`.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local store = require("lib.store")
local ui_state = require("lib.ui_state")
local modal = require("components.modal")
local search_masthead = require("components.search_masthead")
local app_provider = require("modules.global.launcher.apps")
local calc = require("modules.global.launcher.calc")
local currency = require("modules.global.launcher.currency")

---What a provider returns when it claims a query.
---@class LauncherRow
---@field icon string
---@field icon_is_text? boolean The glyph needs the body family, not the Nerd Font one.
---@field title string
---@field subtitle string
---@field payload string

local KIND = "launcher"
local L = theme.launcher
-- Special-card id; desktop-file ids never start with a space.
local SPECIAL = " special"
local SCROLL = scroll("pond_launcher_row")
local STEPS = { Left = -1, Up = -1, Right = 1, Down = 1 }

local query = state("pond_launcher_query", "")
local selected_id = state("pond_launcher_selected", "")
local search_focus = focus_target("pond_launcher_search")

local EMPTY_MATCHES = { apps = {}, best = 0 }
local trimmed = query:map(util.trim)
local needle = trimmed:map(string.lower)
local app_index = mantle.applications:map(app_provider.index, {})
local matches = computed({ app_index, needle, store.app_usage }, app_provider.rank, EMPTY_MATCHES)

local special = computed(
    { trimmed, matches, store.currency_rates, store.currency_updated_at, util.today },
    function(text, found, rates, updated_at, today)
        if text == "" then
            return nil
        end
        -- A bare currency code yields to a good app match; a subsequence is weak.
        local weak = #found.apps == 0 or found.best < 2000
        return currency.claims(text, rates, updated_at, weak, today) or calc.claims(text)
    end
)

-- One list for keys and cards: the answer first, then every ranked app.
local items = computed({ matches, special }, function(found, row)
    local out = {}
    if row then
        out[1] = { id = SPECIAL, row = row }
    end
    for _, app in ipairs(found.apps) do
        out[#out + 1] = { id = app.id, app = app }
    end
    return out
end, {})

local effective_selected = computed({ selected_id, items }, function(id, list_items)
    if util.find(list_items, function(item) return item.id == id end) then
        return id
    end
    return list_items[1] and list_items[1].id or ""
end)

local function index_of(id)
    for index, item in ipairs(items:get()) do
        if item.id == id then
            return index
        end
    end
end

local function move(step)
    local list_items = items:get()
    local target = (index_of(effective_selected:get()) or 0) + step
    if list_items[target] then
        selected_id:set(list_items[target].id)
        SCROLL:reveal(target)
    end
end

local function close()
    ui_state.close_modal(KIND)
end

ui_state.on_modal_close(KIND, function()
    query:set("")
    selected_id:set("")
    search_focus:set_text("")
end)

local function activate()
    local id = effective_selected:get()
    local item = util.find(items:get(), function(entry) return entry.id == id end)
    if not item then
        return
    end
    if item.row then
        -- A Wayland selection lives as long as its owner; a `process.run` child dies with the reload.
        process.detach("wl-copy", { "--", item.row.payload })
    else
        mantle.applications:launch(id)
        local usage = store.app_usage:get()
        local count = usage[id] and usage[id].count or 0
        store:set("app_usage", util.with(usage, id, { count = count + 1, last = os.time() }))
    end
    close()
end

local function card(item)
    local selected = effective_selected:map(function(id)
        return id == item.id
    end)
    local answer = item.row
    local glyph
    if answer then
        glyph = text {
            content = answer.icon,
            font = answer.icon_is_text and theme.font.body or nil,
            font_size = L.icon,
            foreground = theme.color("text"),
        }
    else
        glyph = icon { name = item.app.icon or "application-x-executable", size = L.icon }
    end
    local label = answer and answer.title or item.app.name or ""
    local lines = {}
    if answer then
        lines[1] = text {
            content = answer.subtitle,
            width = "fill",
            elide = "end",
            font_size = theme.font.sm,
            foreground = theme.color("text"),
            opacity = theme.dialog.meta_opacity,
        }
    end
    lines[#lines + 1] = text {
        content = label,
        width = "fill",
        elide = "end",
        font = theme.font.title,
        font_size = L.card_label,
        foreground = theme.color("text"),
    }
    return rect {
        width = answer and 2 * L.card_width + L.card_gap or L.card_width,
        height = L.card_height,
        radius = L.card_radius,
        clip = "rounded",
        background = computed({ theme.current, selected }, function(palette, on)
            return on and palette.menuCardHover or palette.menuCard
        end),
        animate = {
            background = { duration = theme.modal.hover_duration, easing = "out_cubic" },
        },
        cursor = "pointer",
        accessible_name = label,
        hover = hover("pond_launcher_card_" .. item.id),
        on_hover = function(inside)
            if inside then
                selected_id:set(item.id)
            end
        end,
        on_click = function(_, button)
            if button == "left" then
                selected_id:set(item.id)
                activate()
            end
        end,
        children = {
            rect { margin = { left = L.card_inset, top = L.card_inset }, children = { glyph } },
            column {
                width = "fill",
                align_v = "end",
                padding = { left = L.card_inset, right = L.card_inset, bottom = L.card_inset },
                children = lines,
            },
        },
    }
end

local has_items = items:map(function(list_items)
    return #list_items > 0
end)

local search = search_masthead {
    field = {
        id = "pond_launcher_input",
        focus_target = search_focus,
        placeholder = "Start typing to search",
        accessible_name = "Search apps",
        on_change = function(text)
            query:set(text)
            selected_id:set("")
            SCROLL:scroll_to(0)
        end,
        on_submit = activate,
        -- The engine clears text on the first Escape; the second closes.
        on_cancel = function(cleared)
            if not cleared then
                return close()
            end
            search_focus:request()
        end,
        -- The field keeps Left until the caret reaches the start, so Up and Down step too.
        on_key = function(press)
            local step = STEPS[press.name]
            if step then
                move(step)
                return true
            end
            return false
        end,
    },
    trailing = icon {
        name = icons.asset.search,
        size = L.search_icon,
        align_v = "center",
        foreground = theme.color("text"),
        opacity = 0.6,
    },
}

local card_row = list {
    direction = "horizontal",
    width = "fill",
    height = L.card_height,
    spacing = L.card_gap,
    scroll = SCROLL,
    items = items,
    key = function(item)
        return item.id
    end,
    each = card,
}

local C = theme.clipboard
return modal {
    kind = KIND,
    reset_on_close = { SCROLL },
    -- Vicinae keeps one window top, so the launcher hangs from the clipboard card's top edge.
    card = rect {
        height = C.masthead + 1 + C.body_height,
        children = {
            modal.card {
                id = KIND,
                width = L.width,
                show_close = false,
                body = {
                    search,
                    rect {
                        width = "fill",
                        padding = { left = L.inset, right = L.inset, top = L.cards_top, bottom = L.inset },
                        children = {
                            rect { width = "fill", visible = has_items, children = { card_row } },
                            text {
                                content = "No matches",
                                visible = has_items:map(function(on) return not on end),
                                font = theme.font.title,
                                font_size = L.card_label,
                                foreground = theme.color("text"),
                                opacity = theme.dialog.meta_opacity,
                            },
                        },
                    },
                },
            },
        },
    },
}
