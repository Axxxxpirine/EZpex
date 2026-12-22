-- Quest tracker drawn like Questie's: every tracked quest by zone, with its
-- objectives, EZpex's current step on top. Also the general settings.
local _, ns = ...
local L = ns.L
local tracker, header, subtitle, currentNote
local resumeButton, skipButton, minimapButton, events
local panel, gapText, belowText, hearth, allCheck, arrowCheck, mobCheck, platesCheck, themeText
local arrowSizeText, arrowTextText
local lastModel, lastStyle, hovered, fadeAlpha
local inCombat, inInstance = false, false
local rows, scroll, scrollMax = {}, 0, 0
local PAD = 6 -- inner margin, room for the background's border
local MEDIA = "Interface\\AddOns\\EZpex\\media\\"

local function label(parent, font, width)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetWidth(width)
    text:SetJustifyH("LEFT")
    text:SetShadowOffset(1, -1)
    text:SetShadowColor(0, 0, 0, 1)
    return text
end

local function button(parent, caption, width, x, y, click)
    local item = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    item:SetSize(width, 23)
    item:SetPoint("TOPLEFT", x, y)
    item:SetText(caption)
    item:SetScript("OnClick", click)
    return item
end

-- Settings of Questie's tracker, with Questie's defaults
-- (Questie/Modules/Options/QuestieOptionsDefaults.lua). Per character, in
-- trackerStyle. Quest-log clicks: TomTom's shortcut becomes "guide".
local STYLE_DEFAULTS = {
    enabled = true, autoTrack = true, level = true, currentZone = false, showStep = true,
    showComplete = true, collapseCompleted = false, hideDoneObjectives = false, hideCompletion = false,
    colors = "minimal", zoneSort = "alphabetical", zoneReverse = false, questSort = "level", questReverse = false,
    bindQuestLog = "left", bindShare = "shiftleft", bindGuide = "ctrlleft", bindUntrack = "disabled",
    header = true, headerBottom = false, alwaysShow = false, locked = false, grow = "TOPLEFT",
    width = 240, heightRatio = 50, padding = 4,
    backdrop = false, border = false, backdropHover = false, fade = false,
    minimizeCombat = false, hideCombat = false, minimizeInstance = true, hideInstance = false,
    fontHeader = "friz", sizeHeader = 12, fontZone = "friz", sizeZone = 12, fontQuest = "friz", sizeQuest = 10,
    fontObjective = "friz", sizeObjective = 10, outline = "",
}
ns.TRACKER_COLORS = {"white", "whiteToGreen", "whiteAndGreen", "redToGreen", "minimal"}
ns.TRACKER_GROWS = {"TOPLEFT", "BOTTOMLEFT", "TOPRIGHT", "BOTTOMRIGHT"}
ns.TRACKER_ZONE_SORTS = {"none", "alphabetical", "proximity"}
ns.TRACKER_QUEST_SORTS = {"level", "complete", "latest", "proximity"}
ns.TRACKER_KEYS = {"left", "shiftleft", "ctrlleft", "altleft", "shiftright", "ctrlright", "altright", "disabled"}
ns.TRACKER_BINDS = {"QuestLog", "Share", "Guide", "Untrack"}
ns.TRACKER_FONT_PARTS = {"Header", "Zone", "Quest", "Objective"}
ns.TRACKER_LIMITS = {width = {160, 500, 10}, heightRatio = {20, 100, 5}, padding = {2, 15, 1}, size = {8, 26, 1}}

