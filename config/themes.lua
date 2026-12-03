-- Pond Interface's 5 curated themes, verbatim from shell/themes/*.qml.
-- Inheritance (Unthemed -> Daylight -> Hazel/Wisteria/North) evaluates QML-style derived tokens
-- per theme so dependent fields (e.g. `fieldFocus`, `trayHover`, `modalBorder`) stay exact.

local function clamp01(v)
    return math.max(0, math.min(1, v))
end

local function byte(v)
    return math.floor(clamp01(v) * 255 + 0.5)
end

local function channels(hex)
    local digits = hex:gsub("^#", "")
    return (tonumber(digits:sub(1, 2), 16) or 0) / 255,
        (tonumber(digits:sub(3, 4), 16) or 0) / 255,
        (tonumber(digits:sub(5, 6), 16) or 0) / 255,
        (tonumber(digits:sub(7, 8), 16) or 255) / 255
end

local function rgba(r, g, b, a)
    return string.format("#%02X%02X%02X%02X", byte(r), byte(g), byte(b), byte(a == nil and 1 or a))
end

local function alpha(hex, a)
    local r, g, b = channels(hex)
    return rgba(r, g, b, a)
end

local function scale_alpha(hex, factor)
    local r, g, b, a = channels(hex)
    return rgba(r, g, b, a * factor)
end

-- Matches Qt.tint(base, overlay): linear RGB blend by overlay alpha, SourceOver alpha.
local function tint(base, overlay)
    local br, bg, bb, ba = channels(base)
    local or_, og, ob, oa = channels(overlay)
    if oa <= 0 then
        return rgba(br, bg, bb, ba)
    end
    if oa >= 1 then
        return rgba(or_, og, ob, oa)
    end
    local inv = 1 - oa
    return rgba(
        or_ * oa + br * inv,
        og * oa + bg * inv,
        ob * oa + bb * inv,
        oa + ba * inv
    )
end

local function linear(stops)
    return { gradient = "linear", angle = 180, stops = stops }
end

-- Lazily resolves QML property references across an inheritance chain of specs.
local function build(chain, meta)
    local merged = {}
    for _, spec in ipairs(chain) do
        for k, v in pairs(spec) do
            merged[k] = v
        end
    end
    local resolved = {}
    local function get(key)
        local cached = resolved[key]
        if cached ~= nil then
            return cached
        end
        local raw = merged[key]
        if type(raw) == "function" then
            raw = raw(get)
        end
        resolved[key] = raw
        return raw
    end
    local out = { id = meta.id, name = meta.name }
    for key in pairs(merged) do
        out[key] = get(key)
    end
    return out
end

