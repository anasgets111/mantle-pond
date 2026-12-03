-- Settings hub (`settings/Window.qml`): the tray strip over four 264 px category cards and the session
-- column (lock, sleep, restart, power off); a card opens its page as a Pond modal whose corner X steps
-- back. `ui_state.settings_pages` is the back stack, and Escape pops it like the X. Bluetooth opens the
-- sidebar drawer, as in Pond.
--
-- ponytail: no battery profile selector beside the cards; the sidebar's own controls cover it.
local theme = require("config.theme")
local icons = require("config.icons")
local util = require("lib.util")
local ui_state = require("lib.ui_state")
local modal = require("components.modal")
local appearance = require("modules.global.settings.appearance")
local system = require("modules.global.settings.system")
local information = require("modules.global.settings.information")
local manual = require("modules.global.settings.manual")
local tray = require("modules.global.settings.tray")
local update_badge = require("modules.global.settings.update_badge")
local updates = require("lib.updates")

local S = theme.settings
local SESSION = theme.session

local PAGES = {
    appearance = appearance,
    system = system,
    wallpaper = appearance.wallpaper,
    keybinds = system.keybinds,
    lock = system.lock,
    time = system.time,
    timezone = system.timezone,
    information = information,
    manual = manual,
}

local CATEGORIES = {
    { label = "Appearance",  icon = icons.asset.settings_appearance,  page = "appearance" },
    { label = "Bluetooth",   icon = icons.asset.settings_bluetooth,   icon_width = 30,     box_width = 30 },
    { label = "System",      icon = icons.asset.settings_system,      page = "system",     icon_width = 42, icon_height = 36 },
    { label = "Information", icon = icons.asset.settings_information, page = "information" },
}

-- Gradients snap (`animation.md`), so the rest and hover looks cross-fade as two layers over
-- 250 ms (`CategoryButton.qml`). Pond's `PanelBorder`: translucent themes only, fading downwards.
local FADE = { duration = theme.modal.category_hover_duration, easing = "in_out_cubic" }
local hover_fill = theme.current:map(function(palette)
    return palette.menuCardHoverGradient or palette.menuCardHover
end)
local function layer(fill, border, opacity)
    return rect {
        width = "fill",
        height = "fill",
        radius = theme.modal.category_radius,
        background = fill,
        border_width = theme.translucent:map(function(on) return on and 1 or 0 end),
        border_color = border,
        opacity = opacity,
        animate = { opacity = FADE },
        hittable = false,
    }
end

