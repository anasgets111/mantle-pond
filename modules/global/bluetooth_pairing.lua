-- Pairing prompt for the Supervisor's `org.bluez.Agent1`, in Pond's Pair Device card (bluetooth/Pairing.qml).
-- A device in range can raise it, so there is no scrim and no pointer grab; it takes the keyboard only
-- for a PIN or passkey, typed into a `secure_submit` field. A code display only offers Cancel.
local theme = require("config.theme")
local util = require("lib.util")
local displays = require("lib.displays")
local modal = require("components.modal")
local field = require("components.field")
local drawer = require("components.drawer")

local D = theme.dialog

local request = mantle.bluetooth:map(function(bluetooth)
    return bluetooth and bluetooth.pairing_request
end)

local function is_entry(asked)
    return asked.kind == "pin_entry" or asked.kind == "passkey_entry"
end

local function when(predicate)
    return request:map(function(asked)
        return asked ~= nil and predicate(asked)
    end)
end

-- The last request, so the card keeps its words while it fades out after the answer.
local held = util.hold(request, false)

local function from_held(read)
    return held:map(function(asked)
        return asked and read(asked) or ""
    end)
end

local INSTRUCTIONS = {
    confirm = "Confirm that this code matches the one shown on your device.",
    authorize = "Allow this device to pair?",
    service = "This paired device is not trusted. Allow it to connect?",
    display = "Type this code on your Bluetooth device, then press Enter.",
    pin_entry = "Enter pairing code shown on your device",
    passkey_entry = "Enter pairing code shown on your device",
}
-- `Pairing.qml`'s code size.
local CODE_SIZE = 28

-- Answers by MAC; the Supervisor ignores a yes in a request's first moments (`ACCEPT_GRACE`).
local function answer(accept)
    return function()
        local asked = request:get()
        if asked ~= nil then
            mantle.bluetooth:answer_pairing(asked.mac, accept)
        end
    end
end

local showing = request:map(function(asked)
    return asked ~= nil
end)
local entry = when(is_entry)

-- Confirm, authorize and service answer by click; an entry submits its secure field instead.
local accept = drawer.action_button("bt_pairing_accept", from_held(function(asked)
    return asked.kind == "service" and "Allow" or "Pair"
end), true, function()
    if not is_entry(request:get() or {}) then
        answer(true)()
    end
end)
accept.visible = when(function(asked)
    return asked.kind ~= "display"
end)
accept.submits_secure = entry

-- `Pairing.qml`: the divider sits at 63.5 with the body from y 80, and hides while a code is typed.
local divider = drawer.divider()
divider.margin = { left = 20, top = 4, bottom = 15 }
divider.visible = when(function(asked)
    return not is_entry(asked)
end)

local card = modal.card {
    id = "pond_bt_pairing_card",
    width = theme.panel.width,
    radius = theme.panel.radius,
    on_close = answer(false),
    close_label = "Cancel",
    body = {
        drawer.header { drawer.title("Pair Device") },
        divider,
        column {
            width = "fill",
            padding = { left = D.inset, right = D.inset, bottom = D.bottom },
            spacing = D.gap,
            children = {
                -- The name is the device's own choice, so the MAC stays beside it.
                drawer.paragraph(from_held(function(asked)
                    return asked.name ~= "" and string.format("%s (%s)", asked.name, asked.mac) or asked.mac
                end), { weight = 500 }),
                drawer.paragraph(from_held(function(asked)
                    return INSTRUCTIONS[asked.kind] or ""
                end), {
                    opacity = held:map(function(asked)
                        return asked and is_entry(asked) and D.body_opacity or 1
                    end),
                }),
                drawer.paragraph(from_held(function(asked)
                    return asked.code or ""
                end), {
                    size = CODE_SIZE,
                    color = theme.color("accent"),
                    align = "center",
                    visible = when(function(asked)
                        return asked.code ~= nil
                    end),
                }),
                field {
                    id = "bt_pairing",
                    placeholder = "Pairing code",
                    accessible_name = "Bluetooth PIN or passkey",
                    secure_submit = request:map(function(asked)
                        if asked ~= nil and is_entry(asked) then
                            return { capability = "bluetooth", action = "pair", name = asked.id .. "/" .. asked.mac }
                        end
                    end),
                    on_cancel = answer(false),
                    visible = entry,
                },
            },
        },
        row {
            width = "fill",
            padding = D.button_gap,
            spacing = D.button_gap,
            children = {
                drawer.action_button("bt_pairing_cancel", "Cancel", true, answer(false)),
                accept,
            },
        },
    },
}

local dialog = modal { kind = "bluetooth_pairing", showing = showing, card = card }.node
local mapped = util.linger(showing, theme.modal.close_duration)

-- On the focused output's sidebar, as Pond's Bluetooth drawer page (`bluetooth/Panel.qml:45`), one
-- panel per output (`lib/displays.lua`).
return displays.each_output(function(name)
    return panel {
        id = name and "pond_bluetooth_pairing_" .. name or "pond_bluetooth_pairing",
        namespace = "mantle-pond-bluetooth-pairing",
        output = name or "active",
        layer = "overlay",
        anchor = { top = true, bottom = true, left = true, right = true },
        exclusive_zone = false,
        -- Back over the sidebar's `window_gap`, so cards keep Pond's x.
        margin = { left = -theme.sidebar.window_gap },
        width = "fill",
        height = "fill",
        visible = displays.on_target(name, mapped),
        -- Exclusive while asking for a secret: the sole `secure_submit` field arms on keyboard focus.
        keyboard_interactivity = util.choose(entry, "exclusive", "none"),
        child = dialog,
    }
end)
