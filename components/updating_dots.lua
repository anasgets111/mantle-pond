local theme = require("config.theme")

-- Pond 5-dot updating indicator (`updates/Indicator.qml`): one lit dot, stepping every 500 ms.
local DOT_POSITIONS = {
    { x = 6,  y = 0 },
    { x = 12, y = 6 },
    { x = 6,  y = 12 },
    { x = 0,  y = 6 },
    { x = 6,  y = 6 },
}

local function updating_dots(visible_sig)
    local dots = {}
    for index, pos in ipairs(DOT_POSITIONS) do
        -- Frame k holds for 500 ms, then jumps to k + 1; the sixth closes the loop.
        local frames = {}
        for frame = 1, 6 do
            frames[frame] = (frame - 1) % 5 + 1 == index and theme.update_dots[index] or theme.update_dot_dim
        end
        dots[index] = rect {
            width = 4,
            height = 4,
            radius = 2,
            margin = { left = pos.x, top = pos.y },
            background = theme.update_dot_dim,
            animate = {
                background = { duration = 500, easing = { steps = 1 }, keyframes = frames, loops = "infinite" },
            },
        }
    end
    return rect {
        width = 16,
        height = 16,
        visible = visible_sig,
        align_v = "center",
        children = dots,
    }
end

return updating_dots