-- The client's own font files. Korean and Chinese clients ship other fonts:
-- they keep the game's font.
local FONTS = {
    latin = {{"friz", "Friz Quadrata", "Fonts\\FRIZQT__.TTF"}, {"arial", "Arial Narrow", "Fonts\\ARIALN.TTF"},
        {"morpheus", "Morpheus", "Fonts\\MORPHEUS.TTF"}, {"skurri", "Skurri", "Fonts\\SKURRI.TTF"}},
    ruRU = {{"friz", "Friz Quadrata", "Fonts\\FRIZQT___CYR.TTF"}, {"arial", "Arial Narrow", "Fonts\\ARIALN.TTF"},
        {"morpheus", "Morpheus", "Fonts\\MORPHEUS_CYR.TTF"}, {"skurri", "Skurri", "Fonts\\SKURRI_CYR.TTF"}},
}
local EAST_ASIAN = {koKR = true, zhCN = true, zhTW = true}
function ns.TrackerFonts()
    if EAST_ASIAN[ns.Locale] then
        return {{"friz", L.FONT_DEFAULT, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"}}
    end
    return FONTS[ns.Locale] or FONTS.latin
end

local function oneOf(value, list)
    for i = 1, #list do if list[i] == value then return value end end
end
local function clamp(value, limits)
    local low, high, step = limits[1], limits[2], limits[3]
    value = math.floor((value - low) / step + .5) * step + low
    return math.max(low, math.min(high, value))
end
local function unit(value, default)
    return type(value) == "number" and math.max(0, math.min(1, value)) or default
end

function ns.TrackerStyle()
    local db = ns.Options()
    local s = type(db.trackerStyle) == "table" and db.trackerStyle or {}
    db.trackerStyle = s
    for key, default in pairs(STYLE_DEFAULTS) do
        if type(s[key]) ~= type(default) then s[key] = default end
    end
    s.colors = oneOf(s.colors, ns.TRACKER_COLORS) or STYLE_DEFAULTS.colors
    s.grow = oneOf(s.grow, ns.TRACKER_GROWS) or STYLE_DEFAULTS.grow
    s.zoneSort = oneOf(s.zoneSort, ns.TRACKER_ZONE_SORTS) or STYLE_DEFAULTS.zoneSort
    s.questSort = oneOf(s.questSort, ns.TRACKER_QUEST_SORTS) or STYLE_DEFAULTS.questSort
    for _, bind in ipairs(ns.TRACKER_BINDS) do
        s["bind" .. bind] = oneOf(s["bind" .. bind], ns.TRACKER_KEYS) or STYLE_DEFAULTS["bind" .. bind]
    end
    s.outline = s.outline == "OUTLINE" and "OUTLINE" or ""
    s.width = clamp(s.width, ns.TRACKER_LIMITS.width)
    s.heightRatio = clamp(s.heightRatio, ns.TRACKER_LIMITS.heightRatio)
    s.padding = clamp(s.padding, ns.TRACKER_LIMITS.padding)
    local fonts = ns.TrackerFonts()
    for _, part in ipairs(ns.TRACKER_FONT_PARTS) do
        s["size" .. part] = clamp(s["size" .. part], ns.TRACKER_LIMITS.size)
        local known
        for i = 1, #fonts do if fonts[i][1] == s["font" .. part] then known = true end end
        if not known then s["font" .. part] = fonts[1][1] end
    end
    local c = type(s.backdropColor) == "table" and s.backdropColor or {}
    c.r, c.g, c.b, c.a = unit(c.r, 0), unit(c.g, 0), unit(c.b, 0), unit(c.a, 1)
    s.backdropColor = c
    return s
end

function ns.TrackerUsesProximity()
    local s = lastStyle
    return s and s.enabled and (s.questSort == "proximity" or s.zoneSort == "proximity") or false
end

-- Questie's objective colours (QuestieLib:GetRGBForObjective).
local WHITE = .937
function ns.ObjectiveColor(mode, have, need)
    if type(have) ~= "number" or type(need) ~= "number" or need <= 0 then return WHITE, WHITE, WHITE end
    local f = math.max(0, math.min(1, have / need))
    if mode == "whiteAndGreen" then
        if have >= need then return 40 / 255, 1, 40 / 255 end
        return WHITE, WHITE, WHITE
    elseif mode == "whiteToGreen" then
        return WHITE - f / 1.282, WHITE + f / 15.873, WHITE - f / 1.282
    elseif mode == "redToGreen" then
        if f <= .5 then return 1, f * 2, 0 end
        return 1.843 - f / .593, 1, (f * 2 - 1) * .157
    end
    return .933, .933, .933 -- white, minimal
end

-- Quest title colour from its level, as in the quest log.
function ns.DifficultyColor(level)
    if type(level) ~= "number" or level <= 0 then return 1, .82, 0 end
    if GetQuestDifficultyColor then
        local ok, c = pcall(GetQuestDifficultyColor, level)
        if ok and type(c) == "table" and type(c.r) == "number" then return c.r, c.g, c.b end
    end
    local ok, own = pcall(UnitLevel, "player")
    local diff = level - ((ok and type(own) == "number") and own or level)
    if diff >= 5 then return 1, .1, .1 end
    if diff >= 3 then return 1, .5, .25 end
    if diff >= -2 then return 1, 1, 0 end
    local range = GetQuestGreenRange and GetQuestGreenRange() or 8
    if -diff <= range then return .25, .75, .25 end
    return .5, .5, .5
end

local function fontPath(key)
    local fonts = ns.TrackerFonts()
    for i = 1, #fonts do if fonts[i][1] == key then return fonts[i][3] end end
    return fonts[1][3]
end
local function setFont(text, key, size, outline)
    if not text.SetFont then return end
    text:SetFont(fontPath(key), size, outline)
    if text.GetFont and not text:GetFont() then text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, outline) end
end

-- position: the screen fraction of the corner the tracker grows from
-- (point, TOPLEFT when absent). Without one, under the minimap.
local function placeTracker(position)
    tracker:ClearAllPoints()
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
        and position.x >= 0 and position.x <= 1 and position.y >= 0 and position.y <= 1 then
        tracker:SetPoint(oneOf(position.point, ns.TRACKER_GROWS) or "TOPLEFT", UIParent, "BOTTOMLEFT",
            position.x * UIParent:GetWidth(), position.y * UIParent:GetHeight())
    else
        tracker:SetPoint("TOPRIGHT", Minimap or UIParent, "BOTTOMRIGHT", 0, -20)
    end
end

local function savePosition()
    local point = ns.TrackerStyle().grow
    local x = point:find("RIGHT") and tracker:GetRight() or tracker:GetLeft()
    local y = point:find("BOTTOM") and tracker:GetBottom() or tracker:GetTop()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if x and y and width > 0 and height > 0 then
        local position = {x = math.max(0, math.min(1, x / width)), y = math.max(0, math.min(1, y / height)),
            point = point ~= "TOPLEFT" and point or nil}
        ns.Options().trackerPosition = position
        placeTracker(position)
    end
end

local function collapsed(s)
    return ns.Options().trackerCollapsed == true or (inCombat and s.minimizeCombat) or (inInstance and s.minimizeInstance)
end

local function applyBackdrop(s)
    if not tracker.SetBackdrop then return end
    if not (s.backdrop or s.border) then
        if tracker.ezBackdrop then tracker:SetBackdrop(nil); tracker.ezBackdrop = nil end
        return
    end
    if not tracker.ezBackdrop then
        tracker:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12, insets = {left = 3, right = 3, top = 3, bottom = 3}})
        tracker.ezBackdrop = true
    end
    local c, shown = s.backdropColor, not s.backdropHover or hovered
    tracker:SetBackdropColor(c.r, c.g, c.b, (s.backdrop and shown) and c.a or 0)
    tracker:SetBackdropBorderColor(1, 1, 1, (s.border and shown) and 1 or 0)