local UNTHEMED = {
    translucent = false,

    text = "#FFFFFFFF",
    accent = "#CBA6F7",
    selection = function(t) return t("accent") end,
    errorText = function(t) return t("accent") end,

    surface = "#1D1D1D",
    backSurface = "#131313",
    border = "#3D3D3D",
    panelSurface = function(t) return t("surface") end,
    panelBorder = function(t) return alpha(t("border"), 0.8) end,
    panelGradient = false,
    calendarGradient = function(t) return t("panelGradient") end,
    hover = "#262626",
    pressed = "#303030",
    outline = rgba(1, 1, 1, 0.10),

    controlFill = rgba(1, 1, 1, 0.05),
    controlHover = rgba(1, 1, 1, 0.10),
    rowHover = rgba(1, 1, 1, 0.06),
    settingsRow = function(t) return t("controlFill") end,
    accordionRow = function(t) return t("controlFill") end,
    monitorFill = function(t) return t("controlFill") end,
    weekFill = rgba(1, 1, 1, 0.06),
    sliderTrack = rgba(1, 1, 1, 0.07),
    sliderFill = "#E7E7E7",
    sliderBubble = "#D1D1D1",
    todayFill = "#D1C9FF",

    drawerFill = function(t) return t("controlFill") end,
    drawerHover = function(t) return t("controlHover") end,
    drawerRowHover = function(t) return t("rowHover") end,
    drawerSliderTrack = function(t) return t("sliderTrack") end,
    drawerToggleAlpha = 0.06,
    fieldFocus = function(t) return t("controlHover") end,
    selectFill = function(t) return t("controlHover") end,
    checkFill = function(t) return t("hover") end,
    checkHover = function(t) return t("pressed") end,
    checkMark = function(t) return t("accent") end,
    menuSurface = function(t) return t("surface") end,
    menuBorder = function(t) return t("border") end,
    menuRowHover = function(t) return t("rowHover") end,
    closeFill = function(t) return t("hover") end,
    closeHover = function(t) return t("pressed") end,
    closeBorder = function(t) return alpha(t("border"), 0.5) end,
    closeHoverBorder = function(t) return t("closeBorder") end,
    closeHoverGlyph = "#38224D",

    overlayOpacity = 0.7,
    card = "#1D1D1D",
    modalSurface = function(t) return t("card") end,
    modalGradient = false,
    modalBorder = function(t) return t("panelBorder") end,
    sessionControl = rgba(1, 1, 1, 0.07),
    -- Opaque themes tint it over `card` (`SessionButton.qml`).
    sessionControlFill = function(t)
        return t("translucent") and t("sessionControl") or
            tint(t("card"), t("sessionControl"))
    end,
    closeGlyph = "#FFFFFFFF",
    menuCard = function(t) return t("card") end,
    menuControl = function(t) return t("card") end,
    menuCardHover = function(t) return tint(t("card"), t("rowHover")) end,
    menuCardHoverGradient = false,
    menuCardBorder = "#00000000",
    menuCardHoverBorder = function(t) return t("menuCardBorder") end,
    trayHover = function(t) return t("rowHover") end,

    notificationHover = rgba(1, 1, 1, 0.06),
    notificationText = "#F8F9F9",
    notificationTitle = function(t) return t("notificationText") end,
    notificationCloseFill = function(t) return t("sidebarControl") end,
    notificationCloseHover = "#3D3D3D",
    dismissGlyph = "#38224D",
    dismissHoverGlyph = "#000000FF",
    inlineFill = "#242424",
    inlineHoverFill = "#313131",

    sidebarCardFill = rgba(0, 0, 0, 0.10),
    sidebarCardOutline = rgba(1, 1, 1, 0.10),
    sidebarHoverFill = rgba(1, 1, 1, 0.04),
    sidebarCardHoverFill = function(t) return tint(t("sidebarCardFill"), t("sidebarHoverFill")) end,
    sidebarClearFill = rgba(1, 1, 1, 0),
    sidebarBackground = "#1D1D1D",
    sidebarBorder = "#303030",
    sidebarDivider = "#383838",
    sidebarWorkspaceActive = "#242424",
    sidebarControl = "#303030",
    sidebarForeground = "#F8F9F9",
    sidebarInnerOutline = function(t) return t("sidebarControl") end,
    sidebarSliderTrack = function(t) return t("sliderTrack") end,
    sidebarButtonSelected = "#303030",
    sidebarButtonHover = "#262626",
    sidebarButtonRest = rgba(38 / 255, 38 / 255, 38 / 255, 0),
    feedbackDotOff = function(t) return t("border") end,
    clockChipBorder = function(t) return t("outline") end,
    installHover = "#262626",

    workspaceLauncherActive = "#262626",
    workspaceActiveIndicatorColor = "#262626",
    workspaceCollapsedActive = function(t) return t("workspaceActiveIndicatorColor") end,
    workspaceActiveRing = function(t) return t("sidebarBorder") end,
    workspaceIconOutline = function(t) return t("sidebarInnerOutline") end,
    workspaceControlHover = function(t) return t("sidebarControl") end,
    workspacePlaceholderColor = function(t) return t("sidebarInnerOutline") end,
    workspaceDropFill = "#191919",
    workspaceDropStroke = "#4F3D64",
    workspaceNumberText = function(t) return t("sidebarForeground") end,
    workspaceNumberBackground = function(t) return t("sidebarWorkspaceActive") end,
    workspaceNumberDragBackground = function(t) return t("sidebarControl") end,
    workspaceDragBackground = "#292929",
}

