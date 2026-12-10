-- The tracker's quest menu: Questie's entries and order, and what each does.
-- lua spike/nav/trackermenu_test.lua
local calls = {}
local function record(name) return function(...) calls[#calls + 1] = {name, ...} end end
local function called(name)
    for _, c in ipairs(calls) do if c[1] == name then return c end end
end
local grouped, pushable, combat, gamepad = true, true, false, false
IsInGroup = function() return grouped end
InCombatLockdown = function() return combat end
InputUtil = {IsGamepadUIEnabled = function() return gamepad end}
C_QuestLog = {IsPushableQuest = function() return pushable end, SetSelectedQuest = record("select"),
    GetSelectedQuest = function() return 99 end, RemoveQuestWatch = record("untrack")}
C_Map = {OpenWorldMap = record("map"), GetBestMapForUnit = function() return 1453 end}
GetQuestUiMapID = function() return 1429 end
QuestLogPushQuest = record("push")
SetAbandonQuest = record("abandon")
GetAbandonQuestItems = function() return nil end
GetAbandonQuestName = function() return "Kobolds" end
StaticPopup_Show = record("popup")
StaticPopup_Hide = function() end
StaticPopupDialogs = {}
ChatEdit_GetActiveWindow = function() return nil end
ChatFrame_OpenChat = record("chat")
GetLocale = function() return "frFR" end
local printed = {}
print = function(text) printed[#printed + 1] = text end

local db = {mobIcons = true}
local style = {level = true, locked = false}
local ns = {Options = function() return db end, TrackerStyle = function() return style end,
    FocusQuest = record("focus"), RefreshQuestList = record("refresh"), RefreshTracker = record("redraw"),
    ToggleQuestIcons = record("icons")}
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
assert(loadfile("spike/nav/trackermenu.lua"))("EZpex", ns)
local L = ns.L
local quest = {id = 7, index = 3, title = "Kobolds", level = 2, watched = true, mapID = 1429,
    objectives = {{text = "Kobold : 3/10"}, {text = "Bougie : 1/8"}}}

-- Questie's order.
local function captions(entries)
    local out = {}
    for _, e in ipairs(entries) do out[#out + 1] = e.title or e.text or "--" end
    return table.concat(out, " / ")
end
local entries = ns.QuestMenuEntries(quest)
local expected = table.concat({"Kobolds", L.MENU_OBJECTIVES, L.MENU_SHARE, L.MENU_FOCUS, L.MENU_MAP, L.MENU_HIDE_ICONS,
    L.MENU_MINIMIZE, L.MENU_LOG, L.MENU_LINK, L.MENU_UNTRACK, L.MENU_ABANDON, L.MENU_WOWHEAD, "--", L.MENU_LOCK, L.MENU_CANCEL}, " / ")
assert(captions(entries) == expected, captions(entries))
assert(#entries[2].submenu == 2 and entries[2].submenu[1].text == "Kobold : 3/10", "objectives submenu")
-- Alone, focused, minimized, icons hidden, not watched, locked: the entries follow.
grouped, db.focusQuest, db.collapsedQuests, db.hiddenIcons, style.locked = false, 7, {[7] = true}, {[7] = true}, true
local alone = captions(ns.QuestMenuEntries({id = 7, title = "Kobolds", objectives = {}}))
assert(not alone:find(L.MENU_SHARE, 1, true) and not alone:find(L.MENU_OBJECTIVES, 1, true) and not alone:find(L.MENU_UNTRACK, 1, true))
assert(alone:find(L.MENU_UNFOCUS, 1, true) and alone:find(L.MENU_MAXIMIZE, 1, true) and alone:find(L.MENU_SHOW_ICONS, 1, true)
    and alone:find(L.MENU_UNLOCK, 1, true), alone)
db.mobIcons = false
assert(not captions(ns.QuestMenuEntries(quest)):find(L.MENU_SHOW_ICONS, 1, true), "no icon entry while icons are off")
grouped, db.focusQuest, db.collapsedQuests, db.hiddenIcons, style.locked, db.mobIcons = true, nil, nil, nil, false, true

-- What the entries do.
local function run(caption)
    for _, e in ipairs(ns.QuestMenuEntries(quest)) do if e.text == caption then return e.run() end end
    error("no entry " .. caption)
end
run(L.MENU_SHARE)
assert(called("select")[2] == 7 and called("push") and calls[#calls][1] == "select" and calls[#calls][2] == 99,
    "share selects the quest, pushes it, then gives the selection back")
calls = {}
run(L.MENU_FOCUS)
assert(called("focus")[2] == 7)
run(L.MENU_MAP)
assert(called("map")[2] == 1429, "map of the quest's next stop")
run(L.MENU_HIDE_ICONS)
assert(called("icons")[2] == 7)
run(L.MENU_MINIMIZE)
assert(db.collapsedQuests[7] and called("redraw"))
run(L.MENU_MAXIMIZE)
assert(db.collapsedQuests[7] == nil)
calls = {}
run(L.MENU_LOG)
assert(called("select")[2] == 7 and called("map")[2] == 1429, "Forever's quest log: select, then the client opens the map")
run(L.MENU_LINK)
assert(called("chat")[2] == "[[2] Kobolds (7)]", "Questie's chat text")
run(L.MENU_UNTRACK)
assert(called("untrack")[2] == 7 and called("refresh"))
run(L.MENU_ABANDON)
assert(called("abandon") and called("popup")[2] == "ABANDON_QUEST" and called("popup")[3] == "Kobolds")
calls = {}
run(L.MENU_WOWHEAD)
assert(StaticPopupDialogs.EZPEX_WOWHEAD_URL and called("popup")[2] == "EZPEX_WOWHEAD_URL"
    and called("popup")[5] == "https://www.wowhead.com/forever/fr/quest=7")
run(L.MENU_LOCK)
assert(style.locked)
style.locked = false
assert(ns.WowheadURL(7, "enUS") == "https://www.wowhead.com/forever/quest=7")
assert(ns.WowheadURL(7, "zhTW") == "https://www.wowhead.com/forever/cn/quest=7")

-- Refusals: combat, controller mode, a quest that can't be shared.
calls, combat = {}, true
ns.QuestAction("QuestLog", quest)
ns.QuestAction("Share", quest)
assert(not called("map") and not called("push") and #printed == 2, "nothing opens or shares in combat")
combat, gamepad = false, true
ns.QuestAction("QuestLog", quest)
assert(not called("map") and printed[3]:find(L.MSG_GAMEPAD_LOG, 1, true))
gamepad, pushable = false, false
ns.QuestAction("Share", quest)
assert(not called("push") and printed[4]:find(L.MSG_NO_SHARE, 1, true))

-- The menu opens beside the quest line through the client's menu.
local root = {}
local made = {}
function root:CreateTitle(t) made[#made + 1] = "title:" .. t end
function root:CreateDivider() made[#made + 1] = "--" end
function root:CreateButton(t, fn) made[#made + 1] = t return {CreateButton = function(_, s) made[#made + 1] = ">" .. s return {} end} end
local opened
UIParent = {}
MenuUtil = {CreateContextMenu = function(owner, generator) opened = owner generator(owner, root) end}
ns.ShowQuestMenu(quest, nil)
assert(opened and made[1] == "title:Kobolds" and made[3] == ">Kobold : 3/10", table.concat(made, ","))

-- Skip / resume (Reddit request, 10.12.2026).
local skippedSet = {}
ns.SkipQuest = function(id) skippedSet[id] = true end
ns.UnskipQuest = function(id) skippedSet[id] = nil end
ns.IsQuestSkipped = function(id) return skippedSet[id] == true end
local withSkip = captions(ns.QuestMenuEntries(quest))
assert(withSkip:find(L.MENU_SKIP, 1, true), "skip entry: " .. withSkip)
for _, e in ipairs(ns.QuestMenuEntries(quest)) do if e.text == L.MENU_SKIP then e.run() end end
assert(skippedSet[7], "skip entry skips the quest")
local resumed = captions(ns.QuestMenuEntries(quest))
assert(resumed:find(L.MENU_UNSKIP, 1, true) and not resumed:find(L.MENU_SKIP, 1, true), "skipped quest offers resume")
for _, e in ipairs(ns.QuestMenuEntries(quest)) do if e.text == L.MENU_UNSKIP then e.run() end end
assert(not skippedSet[7], "resume entry takes it back")

io.write("Menu de quête : ordre de Questie, partage, guidage, carte, icônes, réduction, journal, lien, suivi, abandon, Wowhead, verrou, refus en combat\n")
