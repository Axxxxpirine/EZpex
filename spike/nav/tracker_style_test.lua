-- Questie-style tracker: every quest by zone with its objectives, sorting,
-- filters, click shortcuts, scrolling, colours, fonts, collapse, combat and
-- instances, background, fade, grow corner and the options window.
-- lua spike/nav/tracker_style_test.lua
local function noop() end
local methods = setmetatable({}, {__index = function(_, key) if key ~= "TitleText" then return noop end end})
local frames = {}
local function widget(kind, name, parent)
    local w = setmetatable({kind = kind, name = name, parent = parent, scripts = {}, shown = true, alpha = 1}, {__index = methods})
    frames[#frames + 1] = w
    return w
end
function methods:SetText(t) self.text = t end
function methods:SetTextColor(r, g, b) self.color = {r, g, b} end
function methods:SetFont(path, size, outline) self.font = {path, size, outline} end
function methods:GetFont() return self.font and self.font[1] end
function methods:SetWidth(w) self.width = w end
function methods:SetHeight(h) self.height = h end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:SetPoint(...) self.point = {...} end
function methods:ClearAllPoints() self.point = nil end
function methods:SetAllPoints(t) self.point = {"ALL", t} end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
function methods:SetShown(v) self.shown = v and true or false end
function methods:IsShown() return self.shown end
function methods:SetAlpha(a) self.alpha = a end
function methods:GetStringHeight() return self.font and self.font[2] or 12 end
function methods:CreateFontString() return widget("FontString", nil, self) end
function methods:CreateTexture() return widget("Texture", nil, self) end
function methods:SetScript(k, fn) self.scripts[k] = fn end
function methods:SetBackdrop(b) self.backdrop = b end
function methods:SetBackdropColor(r, g, b, a) self.bg = {r, g, b, a} end
function methods:SetBackdropBorderColor(r, g, b, a) self.edge = {r, g, b, a} end
function methods:GetLeft() return self.left end
function methods:GetTop() return self.top end
function methods:GetRight() return self.left and self.left + (self.width or 0) end
function methods:GetBottom() return self.top and self.top - (self.height or 0) end
function methods:StartMoving() self.moving = true end
function methods:StopMovingOrSizing() self.moving = false end
function methods:SetChecked(v) self.checked = v end
function methods:GetChecked() return self.checked end
function methods:SetColorTexture(r, g, b, a) self.colorTexture = {r, g, b, a} end

UIParent = widget("Frame", "UIParent")
function UIParent:GetWidth() return 1000 end
function UIParent:GetHeight() return 800 end
Minimap = widget("Frame", "Minimap")
GameTooltip = widget("GameTooltip")
CreateFrame = function(kind, name, parent) return widget(kind, name, parent) end
GetLocale = function() return "frFR" end
local level, combat, instance, mouseOver = 10, false, false, false
local zoneName, keys = "Elwynn", {}
GetRealZoneText = function() return zoneName end
IsShiftKeyDown = function() return keys.shift end
IsControlKeyDown = function() return keys.ctrl end
IsAltKeyDown = function() return keys.alt end
UnitLevel = function() return level end
InCombatLockdown = function() return combat end
IsInInstance = function() return instance end
MouseIsOver = function() return mouseOver end
GetQuestDifficultyColor = nil

local db = {}
local actions, menus = {}, {}
local ns = {Options = function() return db end, ToggleOptions = noop, ResumeQuests = noop,
    QuestAction = function(name, quest) actions[#actions + 1] = name .. ":" .. quest.id end,
    ShowQuestMenu = function(quest, anchor) menus[#menus + 1] = {quest = quest, anchor = anchor} end}
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
assert(loadfile("spike/nav/tracker.lua"))("EZpex", ns)
assert(loadfile("spike/nav/trackeroptions.lua"))("EZpex", ns)
local L = ns.L

local function near(a, b) return math.abs(a - b) < .01 end

-- Questie's defaults.
local s = ns.TrackerStyle()
assert(s.colors == "minimal" and s.level and s.header and s.sizeHeader == 12 and s.sizeQuest == 10
    and s.sizeObjective == 10 and s.sizeZone == 12 and s.padding == 4 and s.minimizeInstance and not s.backdrop, "Questie's defaults")
assert(s.fontQuest == "friz" and s.outline == "" and s.grow == "TOPLEFT" and s.heightRatio == 50)
assert(s.zoneSort == "alphabetical" and s.questSort == "level" and s.showComplete and s.autoTrack and s.showStep)
assert(s.bindQuestLog == "left" and s.bindShare == "shiftleft" and s.bindGuide == "ctrlleft" and s.bindUntrack == "disabled")

-- Questie's objective colours.
local r, g, b = ns.ObjectiveColor("redToGreen", 7, 15)
assert(near(r, 1) and near(g, 14 / 15) and near(b, 0), "red to green under half")
r, g, b = ns.ObjectiveColor("redToGreen", 15, 15)
assert(near(r, .157) and near(g, 1) and near(b, .157), "red to green complete")
r, g, b = ns.ObjectiveColor("whiteAndGreen", 3, 3)
assert(near(r, 40 / 255) and g == 1, "white and green complete")
assert(ns.ObjectiveColor("whiteAndGreen", 2, 3) == .937)
r, g, b = ns.ObjectiveColor("whiteToGreen", 15, 15)
assert(near(r, .937 - 1 / 1.282) and near(g, 1))
assert(ns.ObjectiveColor("minimal", 1, 4) == .933 and ns.ObjectiveColor("white", nil, nil) == .937)
-- Difficulty colours from the level, as the quest log.
assert(select(2, ns.DifficultyColor(10)) == 1, "same level: yellow")
assert(select(1, ns.DifficultyColor(15)) == 1 and select(2, ns.DifficultyColor(15)) == .1, "5 above: red")
assert(select(3, ns.DifficultyColor(1)) == .5 or select(1, ns.DifficultyColor(1)) == .25, "below: green or grey")
GetQuestDifficultyColor = function() return {r = .1, g = .2, b = .3} end
assert(ns.DifficultyColor(10) == .1, "the game's colour comes first")
GetQuestDifficultyColor = nil

-- The quest log: three watched quests in two zones, one unwatched, one failed.
local function log()
    return {
        {id = 1, index = 2, zone = "Elwynn", level = 10, watched = true, title = "Kobolds", complete = false, progress = .3, distance = 50,
            objectives = {{text = "Kobold : 3/10", have = 3, need = 10}}},
        {id = 2, index = 3, zone = "Elwynn", level = 8, watched = true, title = "Loups", complete = true, handIn = "Rendre à Eagan",
            progress = 1, distance = 20, objectives = {{text = "Viande : 8/8", have = 8, need = 8, finished = true}}},
        {id = 3, index = 5, zone = "Westfall", level = 12, watched = false, title = "Pas suivie", complete = false, progress = 0, objectives = {}},
        {id = 4, index = 7, zone = "Duskwood", level = 9, watched = true, title = "Perdue", failed = true, complete = false, progress = 0,
            objectives = {{text = "Lettre : 0/1", have = 0, need = 1}}},
    }
end
local model = {quests = log(), currentQuest = 1, acceptOrder = {}, title = "Kobold : 3/10", quest = "Kobolds", level = 10,
    have = 3, need = 10, nextTitle = "Rendre à Eagan"}
ns.UpdateTracker(model)
local tracker
for _, f in ipairs(frames) do if f.kind == "Frame" and f.parent == UIParent and not rawget(f, "name") and not tracker then tracker = f end end
-- The shown lines, top to bottom: {row, text}.
local function lines()
    local out = {}
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.parent == tracker and rawget(f, "entry") and f.shown then out[#out + 1] = f end
    end
    table.sort(out, function(a, c) return a.point[5] > c.point[5] end)
    return out
end
local function texts()
    local out = {}
    for i, row in ipairs(lines()) do out[i] = row.text.text:gsub("|T.-|t ", "@") end
    return table.concat(out, " / ")
end
local function rowOf(text)
    for _, row in ipairs(lines()) do if row.text.text:gsub("|T.-|t ", "@") == text then return row end end
end
local expected = "@Kobold : 3/10 / " .. L.THEN:format("Rendre à Eagan") .. " / Duskwood / [9] Perdue |cffff3333" .. L.TS_FAILED
    .. "|r / Lettre : 0/1 / Elwynn / [8] Loups |cff28ff28" .. L.TS_COMPLETE .. "|r / Viande : 8/8 / @[10] Kobolds / Kobold : 3/10"
assert(texts() == expected, texts())
-- Zones at the edge, quests indented by half the zone size, objectives by the quest size.
local zone, quest, objective = rowOf("Elwynn"), rowOf("@[10] Kobolds"), rowOf("Kobold : 3/10")
assert(zone.point[4] == 6 and quest.point[4] == 6 + 6 and lines()[#lines()].point[4] == 6 + 6 + 10)
assert(zone.text.color[1] == .75 and zone.text.font[2] == 12, "grey zone header, zone font")
assert(quest.text.color[1] == 1 and quest.text.color[2] == 1 and quest.text.color[3] == 0, "yellow quest at the character's level")
assert(rowOf("Viande : 8/8").text.color[1] == .933, "minimal: white objectives")
assert(tracker.width == 240 and tracker.height > 100)
local caption
for _, f in ipairs(frames) do if f.kind == "FontString" and type(rawget(f, "text")) == "string" and f.text:find("^EZpex") then caption = f end end
assert(caption.text == "EZpex   4/20", caption.text)

-- Sorting: zones nearest first, quests reversed, most advanced, latest accepted, no zones.
s.zoneSort = "proximity"
ns.RefreshTracker()
assert(texts():find("Elwynn.*Duskwood"), "Elwynn holds the nearest stop")
s.zoneSort, s.questReverse = "alphabetical", true
ns.RefreshTracker()
assert(texts():find("Kobolds.*Loups"), "reversed level order")
s.questReverse, s.questSort = false, "complete"
ns.RefreshTracker()
assert(texts():find("Loups.*Kobolds"), "complete quests first")
s.questSort, model.acceptOrder = "latest", {[1] = 200, [2] = 100}
ns.RefreshTracker()
assert(texts():find("Kobolds.*Loups"), "latest accepted first")
s.questSort, s.zoneSort, s.zoneReverse = "level", "none", false
ns.RefreshTracker()
assert(not rowOf("Elwynn") and texts():find("Loups.*Perdue.*Kobolds"), "one list by level without zones")
assert(rowOf("@[10] Kobolds").point[4] == 6, "no zone, no indent")
s.zoneSort, s.zoneReverse = "alphabetical", true
ns.RefreshTracker()
assert(texts():find("Elwynn.*Duskwood"), "reversed zones")
s.zoneReverse = false

-- Filters: completed quests, current zone, done objectives, hand-in line, collapsed quests.
s.showComplete = false
ns.RefreshTracker()
assert(not texts():find("Loups"))
s.showComplete, s.currentZone, zoneName = true, true, "Duskwood"
ns.RefreshTracker()
assert(not texts():find("Kobolds") and texts():find("Perdue"), "current zone only")
s.currentZone = false
s.hideDoneObjectives = true
ns.RefreshTracker()
assert(not texts():find("Viande") and texts():find("Lettre"))
s.hideDoneObjectives, s.colors = false, "whiteAndGreen"
ns.RefreshTracker()
local handIn = rowOf("Rendre à Eagan")
assert(handIn and handIn.text.color[2] == 1 and handIn.text.color[1] < .2, "green hand-in line")
assert(near(rowOf("Viande : 8/8").text.color[1], 40 / 255), "white and green: done objective in green")
s.hideCompletion = true
ns.RefreshTracker()
assert(not rowOf("Rendre à Eagan"))
s.hideCompletion, s.collapseCompleted = false, true
ns.RefreshTracker()
assert(not texts():find("Viande") and texts():find("Loups"), "completed quest collapsed")
s.collapseCompleted, s.colors = false, "minimal"
db.collapsedQuests = {[1] = true}
ns.RefreshTracker()
assert(texts():sub(-13) == "@[10] Kobolds", "minimized quest: its objectives fold")
db.collapsedQuests = nil
-- No quest watched: the whole log shows, as the route uses it.
for _, q in ipairs(model.quests) do q.watched = false end
ns.RefreshTracker()
assert(texts():find("Pas suivie") and texts():find("Westfall"))
model.quests = log()
-- The focused quest shows even when not watched, with a teal pin.
model.focus = 3
ns.RefreshTracker()
assert(texts():find("@[12] Pas suivie", 1, true))
model.focus = nil

-- Zone headers fold on a click.
ns.RefreshTracker()
rowOf("Elwynn").scripts.OnClick(rowOf("Elwynn"), "LeftButton")
assert(db.collapsedZones.Elwynn and rowOf("Elwynn +") and not texts():find("Kobolds"), "zone folded")
rowOf("Elwynn +").scripts.OnClick(rowOf("Elwynn +"), "LeftButton")
assert(not db.collapsedZones.Elwynn and texts():find("Kobolds"))

-- Quest clicks: Questie's shortcuts, right-click its menu.
local kobolds = rowOf("@[10] Kobolds")
kobolds.scripts.OnClick(kobolds, "LeftButton")
keys.shift = true
kobolds.scripts.OnClick(kobolds, "LeftButton")
keys.shift, keys.ctrl = nil, true
kobolds.scripts.OnClick(kobolds, "LeftButton")
keys.ctrl = nil
assert(table.concat(actions, " ") == "QuestLog:1 Share:1 Guide:1", table.concat(actions, " "))
kobolds.scripts.OnClick(kobolds, "RightButton")
assert(#menus == 1 and menus[1].quest.id == 1 and menus[1].anchor == kobolds, "right-click opens the quest menu")
s.bindUntrack, keys.alt = "altright", true
kobolds.scripts.OnClick(kobolds, "RightButton")
keys.alt = nil
assert(actions[4] == "Untrack:1" and #menus == 1, "a bound right-click runs its action, not the menu")
rowOf("Kobold : 3/10").scripts.OnClick(rowOf("Kobold : 3/10"), "RightButton")
assert(#menus == 2 and menus[2].quest.id == 1, "objective lines open their quest's menu")
s.bindUntrack = "disabled"

-- Scrolling: past the height limit, the wheel moves the quests, the step stays.
s.heightRatio = 20 -- 160 px: room for 8 of the 11 lines
ns.RefreshTracker()
local before = texts()
assert(not before:find("Kobold : 3/10$"), "the last lines wait below")
tracker.scripts.OnMouseWheel(tracker, -1)
local after = texts()
assert(after:find("^@Kobold") and not after:find("Duskwood") and after:find("Kobolds"), after)
tracker.scripts.OnMouseWheel(tracker, 5)
assert(texts() == before, "back to the top")
s.heightRatio = 50
ns.RefreshTracker()

-- Header at the bottom; tracker hidden only when nothing is left to show.
s.headerBottom = true
ns.RefreshTracker()
local header
for _, f in ipairs(frames) do if f.kind == "Button" and f.parent == tracker and not rawget(f, "name") and not rawget(f, "entry") then header = f end end
assert(header.point[3] < -100, "header under the lines")
s.headerBottom = false
ns.RefreshTracker()
assert(header.point[3] == -6)
s.showStep, s.currentZone, zoneName = false, true, "Stormwind"
ns.RefreshTracker()
assert(not tracker.shown, "nothing to show: hidden")
s.alwaysShow = true
ns.RefreshTracker()
assert(tracker.shown, "always shown")
s.alwaysShow, s.currentZone, s.showStep = false, false, true
model.quests = {}
ns.RefreshTracker()
assert(tracker.shown and texts():find("^@Kobold"), "empty log: EZpex's step alone")
model.quests = log()
s.enabled = false
ns.RefreshTracker()
assert(not tracker.shown, "tracker turned off")
s.enabled = true
ns.RefreshTracker()

-- Fonts and level.
s.level, s.fontQuest, s.sizeQuest, s.outline = false, "morpheus", 14, "OUTLINE"
ns.RefreshTracker()
quest = rowOf("@Kobolds")
assert(quest and quest.text.font[1] == "Fonts\\MORPHEUS.TTF" and quest.text.font[2] == 14 and quest.text.font[3] == "OUTLINE")
assert(lines()[#lines()].point[4] == 6 + 6 + 14, "objectives indented by the quest size")
s.level, s.fontQuest, s.sizeQuest, s.outline = true, "friz", 10, ""
-- GPS: the label alone, then the travel line, the quests under it.
ns.UpdateTracker({quests = log(), title = "Aller au point marqué", mode = L.MODE_GPS, detail = "Prendre le bateau"})
assert(texts():find("^Aller au point marqué / Prendre le bateau / Duskwood"), texts())
-- Skip (Reddit, 10.12.2026): a button beside the step, skipped quests marked,
-- "Resume quests" when they are all skipped.
local skip, resume
for _, f in ipairs(frames) do
    if rawget(f, "name") == "EZpexSkipButton" then skip = f end
    if rawget(f, "name") == "EZpexResumeButton" then resume = f end
end
assert(skip and not skip.shown, "no skip button in GPS mode")
local skipped
ns.SkipQuest = function() skipped = true end
model.canSkip, model.skipped = true, {[2] = true}
ns.UpdateTracker(model)
assert(skip.shown and not resume.shown, "skip button beside a quest step")
skip.scripts.OnClick(skip)
assert(skipped, "the button skips the quest")
assert(texts():find("|cff999999(Passée)|r", 1, true), texts())
ns.UpdateTracker({quests = log(), title = L.ALL_SKIPPED, allSkipped = true, skipped = {1, 2, 4}})
assert(resume.shown and not skip.shown, "all skipped: resume button")
model.canSkip, model.skipped = nil, nil
ns.UpdateTracker(model)

-- Collapse by right-click on the header; header hidden: the tracker is the handle.
header.scripts.OnMouseDown(header)
header.scripts.OnClick(header, "RightButton")
assert(db.trackerCollapsed and #lines() == 0 and tracker.height < 40, "right-click collapses")
header.scripts.OnClick(header, "RightButton")
assert(not db.trackerCollapsed and #lines() > 0, "right-click expands")
s.header = false
ns.RefreshTracker()
assert(header.point[1] == "ALL" and header.point[2] == tracker, "no header: the whole tracker takes the clicks")
assert(lines()[1].point[5] == -6)
s.header = true

-- Combat and instances.
local events
for _, f in ipairs(frames) do if f.scripts.OnEvent then events = f end end
s.minimizeCombat = true
combat = true
events.scripts.OnEvent(events, "PLAYER_REGEN_DISABLED")
assert(#lines() == 0 and tracker.shown, "collapsed in combat")
s.minimizeCombat, s.hideCombat = false, true
ns.RefreshTracker()
assert(not tracker.shown, "hidden in combat")
combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(tracker.shown and #lines() > 0, "back after the fight")
instance = true
events.scripts.OnEvent(events, "ZONE_CHANGED_NEW_AREA")
assert(tracker.shown and #lines() == 0, "collapsed in an instance by default")
instance = false
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
assert(#lines() > 0)

-- Background, border, background on mouseover, fading tracker.
s.backdrop, s.border, s.backdropColor = true, true, {r = .1, g = .2, b = .3, a = .6}
ns.RefreshTracker()
assert(tracker.backdrop and tracker.bg[4] == .6 and tracker.bg[1] == .1 and tracker.edge[4] == 1)
s.backdropHover = true
tracker.scripts.OnUpdate(tracker, .1)
assert(tracker.bg[4] == 0 and tracker.edge[4] == 0, "background waits for the mouse")
mouseOver = true
tracker.scripts.OnUpdate(tracker, .1)
assert(tracker.bg[4] == .6, "background on mouseover")
s.backdrop, s.border, s.backdropHover = false, false, false
ns.RefreshTracker()
assert(rawget(tracker, "backdrop") == nil, "background removed")
s.fade, mouseOver = true, false
for _ = 1, 10 do tracker.scripts.OnUpdate(tracker, .1) end
assert(tracker.alpha == 0, "faded away from the mouse")
mouseOver = true
for _ = 1, 10 do tracker.scripts.OnUpdate(tracker, .1) end
assert(tracker.alpha == 1, "shown under the mouse")
s.fade = false

-- Lock, drag and grow corner.
s.locked = true
header.scripts.OnMouseDown(header)
header.scripts.OnDragStart(header)
assert(not rawget(tracker, "moving"), "locked: no drag")
s.locked = false
header.scripts.OnDragStart(header)
tracker.left, tracker.top = 200, 600
header.scripts.OnDragStop(header)
assert(db.trackerPosition.x == .2 and db.trackerPosition.y == .75 and db.trackerPosition.point == nil)
tracker.height = 100
ns.SetTrackerGrow("BOTTOMRIGHT")
assert(db.trackerPosition.point == "BOTTOMRIGHT" and db.trackerPosition.x == (200 + 240) / 1000
    and db.trackerPosition.y == 500 / 800, "kept in place, anchored by its bottom right corner")
assert(tracker.point[1] == "BOTTOMRIGHT" and tracker.point[3] == "BOTTOMLEFT")

-- Out-of-range or broken settings are repaired.
db.trackerStyle = {width = 999, padding = -3, sizeQuest = 40, colors = "pink", fontQuest = "comic", backdropColor = {r = 2},
    zoneSort = "random", bindShare = "middle", heightRatio = 3}
s = ns.TrackerStyle()
assert(s.width == 500 and s.padding == 2 and s.sizeQuest == 26 and s.colors == "minimal" and s.fontQuest == "friz")
assert(s.backdropColor.r == 1 and s.backdropColor.a == 1 and s.zoneSort == "alphabetical" and s.bindShare == "shiftleft"
    and s.heightRatio == 20)
assert(ns.TrackerUsesProximity() == false)
s.questSort = "proximity"
ns.RefreshTracker()
assert(ns.TrackerUsesProximity() == true, "nearest-first sorting asks for regular refreshes")

-- The options window: built on demand, each control changes the tracker.
ns.ToggleTrackerOptions()
local panel
for _, f in ipairs(frames) do if f.name == "EZpexTrackerOptionsFrame" then panel = f end end
assert(panel and panel.shown, "options window opens")
local function control(caption)
    for _, f in ipairs(frames) do
        if f.kind == "FontString" and f.text == caption then return f.parent ~= panel and f.parent or f end
    end
end
local levelBox = control(L.TS_LEVEL)
assert(levelBox.checked == true)
levelBox.checked = false
levelBox.scripts.OnClick(levelBox)
assert(ns.TrackerStyle().level == false, "level checkbox")
local zoneBox = control(L.TS_CURRENT_ZONE)
zoneBox.checked = true
zoneBox.scripts.OnClick(zoneBox)
assert(ns.TrackerStyle().currentZone == true, "current zone checkbox")
local hide = control(L.TS_HIDE_COMBAT)
local minimize = control(L.TS_MIN_COMBAT)
minimize.checked = true
minimize.scripts.OnClick(minimize)
hide.checked = true
hide.scripts.OnClick(hide)
assert(ns.TrackerStyle().hideCombat and not ns.TrackerStyle().minimizeCombat and minimize.checked == false,
    "collapse and hide in combat exclude each other, as in Questie")
-- Arrow buttons: the buttons right after a value's text.
local function buttonsAfter(caption, count)
    local found, list = false, {}
    for _, f in ipairs(frames) do
        if found and f.kind == "Button" and f.parent == panel then list[#list + 1] = f end
        if #list == (count or 2) then return table.unpack(list) end
        if f.kind == "FontString" and f.parent == panel and f.text == caption then found = true end
    end
end
local _, nextColor = buttonsAfter(L.TS_COLORS:format(L.TS_COLOR_minimal))
nextColor.scripts.OnClick(nextColor)
assert(ns.TrackerStyle().colors == "white", "colour mode cycles")
local _, nextSort = buttonsAfter(L.TS_QUEST_SORT:format(L.TS_SORT_proximity))
nextSort.scripts.OnClick(nextSort)
assert(ns.TrackerStyle().questSort == "level", "quest sort cycles")
local previousKey = buttonsAfter(L.TS_BIND_Share:format(L.KEY_shiftleft))
previousKey.scripts.OnClick(previousKey)
assert(ns.TrackerStyle().bindShare == "left", "shortcut cycles")
local minus = buttonsAfter(L.TS_WIDTH:format(500))
minus.scripts.OnClick(minus)
assert(ns.TrackerStyle().width == 490 and tracker.width == 490, "width step")
local _, _, smaller, bigger = buttonsAfter(L.TS_FONT_ZONE:format("Friz Quadrata") .. ", 12", 4)
bigger.scripts.OnClick(bigger)
assert(ns.TrackerStyle().sizeZone == 13, "zone font size")
local reset
for _, f in ipairs(frames) do if f.kind == "Button" and f.parent == panel and f.text == L.TS_RESET then reset = f end end
reset.scripts.OnClick(reset)
assert(ns.TrackerStyle().width == 240 and ns.TrackerStyle().colors == "minimal", "reset to Questie's defaults")
ns.ToggleTrackerOptions()
assert(not panel.shown)
-- The settings panel: "Include untracked quests" (Joey, 08.12.2026).
db.gap, db.gapBelow, db.allQuests, db.arrow, db.mobIcons, db.alwaysPlates = 2, false, false, true, true, true
ns.RouteStyle = {current = {key = "lisere"}}
local allSet
ns.SetAllQuests = function(v) allSet = v end
ns.ToggleOptions()
local allBox
for _, w in ipairs(frames) do
    if w.kind == "FontString" and w.text == "Inclure les quêtes non suivies" then allBox = w.parent end
end
assert(allBox and allBox.kind == "CheckButton" and allBox.checked == false, "no untracked quests option in the panel")
allBox.checked = true
allBox.scripts.OnClick(allBox)
assert(allSet == true, "the option is not passed on")
print("Suivi façon Questie : liste par zones, tri, filtres, raccourcis, menu, défilement, couleurs, polices, réduction, combat, fond, fondu, coin et fenêtre de réglages")