local DAYLIGHT = {
    translucent = true,

    panelSurface = alpha("#202020", 0.8),
    modalSurface = alpha("#292929", 0.8),
    panelBorder = alpha("#2F2F2F", 0.8),
    todayFill = function(t) return t("accent") end,

    drawerFill = rgba(1, 1, 1, 0.08),
    drawerHover = rgba(1, 1, 1, 0.12),
    drawerRowHover = rgba(1, 1, 1, 0.10),
    drawerSliderTrack = alpha("#F9EFFF", 0.1),
    drawerToggleAlpha = 0.12,
    fieldFocus = function(t) return t("drawerFill") end,
    selectFill = rgba(1, 1, 1, 0.12),
    checkFill = rgba(0, 0, 0, 0.2),
    checkHover = rgba(0, 0, 0, 0.3),
    checkMark = "#D9D9D9",
    menuSurface = "#191A1B",
    menuBorder = "#3A3A3A",
    menuRowHover = function(t) return t("drawerFill") end,
    closeFill = "#323232",
    closeBorder = alpha("#575757", 0.5),
    closeHover = function(t) return t("accent") end,
    closeHoverBorder = alpha("#684098", 0.5),

    overlayOpacity = 0.8,
    menuCard = alpha("#494949", 0.5),
    menuControl = alpha("#56575E", 0.5),
    menuCardHover = alpha("#707070", 0.5),
    trayHover = function(t) return t("menuControl") end,
    sessionControl = rgba(1, 1, 1, 0.15),

    notificationHover = function(t) return t("drawerFill") end,
    notificationCloseFill = "#D1C9FF",
    notificationCloseHover = function(t) return t("accent") end,

    sidebarCardFill = rgba(0, 0, 0, 0.12),
    sidebarCardOutline = alpha("#F9EFFF", 0.1),
    sidebarInnerOutline = rgba(1, 1, 1, 0.20),
    sidebarSliderTrack = function(t) return t("sidebarInnerOutline") end,
    sidebarButtonSelected = alpha("#F9EFFF", 0.1),
    sidebarButtonHover = function(t) return t("sidebarButtonSelected") end,
    sidebarButtonRest = function(t) return alpha(t("sidebarButtonSelected"), 0) end,
    feedbackDotOff = function(t) return t("sidebarInnerOutline") end,
    clockChipBorder = function(t) return t("sidebarInnerOutline") end,
    sidebarDivider = function(t) return t("sidebarCardOutline") end,
    installHover = function(t) return t("sidebarHoverFill") end,
    inlineFill = function(t) return tint(alpha("#F9EFFF", 0.1), t("sidebarClearFill")) end,
    inlineHoverFill = function(t) return tint(alpha("#F9EFFF", 0.1), t("sidebarHoverFill")) end,

    workspaceLauncherActive = function(t) return t("sidebarHoverFill") end,
    workspaceActiveIndicatorColor = function(t) return t("sidebarHoverFill") end,
    workspaceCollapsedActive = rgba(1, 1, 1, 0.08),
    workspaceActiveRing = function(t) return t("workspaceIconOutline") end,
    workspaceIconOutline = function(t) return t("sidebarCardOutline") end,
    workspaceControlHover = rgba(1, 1, 1, 0.10),
    workspacePlaceholderColor = rgba(1, 1, 1, 0.30),
    workspaceDropFill = rgba(1, 1, 1, 0.20),
    workspaceDropStroke = function(t) return t("workspaceDropFill") end,
    workspaceNumberText = "#FFFFFFFF",
    workspaceNumberBackground = "#5B5B5B",
    workspaceNumberDragBackground = "#787878",
    workspaceDragBackground = "#53525D",
}

local HAZEL = {
    text = "#FFF7E9",

    panelGradient = linear {
        { 0,    alpha("#1C1A0C", 0.9) },
        { 0.75, alpha("#2C271B", 0.9) },
        { 1,    alpha("#403522", 0.9) },
    },
    modalGradient = function(t) return t("panelGradient") end,
    panelBorder = alpha("#FFEFB7", 0.4),
    modalBorder = alpha("#FFEFB7", 0.25),
    todayFill = "#D1C9FF",
    sliderFill = "#FFF7E9",
    drawerRowHover = alpha("#FFF0C5", 0.08),
    closeGlyph = "#FFF3E0",
    notificationTitle = function(t) return t("text") end,

    drawerFill = alpha("#FFF0C5", 0.08),
    drawerHover = alpha("#FFF0C5", 0.3),
    selectFill = alpha("#FFF0C5", 0.15),
    menuSurface = "#221B15",
    menuBorder = "#45372B",
    closeFill = "#3D3322",
    closeBorder = alpha("#FFEFB7", 0.25),
    closeHoverBorder = "#D8B9FD",

    menuCard = alpha("#615F4F", 0.5),
    menuCardBorder = rgba(1, 1, 1, 0.4),
    menuCardHoverBorder = alpha("#FFEFB7", 0.4),
    menuControl = alpha("#615F4F", 0.5),
    menuCardHover = alpha("#806B46", 0.9),

    notificationCloseFill = "#FFF0C5",
    dismissGlyph = "#22254D",
    dismissHoverGlyph = "#22254D",
}

