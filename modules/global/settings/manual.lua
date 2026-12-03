-- Manual (`settings/manual/Panel.qml`): Pond's pre-rendered page, its text and key caps outlined in
-- `manual.svg`, split around the navigation tutorial. Hovering the Super-key note shows a tip beside
-- the card. Pond opens it once on the first start (`shell.qml`), and `manual.open` opens it again.
--
-- ponytail: no Up/Down/Page/Home/End scrolling; the wheel only. Upgrade: a page `on_key` through
-- `modal_host`.
local theme = require("config.theme")
local icons = require("config.icons")
local store = require("lib.store")
local ui_state = require("lib.ui_state")
local tutorial = require("modules.global.settings.navigation_tutorial")

local T = theme.manual
local WIDTH, HEIGHT, CONTENT = 500, 672, 3422
-- `manual.svg` is 2984 tall; its first 1538 px, the tutorial's 438 px gap, then the rest.
local SPLIT, TUTORIAL_Y, NOTE_Y = 1538, 1566, 961

local manual_scroll = scroll("pond_settings_manual")
local note_hover = hover("pond_manual_super_note")

-- `shell.qml`: the first start without the stored mark opens the manual and sets the mark.
mantle.storage:on_change(function(_, previous)
    if previous == nil and not store.manual_shown:get() then
        store:set("manual_shown", true)
        ui_state.open_settings("manual")
    end
end)

local function slice(top, height, children)
    table.insert(children, 1, image {
        source = icons.asset.manual,
        width = WIDTH,
        height = 2984,
        translate = { x = 0, y = -top },
    })
    return rect { width = WIDTH, height = height, clip = "box", children = children }
end

-- `FooterButton.qml`: closes Settings, then opens the link.
local CONTACTS = {
    { key = "discord", label = "Discord", width = 16, height = 12, url = "https://discord.gg/xJeTd5WJAp" },
    { key = "x",       label = "X",       width = 12, height = 12, url = "https://x.com/bflycomputer" },
    { key = "mail",    label = "Email",   width = 16, height = 16, url = "mailto:hello@butterfly.so" },
}
local contacts = {}
for index, contact in ipairs(CONTACTS) do
    local hovered = hover("pond_manual_contact_" .. contact.key)
    contacts[index] = rect {
        width = 40,
        height = 40,
        radius = 4,
        background = hovered:map(function(on) return on and T.contact or theme.transparent end),
        border_width = 1,
        border_color = hovered:map(function(on) return on and T.contact or T.outline end),
        hover = hovered,
        cursor = "pointer",
        accessible_name = contact.label,
        on_click = function()
            ui_state.active_modal:set("")
            process.detach("xdg-open", { contact.url })
        end,
        children = {
            image {
                source = hovered:map(function(on)
                    return icons.asset["manual_" .. contact.key .. (on and "_active" or "")]
                end),
                width = contact.width,
                height = contact.height,
                align_h = "center",
                align_v = "center",
            },
        },
    }
end

local content = column {
    width = WIDTH,
    height = HEIGHT,
    scroll = manual_scroll,
    background = theme.color("card"),
    children = {
        slice(0, SPLIT, {
            rect {
                margin = { left = 30, top = NOTE_Y },
                width = 440,
                height = 66,
                hover = note_hover,
                children = {
                    image { source = icons.asset.manual_note, width = 440, height = 66, visible = note_hover },
                },
            },
        }),
        rect {
            width = WIDTH,
            height = 1976 - SPLIT,
            children = {
                rect {
                    margin = { left = 30, top = TUTORIAL_Y - SPLIT },
                    children = {
                        tutorial(manual_scroll:map(function(y)
                            return TUTORIAL_Y + 420 > y and TUTORIAL_Y < y + HEIGHT
                        end)),
                    },
                },
            },
        },
        slice(SPLIT, CONTENT - 1976, {
            row { margin = { left = 180, top = 3332 - 1976 }, spacing = 10, children = contacts },
        }),
    },
}

-- `ModalScrollBar.qml`: a 4 px thumb on a track 30 px in from the card's ends; display only.
local TRACK = HEIGHT - 60
local scrollbar = rect {
    width = 4,
    height = TRACK * HEIGHT / CONTENT,
    radius = 2,
    align_h = "end",
    margin = { top = 30, right = 2 },
    translate = manual_scroll:map(function(offset) return { x = 0, y = TRACK * (offset or 0) / CONTENT } end),
    background = theme.surface_track,
    hittable = false,
}

-- The Super-key tip hangs 10 px right of the card, level with the note as it scrolls; a sibling of
-- the card's wrapper, which sets the card 20 px in and `-close_y` down.
local tip_shadows = {}
for index, layer in ipairs(theme.control_shadows) do
    tip_shadows[index] = { color = layer.color, offset = layer.offset, spread = 0, blur = layer.blur * 2.4 }
end
local tip = rect {
    width = 231,
    height = 144,
    radius = 24,
    clip = "rounded",
    background = theme.color("card"),
    shadows = tip_shadows,
    translate = manual_scroll:map(function(offset)
        return { x = 20 + WIDTH + 10, y = -theme.modal.close_y + NOTE_Y - 33 - (offset or 0) }
    end),
    visible = note_hover,
    hittable = false,
    accessible_name = "The Super key is between Ctrl and Alt.",
    children = { image { source = icons.asset.manual_tip, width = 231, height = 144 } },
}

return {
    width = WIDTH,
    max_height = HEIGHT,
    close_label = "Close manual",
    show_outline = false,
    scroll = manual_scroll,
    body = content,
    overlay = scrollbar,
    aside = tip,
}
