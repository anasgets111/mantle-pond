-- Polkitd's authorization prompt in Pond's dialog card; reading `mantle.polkit` registers this shell as
-- the session agent. `secure_submit` keeps the password in a native buffer no callback can read, and
-- the Authenticate button submits like Enter. Overlay, so it takes the keyboard over anything.
local theme = require("config.theme")
local util = require("lib.util")
local displays = require("lib.displays")
local modal = require("components.modal")
local field = require("components.field")
local drawer = require("components.drawer")
local scrim = require("components.scrim")

local D = theme.dialog

local active = mantle.polkit:map(function(polkit)
    return polkit.active
end, false)
util.auto_english_layout(mantle.polkit)
-- Mapped through the card's exit fade.
local shown = util.linger(active, theme.modal.close_duration)
local idle = mantle.polkit:map(function(polkit)
    return not polkit.authenticating
end, true)

local function cancel()
    mantle.polkit:cancel()
end

-- ponytail: authenticates as polkit's default identity (this user when offered); no picker for
-- `identities`. Upgrade: a dropdown calling `select_identity` when more than one is offered.
local authenticate = drawer.action_button("polkit_authenticate", "Authenticate", idle, function() end)
authenticate.submits_secure = idle

local card = modal.card {
    id = "pond_polkit_card",
    width = theme.panel.width,
    radius = theme.panel.radius,
    on_close = cancel,
    close_label = "Cancel",
    body = {
        drawer.header { drawer.title("Authentication Required") },
        column {
            width = "fill",
            padding = { left = D.inset, right = D.inset, bottom = D.bottom },
            spacing = D.gap,
            children = {
                drawer.paragraph(util.label(mantle.polkit, function(polkit)
                    return polkit.message
                end), { opacity = D.body_opacity }),
                -- What is being granted, so a vague message can still be judged.
                drawer.paragraph(util.label(mantle.polkit, function(polkit)
                    return polkit.action_id
                end), { opacity = D.meta_opacity, size = theme.font.sm, font = theme.font.mono }),
                field {
                    id = "polkit_password",
                    password = true,
                    placeholder = util.label(mantle.polkit, function(polkit)
                        local prompt = polkit.prompt and util.trim((polkit.prompt.text:gsub(":%s*$", ""))) or ""
                        return prompt ~= "" and prompt or "Password"
                    end),
                    accessible_name = "Password",
                    secure_submit = { capability = "polkit", action = "authenticate" },
                    on_cancel = cancel,
                    error = mantle.polkit:map(function(polkit)
                        local last = polkit.messages[#polkit.messages]
                        if polkit.authenticating then
                            return ""
                        end
                        if last and last.kind == "error" then
                            return last.text
                        end
                        return util.pam_error(polkit.error)
                    end, ""),
                },
                drawer.paragraph(mantle.polkit:map(function(polkit)
                    local last = polkit.messages[#polkit.messages]
                    if polkit.authenticating then
                        return "Checking…"
                    end
                    return last and last.kind == "info" and last.text or ""
                end, ""), { opacity = D.status_opacity, size = theme.font.sm }),
            },
        },
        row {
            width = "fill",
            padding = D.button_gap,
            spacing = D.button_gap,
            children = {
                drawer.action_button("polkit_cancel", "Cancel", true, cancel),
                authenticate,
            },
        },
    },
}

local dialog = modal { kind = "polkit", showing = active, card = card }.node

-- No Pond counterpart: on the focused output's sidebar like the drawers, one panel per output
-- (`lib/displays.lua`).
return displays.each_output(function(name)
    return panel {
        id = name and "pond_polkit_" .. name or "pond_polkit",
        namespace = "mantle-pond-polkit",
        output = name or "active",
        layer = "overlay",
        anchor = { top = true, bottom = true, left = true, right = true },
        exclusive_zone = false,
        -- Back over the sidebar's `window_gap`, so cards keep Pond's x.
        margin = { left = -theme.sidebar.window_gap },
        width = "fill",
        height = "fill",
        visible = displays.on_target(name, shown),
        -- Exclusive while open: the sole `secure_submit` field arms on keyboard focus, with no click.
        keyboard_interactivity = util.choose(shown, "exclusive", "none"),
        child = rect {
            width = "fill",
            height = "fill",
            children = {
                scrim { showing = active },
                dialog,
            },
        },
    }
end)