local WISTERIA = {
    panelGradient = linear {
        { 0,    alpha("#1B1B33", 0.9) },
        { 0.77, alpha("#5B5382", 0.9) },
        { 0.93, alpha("#846D95", 0.9) },
        { 0.97, alpha("#987A9F", 0.9) },
        { 1,    alpha("#AD87A8", 0.9) },
    },
    modalGradient = linear {
        { 0,    alpha("#1D1C37", 0.8) },
        { 0.75, alpha("#4B4373", 0.8) },
        { 1,    alpha("#A3799E", 0.8) },
    },
    panelBorder = "#453A55",
    todayFill = "#D1C9FF",
    drawerRowHover = alpha("#F0D7FF", 0.1),

    drawerFill = alpha("#F0D7FF", 0.15),
    drawerHover = alpha("#F0D7FF", 0.3),
    selectFill = function(t) return t("drawerFill") end,
    menuSurface = "#271D31",
    menuBorder = "#45372B",
    closeFill = "#302D4B",
    closeBorder = "#453A55",
    closeHoverBorder = "#D8B9FD",

    menuCard = alpha("#56575E", 0.5),
    menuCardBorder = rgba(1, 1, 1, 0.6),
    menuCardHoverBorder = "#D8B9FD",
    menuCardHoverGradient = linear {
        { 0,    alpha("#515F70", 0.8) },
        { 0.76, alpha("#7D7BA8", 0.8) },
        { 1,    alpha("#A28EA4", 0.8) },
    },

    dismissHoverGlyph = "#22254D",
}

local NORTH = {
    panelGradient = linear {
        { 0, alpha("#102025", 0.8) },
        { 1, alpha("#081015", 0.8) },
    },
    calendarGradient = linear {
        { 0, alpha("#102025", 0.7) },
        { 1, alpha("#081015", 0.7) },
    },
    modalGradient = linear {
        { 0, alpha("#111B21", 0.8) },
        { 1, alpha("#3D565E", 0.8) },
    },
    panelBorder = alpha("#99DAEE", 0.6),
    modalBorder = alpha("#99DAEE", 0.25),
    todayFill = "#D1C9FF",
    drawerRowHover = alpha("#E0F1FB", 0.1),
    closeGlyph = "#E0F1FB",

    drawerFill = alpha("#E0F1FB", 0.15),
    drawerHover = alpha("#E0F1FB", 0.3),
    selectFill = function(t) return t("drawerFill") end,
    menuSurface = "#0F171A",
    menuBorder = "#29383E",
    closeFill = "#182B31",
    closeBorder = alpha("#99DAEE", 0.6),
    closeHoverBorder = "#D8B9FD",

    menuCard = alpha("#56575E", 0.5),
    menuCardBorder = rgba(1, 1, 1, 0.6),
    menuCardHoverGradient = linear {
        { 0,   alpha("#538FA3", 0.5) },
        { 0.7, alpha("#4A575E", 0.5) },
        { 1,   alpha("#56575E", 0.5) },
    },

    notificationCloseFill = "#B4C7E8",
    dismissGlyph = "#22254D",
    dismissHoverGlyph = "#22254D",
}

local by_id = {
    unthemed = build({ UNTHEMED }, { id = "unthemed", name = "Unthemed" }),
    daylight = build({ UNTHEMED, DAYLIGHT }, { id = "daylight", name = "Daylight" }),
    hazel = build({ UNTHEMED, DAYLIGHT, HAZEL }, { id = "hazel", name = "Hazel" }),
    wisteria = build({ UNTHEMED, DAYLIGHT, WISTERIA }, { id = "wisteria", name = "Wisteria" }),
    north = build({ UNTHEMED, DAYLIGHT, NORTH }, { id = "north", name = "North" }),
}

return {
    default = "daylight",
    order = { "daylight", "hazel", "wisteria", "north", "unthemed" },
    by_id = by_id,
    clamp01 = clamp01,
    alpha = alpha,
    scale_alpha = scale_alpha,
    rgba = rgba,
    tint = tint,
}