end

-- The list: quests of the watch list (all of them when none is watched, as
-- for the route), optionally the current zone's only, sorted like Questie.
local function sortQuests(list, s, order)
    local function base(a, b)
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
        return a.id < b.id
    end
    local compare = base
    if s.questSort == "complete" then
        compare = function(a, b)
            if a.progress ~= b.progress then return a.progress > b.progress end
            return base(a, b)
        end
    elseif s.questSort == "latest" then
        compare = function(a, b)
            local x, y = order[a.id] or -a.index, order[b.id] or -b.index
            if x ~= y then return x > y end
            return base(a, b)
        end
    elseif s.questSort == "proximity" then
        compare = function(a, b)
            local x, y = a.distance or math.huge, b.distance or math.huge
            if x ~= y then return x < y end
            return base(a, b)
        end
    end
    table.sort(list, function(a, b)
        if s.questReverse then return compare(b, a) end
        return compare(a, b)
    end)
end

local function visibleQuests(model, s)
    local quests = model.quests or {}
    local anyWatched = false
    for i = 1, #quests do if quests[i].watched then anyWatched = true end end
    local here = s.currentZone and GetRealZoneText and GetRealZoneText()
    local out = {}
    for i = 1, #quests do
        local q = quests[i]
        if (not anyWatched or q.watched or q.id == model.focus) and (s.showComplete or not q.complete)
            and (not here or q.zone == here) then
            out[#out + 1] = q
        end
    end
    return out, #quests
end

-- Groups: {name, quests}; one nameless group without zone sorting.
local function groupQuests(quests, s, order)
    if s.zoneSort == "none" then
        sortQuests(quests, s, order)
        return {{quests = quests}}
    end
    local byZone, groups = {}, {}
    for i = 1, #quests do
        local name = quests[i].zone or ""
        local group = byZone[name]
        if not group then
            group = {name = name, quests = {}, distance = math.huge}
            byZone[name] = group
            groups[#groups + 1] = group
        end
        group.quests[#group.quests + 1] = quests[i]
        group.distance = math.min(group.distance, quests[i].distance or math.huge)
    end
    table.sort(groups, function(a, b)
        local x, y = a, b
        if s.zoneReverse then x, y = b, a end
        if s.zoneSort == "proximity" and x.distance ~= y.distance then return x.distance < y.distance end
        return x.name < y.name
    end)
    for i = 1, #groups do sortQuests(groups[i].quests, s, order) end
    return groups
end

local function pin(r, g, b, size)
    return ("|T%spin:%d:%d:0:0:64:64:0:64:0:64:%d:%d:%d|t "):format(MEDIA, size, size, r, g, b)
end

-- Rows to draw: {kind, text, x, r, g, b, font part, quest, zone}.
local function buildRows(model, s)
    local list, header = {}, {}
    local function add(kind, text, x, r, g, b, part, quest, zone)
        list[#list + 1] = {kind = kind, text = text, x = x, r = r, g = g, b = b, part = part, quest = quest, zone = zone}
    end
    local gps = model.mode ~= nil -- a GPS point or the hand-in tour
    local quests, held = visibleQuests(model, s)
    -- EZpex's step: where the route goes now; alone when the log is empty.
    if s.showStep or gps or held == 0 then
        local q = s.sizeQuest
        add("step", (gps and "" or pin(255, 209, 0, s.sizeObjective + 2)) .. (model.title or ""), 0, 1, .87, .45, "Objective")
        local travel = model.travel
        if not model.quest and not travel then travel = model.detail end
        if travel and travel ~= "" then add("travel", travel, q, .95, .89, .74, "Objective") end
        if model.nextTitle then add("next", L.THEN:format(model.nextTitle), q, .82, .80, .72, "Objective") end
    end
    header.count = held
    local db = ns.Options()
    local zones, folded = db.collapsedZones or {}, db.collapsedQuests or {}
    local order = model.acceptOrder or {}
    local groups = groupQuests(quests, s, order)
    local zoneSorted = s.zoneSort ~= "none"
    local questX = zoneSorted and math.floor(s.sizeZone / 2) or 0
    local objectiveX = questX + s.sizeQuest
    for _, group in ipairs(groups) do
        local foldedZone = zoneSorted and zones[group.name]
        if zoneSorted then
            add("zone", group.name .. (foldedZone and " +" or ""), 0, .75, .75, .75, "Zone", nil, group.name)
        end
        if not foldedZone then
            for _, quest in ipairs(group.quests) do
                local text = quest.title
                if s.level and type(quest.level) == "number" and quest.level > 0 then text = ("[%d] %s"):format(quest.level, text) end
                local small = folded[quest.id] or (s.collapseCompleted and quest.complete)
                if quest.failed then text = text .. " |cffff3333" .. L.TS_FAILED .. "|r"
                elseif quest.complete then text = text .. " |cff28ff28" .. L.TS_COMPLETE .. "|r" end
                if model.skipped and model.skipped[quest.id] then text = text .. " |cff999999" .. L.TS_SKIPPED .. "|r" end
                if quest.id == model.currentQuest then text = pin(255, 209, 0, s.sizeQuest + 2) .. text
                elseif quest.id == model.focus then text = pin(64, 224, 208, s.sizeQuest + 2) .. text end
                local r, g, b = ns.DifficultyColor(quest.level)
                add("quest", text, questX, r, g, b, "Quest", quest)
                if not small then
                    for _, objective in ipairs(quest.objectives) do
                        if not (objective.finished and s.hideDoneObjectives) then
                            local have, need = objective.have, objective.need
                            if objective.finished then have, need = 1, 1 end
                            add("objective", objective.text, objectiveX, ns.ObjectiveColor(s.colors, have, need))
                            list[#list].quest = quest
                        end
                    end
                    if quest.complete and quest.handIn and not s.hideCompletion and s.colors ~= "minimal" then
                        add("objective", quest.handIn, objectiveX, 40 / 255, 1, 40 / 255, "Objective", quest)
                    end
                end
            end
        end
    end
    return list, header
end

local onRowClick, onWheel
local function row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, tracker)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.text = label(r, "GameFontHighlightSmall", 200)
    r.text:SetPoint("TOPLEFT")
    r:SetScript("OnClick", onRowClick)
    if r.EnableMouseWheel then r:EnableMouseWheel(true) end
    r:SetScript("OnMouseWheel", onWheel)
    rows[i] = r
    return r
end

local function render()
    local model = lastModel
    if not (tracker and model) then return end
    local s = ns.TrackerStyle()
    lastStyle = s
    local width = s.width
    local inner = width - 2 * PAD
    tracker:SetWidth(width)
    setFont(subtitle, s.fontHeader, s.sizeHeader, s.outline)

    local gps = model.mode ~= nil
    local resume = gps or model.allSkipped == true
    local list, info = buildRows(model, s)
    resumeButton:SetShown(resume)
    local caption = "EZpex"
    if model.mode then caption = caption .. " · " .. model.mode
    elseif info.count > 0 then caption = ("%s   %d/%d"):format(caption, info.count, 20) end
    subtitle:SetText(caption)
    subtitle:SetTextColor(1, .82, 0)
    local showHeader = s.header or gps
    local headerHeight = math.max(17, s.sizeHeader + 5)
    local folded = collapsed(s)

    -- Lines that fit under the height limit, from the scroll position.
    local limit = UIParent:GetHeight() * s.heightRatio / 100 - 2 * PAD - (showHeader and headerHeight or 0)
    local heights = {}
    local empty = #list == 0 and not resume and not s.alwaysShow
    if folded then list = {} end
    for i = 1, #list do
        local entry, r = list[i], row(i)
        local part = entry.part or "Objective"
        setFont(r.text, s["font" .. part], s["size" .. part], s.outline)
        -- The step leaves room on its right for the skip button.
        local room = inner - entry.x
        if entry.kind == "step" and model.canSkip then room = room - (s.sizeObjective + 6) end
        r.text:SetWidth(room)
        r.text:SetText(entry.text or "")
        r.text:SetTextColor(entry.r, entry.g, entry.b)
        heights[i] = (r.text.GetStringHeight and r.text:GetStringHeight() or 12) + s.padding
    end
    -- Rows beyond the limit scroll with the mouse wheel; the step stays on top.
    local fixed = 0
    while list[fixed + 1] and (list[fixed + 1].kind == "step" or list[fixed + 1].kind == "travel" or list[fixed + 1].kind == "next") do fixed = fixed + 1 end
    scrollMax = 0
    local used = 0
    for i = 1, fixed do used = used + heights[i] end
    local rest = 0
    for i = fixed + 1, #list do rest = rest + heights[i] end
    if used + rest > limit then
        local room, count = limit - used, 0
        for i = #list, fixed + 1, -1 do
            room = room - heights[i]
            if room < 0 then break end
            count = count + 1
        end
        scrollMax = math.max(0, #list - fixed - count)
    end
    scroll = math.max(0, math.min(scroll, scrollMax))

    header:ClearAllPoints()
    local top = PAD
    if showHeader and not s.headerBottom then top = top + headerHeight end
    local height, full = 0, false
    for i = 1, #list do
        local r = rows[i]
        local visible = i <= fixed or (i > fixed + scroll and not full and height + heights[i] <= limit + .5)
        if i > fixed + scroll and not visible then full = true end
        if visible then
            local entry = list[i]
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", tracker, "TOPLEFT", PAD + entry.x, -(top + height))
            r:SetSize(inner - entry.x, heights[i])
            r.entry = entry
            r:Show()
            height = height + heights[i]
        else
            r:Hide()
        end
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    local stepRow = list[1] and list[1].kind == "step" and rows[1] or nil
    if stepRow and model.canSkip then
        local size = s.sizeObjective + 4
        skipButton:SetSize(size, size)
        skipButton:ClearAllPoints()
        skipButton:SetPoint("TOPRIGHT", stepRow, "TOPRIGHT", 2, 1)
        skipButton:Show()
    else
        skipButton:Hide()
    end
    top = top + height
    if showHeader then
        local room = resume and inner - 130 or inner
        header:SetSize(room, headerHeight)
        if s.headerBottom then
            header:SetPoint("TOPLEFT", PAD, -top)
            top = top + headerHeight
        else
            header:SetPoint("TOPLEFT", PAD, -PAD)
        end
        -- Beside the resume button there may be room for the mode alone.
        if resume and model.mode then
            subtitle:SetWidth(0)
            if subtitle.GetStringWidth and (subtitle:GetStringWidth() or 0) > room then subtitle:SetText(model.mode) end
        end
        subtitle:SetWidth(room)
        subtitle:Show()
    else
        subtitle:Hide()
        header:SetAllPoints(tracker)
    end
    resumeButton:ClearAllPoints()
    resumeButton:SetPoint("TOPRIGHT", header, "TOPLEFT", inner + 2, 1)
    tracker:SetHeight(top + PAD)
    applyBackdrop(s)
    tracker:SetShown(s.enabled and not empty and not ((inCombat and s.hideCombat) or (inInstance and s.hideInstance)))
end
ns.RefreshTracker = render

onWheel = function(_, delta)
    if scrollMax <= 0 then return end
    scroll = math.max(0, math.min(scrollMax, scroll - (delta or 0)))
    render()
end

-- Clicks on a quest: Questie's shortcuts (journal, share, guide, untrack),
-- right-click its menu; on a zone: fold it.
local function pressed(which)
    local key = which == "RightButton" and "right" or "left"
    if IsShiftKeyDown and IsShiftKeyDown() then return "shift" .. key end
    if IsControlKeyDown and IsControlKeyDown() then return "ctrl" .. key end
    if IsAltKeyDown and IsAltKeyDown() then return "alt" .. key end
    return key
end
onRowClick = function(self, which)
    local entry = self.entry
    if not entry then return end
    local db = ns.Options()
    if entry.kind == "zone" then
        db.collapsedZones = type(db.collapsedZones) == "table" and db.collapsedZones or {}
        db.collapsedZones[entry.zone] = not db.collapsedZones[entry.zone] or nil
        render()
        return
    end
    local quest = entry.quest
    if not quest and lastModel and lastModel.currentQuest then
        for _, q in ipairs(lastModel.quests or {}) do if q.id == lastModel.currentQuest then quest = q end end
    end
    if not quest then
        if which ~= "RightButton" then ns.ToggleOptions() end
        return
    end
    local key, s = pressed(which), ns.TrackerStyle()
    for _, bind in ipairs(ns.TRACKER_BINDS) do
        if s["bind" .. bind] == key and ns.QuestAction then return ns.QuestAction(bind, quest) end
    end
    if which == "RightButton" and ns.ShowQuestMenu then ns.ShowQuestMenu(quest, self) end
end

local function readPlace()
    local ok, instance = pcall(IsInInstance)
    inInstance = ok and (instance == true or instance == 1) or false
end

-- Fade: the tracker (Questie's "fade tracker") or its background alone
-- ("background on mouseover") shows only while the mouse is over it.
local function onUpdate(_, dt)
    local s = lastStyle
    if not s then return end
    local over = MouseIsOver and MouseIsOver(tracker) and true or false
    if over ~= hovered then
        hovered = over
        applyBackdrop(s)
    end
    local target = (s.fade and not over) and 0 or 1
    fadeAlpha = fadeAlpha or target
    if fadeAlpha ~= target then
        local step = (dt or 0) * 4
        fadeAlpha = fadeAlpha < target and math.min(target, fadeAlpha + step) or math.max(target, fadeAlpha - step)
        tracker:SetAlpha(fadeAlpha)
    end
end

local function build()
    tracker = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    tracker:SetSize(240, 100)
    tracker:SetMovable(true)
    tracker:SetClampedToScreen(true)
    if tracker.EnableMouseWheel then tracker:EnableMouseWheel(true) end
    tracker:SetScript("OnMouseWheel", function(_, delta) onWheel(nil, delta) end)
    placeTracker(ns.Options().trackerPosition)
    header = CreateFrame("Button", nil, tracker)
    header:SetSize(130, 17)
    header:SetPoint("TOPLEFT")
    header:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local dragged = false
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnMouseDown", function() dragged = false end)
    header:SetScript("OnDragStart", function()
        if ns.TrackerStyle().locked then return end
        dragged = true
        GameTooltip:Hide()
        tracker:StartMoving()
    end)
    header:SetScript("OnDragStop", function()
        if not dragged then return end
        tracker:StopMovingOrSizing()
        savePosition()
    end)
    header:SetScript("OnClick", function(_, which)
        if dragged then return end
        if which == "RightButton" then
            ns.Options().trackerCollapsed = not ns.Options().trackerCollapsed or nil
            render()
        else
            ns.ToggleOptions()
        end
    end)
    header:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("EZpex")
        if currentNote and currentNote~="" then GameTooltip:AddLine(currentNote,1,1,1,true) end
        GameTooltip:AddLine(L.TIP_OPEN,.85,.77,.55)
        GameTooltip:AddLine(L.TIP_COLLAPSE,.85,.77,.55)
        if not ns.TrackerStyle().locked then GameTooltip:AddLine(L.TIP_DRAG_TRACKER,.85,.77,.55) end
        GameTooltip:Show()
    end)
    header:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if header.EnableMouseWheel then header:EnableMouseWheel(true) end
    header:SetScript("OnMouseWheel", onWheel)
    subtitle = label(header, "GameFontNormalSmall", 130)
    subtitle:SetPoint("LEFT")
    resumeButton = CreateFrame("Button", "EZpexResumeButton", tracker, "UIPanelButtonTemplate")
    resumeButton:SetSize(126, 19)
    resumeButton:SetPoint("TOPRIGHT", tracker, "TOPRIGHT", -PAD + 2, -PAD + 1)
    resumeButton:SetText(L.RESUME)
    resumeButton:SetScript("OnClick", function() ns.ResumeAll() end)
    if resumeButton.SetFrameLevel and header.GetFrameLevel then resumeButton:SetFrameLevel((header:GetFrameLevel() or 1) + 2) end
    -- Skip the quest of the current step (the route moves on to the next one).
    skipButton = CreateFrame("Button", "EZpexSkipButton", tracker)
    skipButton:SetSize(16, 16)
    skipButton:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
    skipButton:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down")
    skipButton:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    skipButton:SetScript("OnClick", function() ns.SkipQuest() end)
    skipButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(L.SKIP_TITLE)
        GameTooltip:AddLine(L.SKIP_TIP, .85, .77, .55, true)
        GameTooltip:Show()
    end)
    skipButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if skipButton.SetFrameLevel and header.GetFrameLevel then skipButton:SetFrameLevel((header:GetFrameLevel() or 1) + 3) end
    skipButton:Hide()
    tracker:SetScript("OnUpdate", onUpdate)
    events = CreateFrame("Frame")
    for _, event in ipairs({"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD",
        "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED"}) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then inCombat = true
        elseif event == "PLAYER_REGEN_ENABLED" then inCombat = false
        else readPlace() end
        render()
    end)
    local ok, fighting = pcall(InCombatLockdown)
    inCombat = ok and fighting and true or false
    readPlace()
end

-- The grow corner changes: keep the tracker where it is, anchored by that corner.
function ns.SetTrackerGrow(point)
    ns.TrackerStyle().grow = point
    if tracker and ns.Options().trackerPosition then savePosition() end
    render()
end

function ns.UpdateTracker(model)
    if not tracker then build() end
    lastModel = model
    currentNote = model.note
    render()
end

function ns.RefreshOptions()
    if not panel or not panel:IsShown() then return end
    local db = ns.Options()
    gapText:SetText(L.GAP:format(db.gap))
    belowText:SetText(db.gapBelow and L.GAP_BELOW:format(db.gapBelow) or L.GAP_BELOW_OFF)
    hearth:SetChecked(db.hearth)
    allCheck:SetChecked(db.allQuests)
    arrowCheck:SetChecked(db.arrow)
    local scale = ns.ArrowScale and ns.ArrowScale(db.arrowScale) or 1
    local mode = ns.ArrowTextMode and ns.ArrowTextMode(db.arrowText) or "full"
    arrowSizeText:SetText(L.ARROW_SIZE:format(math.floor(scale * 100 + .5)))
    arrowTextText:SetText(L.ARROW_TEXT:format(L["ARROW_TEXT_" .. mode]))
    mobCheck:SetChecked(db.mobIcons)
    platesCheck:SetChecked(db.alwaysPlates)
    platesCheck:SetEnabled(db.mobIcons)
    platesCheck.label:SetFontObject(db.mobIcons and "GameFontHighlight" or "GameFontDisable")
    if ns.RouteStyle then themeText:SetText(L.THEME:format(L["THEME_" .. ns.RouteStyle.current.key])) end
end

local function makePanel()
    panel = CreateFrame("Frame", "EZpexOptionsFrame", UIParent, "BasicFrameTemplateWithInset")
    panel:SetSize(354, 368)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    if panel.TitleText then panel.TitleText:SetText("EZpex")
    else
        local heading=label(panel,"GameFontNormal",180)
        heading:SetPoint("TOPLEFT",15,-6)
        heading:SetText("EZpex")
    end
    if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = "EZpexOptionsFrame" end
    gapText=label(panel,"GameFontHighlight",224)
    gapText:SetPoint("TOPLEFT",24,-44)
    button(panel,"-",31,256,-38,function() ns.ChangeGap(-1) end)
    button(panel,"+",31,295,-38,function() ns.ChangeGap(1) end)
    belowText=label(panel,"GameFontHighlight",224)
    belowText:SetPoint("TOPLEFT",24,-70)
    button(panel,"-",31,256,-64,function() ns.ChangeGapBelow(-1) end)
    button(panel,"+",31,295,-64,function() ns.ChangeGapBelow(1) end)
    hearth=CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate")
    hearth:SetSize(24,24)
    hearth:SetPoint("TOPLEFT",21,-98)
    local hearthLabel=label(hearth,"GameFontHighlight",248)
    hearthLabel:SetPoint("LEFT",hearth,"RIGHT",4,0)
    hearthLabel:SetText(L.HEARTH)
    hearth:SetHitRectInsets(0,-212,0,0)
    hearth:SetScript("OnClick",function() ns.SetHearth(hearth:GetChecked() and true or false) end)
    allCheck=CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate")
    allCheck:SetSize(24,24)
    allCheck:SetPoint("TOPLEFT",21,-124)
    local allLabel=label(allCheck,"GameFontHighlight",248)
    allLabel:SetPoint("LEFT",allCheck,"RIGHT",4,0)
    allLabel:SetText(L.ALL_QUESTS)
    allCheck:SetHitRectInsets(0,-212,0,0)
    allCheck:SetScript("OnClick",function() ns.SetAllQuests(allCheck:GetChecked() and true or false) end)
    arrowCheck=CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate")
    arrowCheck:SetSize(24,24)
    arrowCheck:SetPoint("TOPLEFT",21,-150)
    local arrowLabel=label(arrowCheck,"GameFontHighlight",248)
    arrowLabel:SetPoint("LEFT",arrowCheck,"RIGHT",4,0)
    arrowLabel:SetText(L.ARROW_OPTION)
    arrowCheck:SetHitRectInsets(0,-212,0,0)
    arrowCheck:SetScript("OnClick",function() ns.SetArrow(arrowCheck:GetChecked() and true or false) end)
    arrowSizeText=label(panel,"GameFontHighlight",204)
    arrowSizeText:SetPoint("TOPLEFT",46,-182)
    button(panel,"-",31,256,-176,function() ns.ChangeArrowScale(-1) end)
    button(panel,"+",31,295,-176,function() ns.ChangeArrowScale(1) end)
    arrowTextText=label(panel,"GameFontHighlight",204)
    arrowTextText:SetPoint("TOPLEFT",46,-208)
    button(panel,"<",31,256,-202,function() ns.ChangeArrowText(-1) end)
    button(panel,">",31,295,-202,function() ns.ChangeArrowText(1) end)
    mobCheck=CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate")
    mobCheck:SetSize(24,24)
    mobCheck:SetPoint("TOPLEFT",21,-228)
    local mobLabel=label(mobCheck,"GameFontHighlight",248)
    mobLabel:SetPoint("LEFT",mobCheck,"RIGHT",4,0)
    mobLabel:SetText(L.MOB_ICONS)
    mobCheck:SetHitRectInsets(0,-212,0,0)
    mobCheck:SetScript("OnClick",function() ns.SetMobIcons(mobCheck:GetChecked() and true or false) end)
    themeText=label(panel,"GameFontHighlight",224)
    platesCheck=CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate")
    platesCheck:SetSize(24,24)
    platesCheck:SetPoint("TOPLEFT",41,-254)
    platesCheck.label=label(platesCheck,"GameFontHighlight",228)
    platesCheck.label:SetPoint("LEFT",platesCheck,"RIGHT",4,0)
    platesCheck.label:SetText(L.PLATES_ALWAYS)
    platesCheck:SetHitRectInsets(0,-192,0,0)
    platesCheck:SetScript("OnClick",function() ns.SetAlwaysPlates(platesCheck:GetChecked() and true or false) end)
    themeText:SetPoint("TOPLEFT",24,-295)
    button(panel,"<",31,256,-289,function() ns.ChangeRouteTheme(-1) end)
    button(panel,">",31,295,-289,function() ns.ChangeRouteTheme(1) end)
    button(panel,L.TRACKER_STYLE,180,21,-324,function() if ns.ToggleTrackerOptions then ns.ToggleTrackerOptions() end end)
    panel:Hide()
end
function ns.ToggleOptions()
    if not panel then makePanel() end
    panel:SetShown(not panel:IsShown())
    ns.RefreshOptions()
end

function ns.InitMinimapButton()
    if minimapButton or not Minimap then return end
    local item = CreateFrame("Button", "EZpexMinimapButton", Minimap)
    minimapButton = item
    item:SetSize(31, 31)
    item:SetFrameStrata("MEDIUM")
    item:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    item:RegisterForClicks("LeftButtonUp")
    item:RegisterForDrag("LeftButton")
    item:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local back = item:CreateTexture(nil, "BACKGROUND")
    back:SetSize(24, 24)
    back:SetPoint("CENTER")
    back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = item:CreateTexture("EZpexMinimapButtonIcon", "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
    item.Icon = icon
    local ring = item:CreateTexture(nil, "OVERLAY")
    ring:SetSize(50, 50)
    ring:SetPoint("TOPLEFT")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local angle = math.rad(tonumber(ns.Options().minimapAngle) or 315)
    local function place()
        if item:GetParent() ~= Minimap then return end
        item:ClearAllPoints()
        item:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * (Minimap:GetWidth()/2 + 3),
            math.sin(angle) * (Minimap:GetHeight()/2 + 3))
    end
    local function followCursor()
        local cx, cy = GetCursorPosition()
        local mx, my = Minimap:GetCenter()
        if not mx or not my then return end
        local scale = Minimap:GetEffectiveScale()
        local dx, dy = cx/scale - mx, cy/scale - my
        if dx == 0 and dy == 0 then return end
        angle = (math.atan2 or math.atan)(dy / (Minimap:GetHeight()/2 + 3), dx / (Minimap:GetWidth()/2 + 3))
        place()
    end
    local dragged = false
    item:SetScript("OnMouseDown", function() dragged = false end)
    item:SetScript("OnDragStart", function(self)
        dragged = true
        GameTooltip:Hide()
        if self:GetParent() == Minimap then self:SetScript("OnUpdate", followCursor) end
    end)
    item:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        if self:GetParent() ~= Minimap then return end
        followCursor()
        ns.Options().minimapAngle = math.deg(angle) % 360
    end)
    item:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    item:SetScript("OnClick", function()
        if not dragged then ns.ToggleOptions() end
    end)
    item:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("EZpex")
        GameTooltip:AddLine(L.TIP_BUTTON_CLICK, .85, .77, .55)
        if self:GetParent() == Minimap then GameTooltip:AddLine(L.TIP_BUTTON_DRAG, .85, .77, .55) end
        GameTooltip:Show()
    end)
    item:SetScript("OnLeave", function() GameTooltip:Hide() end)
    place()
    Minimap:HookScript("OnSizeChanged", place)
end
