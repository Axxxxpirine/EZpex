-- Tracker options window: Questie's tracker options (list, sorting, click
-- shortcuts, window, background, combat, fonts) in three columns.
local _, ns = ...
local L = ns.L
local panel
local refreshers = {}

local function style() return ns.TrackerStyle() end

local function changed()
    if ns.RefreshTracker then ns.RefreshTracker() end
    for i = 1, #refreshers do refreshers[i]() end
end

local function cycle(list, current, delta)
    local index = 1
    for i = 1, #list do if list[i] == current then index = i end end
    return list[(index - 1 + delta) % #list + 1]
end

local function fontName(key)
    local fonts = ns.TrackerFonts()
    for i = 1, #fonts do if fonts[i][1] == key then return fonts[i][2] end end
    return fonts[1][2]
end

local function fontKeys()
    local keys = {}
    for i, font in ipairs(ns.TrackerFonts()) do keys[i] = font[1] end
    return keys
end

local function text(parent, font, width, x, y)
    local t = parent:CreateFontString(nil, "OVERLAY", font)
    t:SetWidth(width)
    t:SetJustifyH("LEFT")
    if t.SetWordWrap then t:SetWordWrap(false) end
    t:SetPoint("TOPLEFT", x, y)
    return t
end

local function heading(x, y, caption)
    text(panel, "GameFontNormal", 280, x, y):SetText(caption)
end

-- A checkbox for style[key]; set(value) replaces the plain assignment.
local function check(x, y, caption, key, set)
    local box = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    box:SetSize(24, 24)
    box:SetPoint("TOPLEFT", x - 4, y + 5)
    local t = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetWidth(240)
    t:SetJustifyH("LEFT")
    t:SetPoint("LEFT", box, "RIGHT", 2, 0)
    t:SetText(caption)
    box:SetHitRectInsets(0, -230, 0, 0)
    box:SetScript("OnClick", function()
        local on = box:GetChecked() and true or false
        if set then set(on) else style()[key] = on end
        changed()
    end)
    refreshers[#refreshers + 1] = function() box:SetChecked(style()[key]) end
    return box
end

-- A value with two buttons: step(-1) or step(1).
local function arrows(x, y, describe, step, minus, plus)
    local t = text(panel, "GameFontHighlightSmall", 222, x, y - 5)
    for i, caption in ipairs({minus or "<", plus or ">"}) do
        local item = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        item:SetSize(28, 21)
        item:SetPoint("TOPLEFT", x + 226 + (i - 1) * 30, y)
        item:SetText(caption)
        item:SetScript("OnClick", function()
            step(i == 1 and -1 or 1)
            changed()
        end)
    end
    refreshers[#refreshers + 1] = function() t:SetText(describe()) end
end

local function stepper(x, y, describe, key, amount)
    arrows(x, y, describe, function(delta) style()[key] = style()[key] + delta * amount end, "-", "+")
end

-- Background colour and opacity with the game's colour picker.
local function pickColor()
    local frame = ColorPickerFrame
    if not frame then return end
    local c = style().backdropColor
    local previous = {r = c.r, g = c.g, b = c.b, a = c.a}
    local function alpha()
        if frame.GetColorAlpha then return frame:GetColorAlpha() end
        if OpacitySliderFrame then return 1 - OpacitySliderFrame:GetValue() end
        return previous.a
    end
    local function apply(color)
        style().backdropColor = color
        changed()
    end
    local function onChange()
        local r, g, b = frame:GetColorRGB()
        apply({r = r, g = g, b = b, a = alpha()})
    end
    local function cancel() apply(previous) end
    frame:Hide()
    if frame.SetupColorPickerAndShow then
        frame:SetupColorPickerAndShow({swatchFunc = onChange, opacityFunc = onChange, cancelFunc = cancel,
            r = c.r, g = c.g, b = c.b, opacity = c.a, hasOpacity = true})
    else
        frame.func, frame.opacityFunc, frame.cancelFunc = onChange, onChange, cancel
        frame.hasOpacity, frame.opacity, frame.previousValues = true, 1 - c.a, previous
        frame:SetColorRGB(c.r, c.g, c.b)
        if ShowUIPanel then ShowUIPanel(frame) else frame:Show() end
    end
end

local function swatch(x, y)
    local item = CreateFrame("Button", nil, panel)
    item:SetSize(18, 18)
    item:SetPoint("TOPLEFT", x, y)
    local rim = item:CreateTexture(nil, "BACKGROUND")
    rim:SetAllPoints()
    rim:SetColorTexture(.8, .8, .8, 1)
    local fill = item:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    item:SetScript("OnClick", pickColor)
    item:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.TS_BACKDROP_COLOR)
        GameTooltip:Show()
    end)
    item:SetScript("OnLeave", function() GameTooltip:Hide() end)
    refreshers[#refreshers + 1] = function()
        local c = style().backdropColor
        fill:SetColorTexture(c.r, c.g, c.b, math.max(.15, c.a))
    end
end

local function exclusive(key, other)
    return function(on)
        style()[key] = on
        if on then style()[other] = false end
    end
end

-- A font and its size on one line: < > change the font, - + the size.
local function fontRow(x, y, caption, key)
    local t = text(panel, "GameFontHighlightSmall", 170, x, y - 5)
    local buttons = {{"<", function(d) style()["font" .. key] = cycle(fontKeys(), style()["font" .. key], d) end, -1},
        {">", function(d) style()["font" .. key] = cycle(fontKeys(), style()["font" .. key], d) end, 1},
        {"-", function(d) style()["size" .. key] = style()["size" .. key] + d end, -1},
        {"+", function(d) style()["size" .. key] = style()["size" .. key] + d end, 1}}
    for i, b in ipairs(buttons) do
        local item = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        item:SetSize(28, 21)
        item:SetPoint("TOPLEFT", x + 172 + (i - 1) * 30 + (i > 2 and 6 or 0), y)
        item:SetText(b[1])
        item:SetScript("OnClick", function()
            b[2](b[3])
            changed()
        end)
    end
    refreshers[#refreshers + 1] = function()
        t:SetText(("%s, %d"):format(caption:format(fontName(style()["font" .. key])), style()["size" .. key]))
    end
end

local function choice(x, y, template, prefix, key, list)
    arrows(x, y, function() return template:format(L[prefix .. style()[key]]) end,
        function(delta) style()[key] = cycle(list, style()[key], delta) end)
end

local function makePanel()
    panel = CreateFrame("Frame", "EZpexTrackerOptionsFrame", UIParent, "BasicFrameTemplateWithInset")
    panel:SetSize(960, 480)
    panel:SetPoint("CENTER", 0, 20)
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    if panel.TitleText then panel.TitleText:SetText("EZpex · " .. L.TRACKER_STYLE)
    else text(panel, "GameFontNormal", 300, 15, -6):SetText("EZpex · " .. L.TRACKER_STYLE) end
    if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = "EZpexTrackerOptionsFrame" end

    -- Quests: what the list shows and in which order.
    local x, y = 20, -32
    heading(x, y, L.TS_QUESTS)
    local function row(step) y = y - (step or 24) return y end
    check(x, row(), L.TS_ENABLED, "enabled")
    check(x, row(), L.TS_AUTO_TRACK, "autoTrack")
    check(x, row(), L.TS_SHOW_STEP, "showStep")
    check(x, row(), L.TS_LEVEL, "level")
    check(x, row(), L.TS_CURRENT_ZONE, "currentZone")
    check(x, row(), L.TS_SHOW_COMPLETE, "showComplete")
    check(x, row(), L.TS_COLLAPSE_COMPLETE, "collapseCompleted")
    check(x, row(), L.TS_HIDE_DONE, "hideDoneObjectives")
    check(x, row(), L.TS_HIDE_COMPLETION, "hideCompletion")
    choice(x, row(), L.TS_COLORS, "TS_COLOR_", "colors", ns.TRACKER_COLORS)
    choice(x, row(26), L.TS_ZONE_SORT, "TS_SORT_", "zoneSort", ns.TRACKER_ZONE_SORTS)
    check(x, row(26), L.TS_REVERSE_ZONES, "zoneReverse")
    choice(x, row(), L.TS_QUEST_SORT, "TS_SORT_", "questSort", ns.TRACKER_QUEST_SORTS)
    check(x, row(26), L.TS_REVERSE_QUESTS, "questReverse")

    -- Click shortcuts on a quest line, then the window itself.
    x, y = 330, -32
    heading(x, y, L.TS_SHORTCUTS)
    for _, bind in ipairs(ns.TRACKER_BINDS) do
        choice(x, row(26), L["TS_BIND_" .. bind], "KEY_", "bind" .. bind, ns.TRACKER_KEYS)
    end
    heading(x, row(34), L.TS_DISPLAY)
    check(x, row(), L.TS_HEADER, "header")
    check(x, row(), L.TS_HEADER_BOTTOM, "headerBottom")
    check(x, row(), L.TS_ALWAYS_SHOW, "alwaysShow")
    check(x, row(), L.TS_LOCK, "locked")
    arrows(x, row(), function() return L.TS_GROW:format(L["TS_GROW_" .. style().grow]) end,
        function(delta) ns.SetTrackerGrow(cycle(ns.TRACKER_GROWS, style().grow, delta)) end)
    stepper(x, row(26), function() return L.TS_WIDTH:format(style().width) end, "width", ns.TRACKER_LIMITS.width[3])
    stepper(x, row(26), function() return L.TS_HEIGHT:format(style().heightRatio) end, "heightRatio", ns.TRACKER_LIMITS.heightRatio[3])
    stepper(x, row(26), function() return L.TS_PADDING:format(style().padding) end, "padding", 1)

    -- Background, combat and instances, fonts.
    x, y = 640, -32
    heading(x, y, L.TS_BACKGROUND)
    check(x, row(), L.TS_BACKDROP, "backdrop")
    swatch(x + 250, y + 2)
    check(x, row(), L.TS_BORDER, "border")
    check(x, row(), L.TS_BACKDROP_HOVER, "backdropHover")
    check(x, row(), L.TS_FADE, "fade")
    heading(x, row(34), L.TS_COMBAT)
    check(x, row(), L.TS_MIN_COMBAT, "minimizeCombat", exclusive("minimizeCombat", "hideCombat"))
    check(x, row(), L.TS_HIDE_COMBAT, "hideCombat", exclusive("hideCombat", "minimizeCombat"))
    check(x, row(), L.TS_MIN_INSTANCE, "minimizeInstance", exclusive("minimizeInstance", "hideInstance"))
    check(x, row(), L.TS_HIDE_INSTANCE, "hideInstance", exclusive("hideInstance", "minimizeInstance"))
    heading(x, row(34), L.TS_FONTS)
    for _, part in ipairs({{"Header", L.TS_FONT_HEADER}, {"Zone", L.TS_FONT_ZONE}, {"Quest", L.TS_FONT_QUEST},
        {"Objective", L.TS_FONT_OBJECTIVE}}) do
        fontRow(x, row(), part[2], part[1])
    end
    arrows(x, row(26), function()
        return L.TS_OUTLINE:format(style().outline == "OUTLINE" and L.TS_OUTLINE_ON or L.TS_OUTLINE_NONE)
    end, function() style().outline = style().outline == "OUTLINE" and "" or "OUTLINE" end)

    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetSize(150, 22)
    reset:SetPoint("BOTTOMRIGHT", -16, 14)
    reset:SetText(L.TS_RESET)
    reset:SetScript("OnClick", function()
        ns.Options().trackerStyle = nil
        changed()
    end)
    panel:Hide()
end

function ns.ToggleTrackerOptions()
    if not panel then makePanel() end
    panel:SetShown(not panel:IsShown())
    changed()
end
