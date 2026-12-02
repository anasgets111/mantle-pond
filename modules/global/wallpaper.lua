-- A `background` panel per output: Pond's Daylight sky (`daylight_sky.frag` fed by `lib/sky_state.lua`)
-- or that output's picture. `async` decodes off the render thread and `retain` + `transition` hold
-- the old picture until the cross-fade.
local theme = require("config.theme")
local wallpaper = require("lib.wallpaper")
local sky_state = require("lib.sky_state")

-- Translucent themes darken the desktop's left edge (wallpaper/desktop/Content.qml `dimmed`).
local SHADE_WIDTH = string.format("%.4f%%", 788 / 1728 * 100)
local SHADE_FILL = { gradient = "linear", angle = 90, stops = { { 0, "#00000066" }, { 1, "#00000000" } } }

-- Built twice: niri's `place-within-backdrop` moves a surface rather than copying it, and its rule
-- matches the default `mantle-<id>` namespace, so neither panel sets one.
local function wallpaper_panel(id, transition, visible, blur, shaded)
    return panel {
        id = id,
        visible = visible, -- `nil` on the desktop, which is never conditional.
        layer = "background",
        anchor = { top = true, bottom = true, left = true, right = true },
        -- `"ignore"` covers the output; `false` would yield to the sidebar's reservation.
        exclusive_zone = "ignore",
        width = "fill",
        height = "fill",
        -- A failed decode or shader compile shows Pond's ground, not an unmapped surface.
        background = theme.wallpaper.ground,
        child = function(output)
            local effect = blur and { blur = blur } or nil
            local sky = shader {
                width = "fill",
                height = "fill",
                source = wallpaper.SKY_SHADER,
                params = sky_state.params,
                effect = effect,
            }
            local picture = image {
                -- `retain` holds the last picture across a source change, so keep the node's `id`
                -- stable and put the path in `source`, not its identity.
                id = "wallpaper_image",
                source = wallpaper.path_of(output),
                fit = wallpaper.fit_of(output),
                async = true,
                retain = true,
                transition = transition,
                width = "fill",
                height = "fill",
                effect = effect,
            }
            local shade = shaded and rect { width = SHADE_WIDTH, height = "fill", background = SHADE_FILL } or nil
            return rect {
                width = "fill",
                height = "fill",
                children = computed({ wallpaper.custom_of(output), theme.translucent }, function(custom, translucent)
                    return { custom and picture or sky, translucent and shade or nil }
                end),
            }
        end,
    }
end

-- Hyprland has no backdrop and niri draws it only in the overview, so the surface exists only then.
local in_overview = mantle.workspaces:map(function(workspaces)
    return workspaces.compositor == "niri" and workspaces.overview_open == true
end, false)

return {
    desktop = wallpaper_panel("wallpaper", wallpaper.transition(), nil, nil, true),
    overview = wallpaper_panel("overview_wallpaper", nil, in_overview, theme.wallpaper.overview_blur),
}