-- Mouse-only like Pond (and `lock.lua`'s power buttons): no `accessible_name`, so Tab never reaches them.
local SESSION_BUTTONS = {
    { label = "Lock screen", icon = icons.asset.lock,           action = "lock" },
    { label = "Sleep",       icon = icons.asset.settings_sleep, action = "suspend" },
    {
        label = "Restart",
        icon = icons.asset.settings_restart,
        action = "reboot",
        updating = "Restart after update",
        pending = "Restarting after update",
    },
    {
        label = "Power off",
        icon = icons.asset.settings_power,
        action = "poweroff",
        dot = true,
        updating = "Shutdown after update",
        pending = "Shutting down after update",
    },
}

-- Shuffled reveal ranks over Pond's eight slots (four cards, then the session column); a card shows
-- once the reveal step reaches its rank, one step per `stagger_interval` (`Window.qml`).
local SLOTS = #CATEGORIES + #SESSION_BUTTONS
local MS = theme.modal.close_duration
local showing = ui_state.settings_showing
local top = ui_state.settings_pages:map(function(pages) return pages[#pages] or "" end)
-- The hub shows under an empty stack, a page over the rest (`cardsOpen`, `modalOpen`).
local cards_open = computed({ showing, top }, function(on, page) return on and page == "" end, false)
local modal_open = computed({ showing, top }, function(on, page) return on and page ~= "" end, false)

-- Reshuffled as the hub opens: `cards_open` also re-resolves to the same value when the stack does.
local order, was_open = {}, false
local ranks = cards_open:map(function(on)
    if on and not was_open then
        order = {}
        for slot = 1, SLOTS do
            order[slot] = slot - 1
        end
        for slot = SLOTS, 2, -1 do
            local other = math.random(slot)
            order[slot], order[other] = order[other], order[slot]
        end
    end
    was_open = on
    return order
end)
local steps = { [0] = cards_open }
for step = 1, SLOTS - 1 do
    steps[step] = delay(cards_open, step * theme.modal.stagger_interval)
end

local function revealed(slot)
    return computed({ cards_open, ranks, table.unpack(steps, 0, SLOTS - 1) }, function(on, order, ...)
        return on and select(order[slot] + 1, ...) == true
    end, false)
end

-- `CategoryButton.qml`: 0.86 and transparent until revealed, 32 ms in, 180 ms out.
local function reveal_entry(shown, from)
    return {
        duration = shown:map(function(on) return on and theme.modal.reveal_duration or MS end),
        easing = "out_cubic",
        from = from,
    }
end

local function category(entry, slot)
    local card_hover = hover("pond_settings_" .. entry.label)
    local shown = revealed(slot)
    return rect {
        width = S.category,
        height = S.category,
        radius = theme.modal.category_radius,
        clip = "rounded",
        -- A blur region cannot fade: it waits for the reveal, as Pond's `blurRegion` does.
        compositor_blur = computed({ theme.translucent, shown }, function(on, up) return on and up end, false),
        opacity = util.choose(shown, 1, 0),
        scale = util.choose(shown, 1, 0.86),
        animate = { opacity = reveal_entry(shown, 0), scale = reveal_entry(shown, 0.86) },
        hittable = shown,
        hover = card_hover,
        cursor = "pointer",
        accessible_name = entry.label,
        on_click = function()
            if entry.page then
                ui_state.push_settings_page(entry.page)
            else
                ui_state.open_drawer("bluetooth")
            end
        end,
        children = {
            layer(theme.color("menuCard"), theme.panel_border("menuCardBorder"), util.choose(card_hover, 0, 1)),
            layer(hover_fill, theme.panel_border("menuCardHoverBorder"), util.choose(card_hover, 1, 0)),
            rect {
                width = entry.box_width or S.category_icon,
                height = S.category_icon,
                margin = { left = S.inset, top = S.inset },
                children = {
                    image {
                        source = entry.icon,
                        width = entry.icon_width or S.category_icon,
                        height = entry.icon_height or S.category_icon,
                        fit = "contain",
                        align_h = "center",
                        align_v = "center",
                    },
                },
            },
            text {
                content = entry.label,
                align_v = "end",
                margin = { left = S.inset, bottom = S.inset - 4 },
                font = theme.font.title,
                font_size = theme.modal.title_size,
                letter_spacing = theme.modal.title_letter_spacing,
                foreground = theme.color("text"),
            },
        },
    }
end

local cells = {}
for index, entry in ipairs(CATEGORIES) do
    cells[index] = category(entry, index)
end

-- `session.py`: suspend only once the lock is on the glass, refusing after 3 s like Pond. The engine's
-- own lock-before-sleep would let the suspend through unlocked past its 3 s bound.
local suspend_wait
mantle.lock:on_change(function(lock)
    if suspend_wait and lock and lock.active then
        suspend_wait:cancel()
        suspend_wait = nil
        process.detach("systemctl", { "suspend" })
    end
end)

local RUN = {
    lock = function() mantle.lock:lock() end,
    suspend = function()
        suspend_wait = timer(3000, function()
            suspend_wait = nil
            log.warn("the lock did not start; refusing to suspend")
        end)
        mantle.lock:lock()
    end,
    reboot = function() process.detach("systemctl", { "reboot" }) end,
    poweroff = function() process.detach("systemctl", { "poweroff" }) end,
}

-- `State.requestSessionAction`: close Settings, then act once its close has played. Reopening first
-- cancels it, as Pond's `open()` does.
local session_pending
showing:on_change(function(on)
    if on and session_pending then
        session_pending:cancel()
        session_pending = nil
    end
end)

local function request(action)
    ui_state.active_modal:set("")
    session_pending = timer(MS, function()
        session_pending = nil
        RUN[action]()
    end)
end

local badge, badge_restart = update_badge(function() request("reboot") end)
local updating = updates.phase:map(function(phase) return phase == "running" end)

-- `SessionButton.qml`: the card takes the action's colour at once, its label 60 ms later. The badge's
-- restart lights Restart too. While an update runs, Restart and Power off queue until it ends.
local function session(entry, slot)
    local colours = SESSION[entry.action]
    local hovered = hover("pond_session_" .. entry.action)
    local lit = entry.action == "reboot" and computed({ hovered, badge_restart }, function(a, b)
        return a or b
    end, false) or hovered
    local after = entry.updating and updating or nil
    local shown = revealed(slot)
    local label_shown = computed({ lit, delay(lit, SESSION.label_delay), shown }, function(a, b, c)
        return a and b and c
    end, false)
    local tween = { duration = theme.modal.hover_duration, easing = "in_out_cubic" }
    return rect {
        width = SESSION.size,
        height = SESSION.size,
        radius = SESSION.radius,
        compositor_blur = computed({ theme.translucent, shown }, function(on, up) return on and up end, false),
        opacity = util.choose(shown, 1, 0),
        scale = util.choose(shown, 1, 0.86),
        animate = { opacity = reveal_entry(shown, 0), scale = reveal_entry(shown, 0.86) },
        children = {
            rect {
                width = "fill",
                height = "fill",
                radius = SESSION.radius,
                clip = "rounded",
                background = computed({ lit, theme.color("menuCard") }, function(on, rest)
                    return on and colours.hover or rest
                end),
                border_width = theme.translucent:map(function(on) return on and 1 or 0 end),
                border_color = theme.panel_border("menuCardBorder"),
                animate = { background = tween },
                hittable = shown,
                hover = hovered,
                cursor = "pointer",
                on_click = function(_, button)
                    if button ~= "left" then
                        return
                    end
                    if after and after:get() then
                        return updates.after(entry.action)
                    end
                    request(entry.action)
                end,
                children = {
                    rect {
                        width = SESSION.control,
                        height = SESSION.control,
                        radius = SESSION.control / 2,
                        align_h = "center",
                        align_v = "center",
                        background = computed({ lit, theme.color("sessionControlFill") }, function(on, rest)
                            return on and colours.control or rest
                        end),
                        animate = { background = tween },
                        children = {
                            image {
                                source = entry.icon,
                                width = SESSION.icon,
                                height = SESSION.icon,
                                fit = "contain",
                                align_h = "center",
                                align_v = "center",
                            },
                        },
                    },
                    entry.dot and image {
                        source = icons.asset.settings_power_dot,
                        width = SESSION.dot,
                        height = SESSION.dot,
                        margin = { left = SESSION.dot_x, top = SESSION.dot_y },
                    } or nil,
                },
            },
            -- Paint-only offset: the label hangs past the hub without widening it.
            text {
                content = after and computed({ after, updates.after_action }, function(on, queued)
                    return not on and entry.label or queued == entry.action and entry.pending or entry.updating
                end) or entry.label,
                height = SESSION.label_height,
                align_v = "center",
                translate = { x = SESSION.size + SESSION.label_gap },
                font = theme.font.title,
                font_size = theme.modal.title_size,
                letter_spacing = theme.modal.title_letter_spacing,
                foreground = colours.hover,
                opacity = util.choose(label_shown, SESSION.label_opacity, 0),
                animate = { opacity = { duration = SESSION.label_fade, easing = "out_cubic" } },
                hittable = false,
            },
        },
    }
end

local session_cells = {}
for index, entry in ipairs(SESSION_BUTTONS) do
    session_cells[index] = session(entry, #CATEGORIES + index)
end

local function back()
    ui_state.pop_settings_page()
end

-- Pages are built once; the top of the stack picks which one shows.
local page_nodes = {}
local page_scrolls = {}
for name, page in pairs(PAGES) do
    local card = modal.card {
        id = "pond_settings_" .. name,
        title = page.title,
        width = page.width,
        max_height = page.max_height or S.page_max,
        close_label = page.close_label or "Back",
        on_close = back,
        shadow = false,
        body_top = page.body_top,
        body = page.body,
        overlay = page.overlay,
        show_outline = page.show_outline,
    }
    -- `aside` paints beside the card (translate only), so it never moves the centred card.
    page_nodes[name] = page.aside and rect { children = { card, page.aside } } or card
    page_scrolls[#page_scrolls + 1] = page.scroll
end

-- Pond's `displayedPage`: the last page, held while the page layer fades out over the hub.
local last_page = "appearance"
local displayed = top:map(function(page)
    last_page = page_nodes[page] and page or last_page
    return last_page
end)

-- `Window.qml`'s three layers, each with its own motion: the hub and tray only fade, a page fades and
-- scales from 0.96 (Appearance's fade is off in Pond, so it only scales). 180 ms out-cubic each.
local function fade(from)
    return { duration = MS, easing = "out_cubic", from = from }
end

local hub = rect {
    id = "pond_settings_hub",
    align_h = "center",
    align_v = "center",
    opacity = util.choose(cards_open, 1, 0),
    animate = { opacity = fade(0) },
    hittable = cards_open,
    children = {
        row {
            spacing = S.category_gap,
            children = {
                column {
                    spacing = S.category_gap,
                    children = {
                        row { spacing = S.category_gap, children = { cells[1], cells[2] } },
                        row { spacing = S.category_gap, children = { cells[3], cells[4] } },
                    },
                },
                column { spacing = S.category_gap, children = session_cells },
            },
        },
    },
}

-- The tray strip hangs from the screen top over the hub only (`Tray.qml`).
local tray_layer = rect {
    id = "pond_settings_tray",
    width = "fill",
    height = "fill",
    opacity = util.choose(cards_open, 1, 0),
    animate = { opacity = fade(0) },
    hittable = cards_open,
    children = { tray.strip, tray.menu, badge },
}

local page_layer = rect {
    id = "pond_settings_page",
    align_h = "center",
    align_v = "center",
    opacity = util.choose(modal_open, 1, 0),
    scale = util.choose(modal_open, 1, 0.96),
    animate = displayed:map(function(page)
        return { opacity = page ~= "appearance" and fade(0) or nil, scale = fade(0.96) }
    end),
    hittable = modal_open,
    children = displayed:map(function(page) return { page_nodes[page] } end),
}

local hub_shown = util.linger(cards_open, MS)
local page_shown = util.linger(modal_open, MS)

local settings = {
    kind = "settings",
    showing = showing,
    reset_on_close = page_scrolls,
    node = rect {
        id = "settings",
        width = "fill",
        height = "fill",
        children = computed({ hub_shown, page_shown }, function(hub_on, page_on)
            local layers = {}
            if hub_on then
                -- The full-screen tray layer sits under the hub so it never takes the cards' clicks.
                layers[1], layers[2] = tray_layer, hub
            end
            layers[#layers + 1] = page_on and page_layer or nil
            return layers
        end),
    },
}
-- A click in the tray menu leaves no field to take Escape: the menu steps back before the page does.
settings.on_escape = function()
    if tray.menu_open:get() then
        return tray.back()
    end
    back()
end

return settings
