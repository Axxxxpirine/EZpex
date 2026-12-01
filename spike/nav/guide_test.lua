-- Exercise the actual compiled Polestar chapters without a running game.
-- lua spike/nav/guide_test.lua /path/to/packaged/AddOns
local root = assert(arg[1])
local name = "EZpex_Guides_frFR"
local ns = {}
GetLocale = function() return "frFR" end
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
local player = {map=1, x=10310, y=820, z=1325, uiMapID=1438}
local faction, race, class, level, zone = "Alliance","NightElf","HUNTER",1,1438
local held, completed, objectives, ready = {}, {}, {}, {}
local loads = 0
C_AddOns = {LoadAddOn=function(id)
    assert(id == name)
    loads = loads+1
    assert(loadfile(root.."/"..id.."/Guides.lua"))()
    return true
end}
UnitFactionGroup = function() return faction end
UnitRace = function() return race,race end
UnitClass = function() return class,class end
UnitLevel = function() return level end
C_Map = {GetBestMapForUnit=function() return zone end,
    GetMapInfo=function(id) if id == 1439 then return {name="Sombrivage"} end end}
C_QuestLog = {
    IsOnQuest=function(id) return held[id] or false end,
    IsQuestFlaggedCompleted=function(id) return completed[id] or false end,
    IsComplete=function(id) return ready[id] or false end,
    GetQuestObjectives=function(id) return objectives[id] end,
    GetNumQuestLogEntries=function() return next(held) and 1 or 0 end,
}
assert(loadfile("spike/nav/guide.lua"))("EZpex",ns)
assert(loads == 0, "the guide must stay unloaded in free mode")
local saved = {}
local function plan()
    local list = ns.GuidePlan(player,saved)
    return list[1],list[2]
end

local current, following = plan()
assert(loads == 1 and saved.guideId == "forever/alliance/nightelf/01-teldrassil")
assert(current.questID == 456 and current.title:match("^Accepter") and following.questID == 458)
assert(current.detail:match("Conservateur Ilthalaine") and current.note:match("arbre"))
assert(current.point.map == 1 and current.point.uiMapID == 1438 and current.point.z == 1326.5)
assert(math.abs(current.point.x-(11831.25-3393.75*0.4476)) < 0.02)
assert(math.abs(current.point.y-(3814.583-5091.666*0.5867)) < 0.02)
held[456] = true
current,following = plan()
assert(current.questID == 458 and current.kind == "accept" and following.questID == 458 and following.kind == "turnin")
held[458] = true
assert(plan().kind == "turnin")
assert(ns.GuideMove(player,saved,-1))
assert(plan().kind == "accept" and plan().questID == 458)
assert(ns.GuideMove(player,saved,1))
assert(plan().kind == "turnin")
ns.GuideEvent("QUEST_TURNED_IN",saved,458)
held[458] = nil
assert(plan().questID == 459)
held[459],held[97977] = true,true
objectives[456] = {{type="monster",finished=false,numFulfilled=3,numRequired=7},
                   {type="monster",finished=false,numFulfilled=0,numRequired=4}}
current,following = plan()
assert(current.kind=="kill" and current.title:match("Jeune sabre") and current.detail:match("3/7"))
objectives[456][1].finished = true
assert(plan().title == following.title)

local nightelf = saved.guideId
local pos = saved.guideCursors[nightelf].index
local list = ns.GuideList(player,saved)
assert(#list > 25)
for _, g in ipairs(list) do
    assert(not g.id:match("horde") and not g.id:match("/human/"))
    if g.id == nightelf then assert(g.selected and g.title:match("1–13")) end
end
assert(ns.GuideSelect(player,saved,"forever/alliance/03-darkshore-return"))
assert(not ns.GuideSelect(player,saved,"forever/horde/02-the-barrens"))
assert(ns.GuideSelect(player,saved,nightelf))
assert(plan().title == following.title and saved.guideCursors[nightelf].index == pos)

saved, held, completed, ready, objectives = {},{[948]=true},{},{[948]=true},{}
faction,race,class,level,zone = "Alliance","Human","WARRIOR",22,1439
current,following = plan()
assert(saved.guideId == "forever/alliance/03-darkshore-return")
assert(current.questID == 948 and current.kind == "turnin")
assert(current.point.uiMapID == 1439 and following and not following.key:match("nightelf"))
ns.GuideEvent("QUEST_TURNED_IN",saved,948)
held[948] = nil
assert(plan().questID ~= 948)
local available = ns.GuideList(player,saved)
for _, g in ipairs(available) do if g.selected then assert(g.title:match("Sombrivage")) end end

saved, held, completed, ready, objectives = {}, {}, {}, {}, {}
faction,race,class,level,zone = "Horde","Troll","SHAMAN",1,1411
assert(plan() and saved.guideId == "forever/horde/troll/01-durotar")
assert(ns.GuideSelect(player,saved,"forever/40-50/shendralas"))
local hordeChapter = saved.guideId
local stepsCount = 0
local hordeGuide
for _,g in ipairs(EZpexGuideData) do if g.id == hordeChapter then hordeGuide=g end end
for _,s in ipairs(hordeGuide.steps()) do stepsCount=stepsCount+#s.goals end
saved.guideCursors[hordeChapter].index = stepsCount+1
assert(plan() and saved.guideId == "forever/horde/40-50/03-feralas")

-- Arrival and restrictions are tested against a real tagged Era waypoint.
faction,race,class,level,zone = "Alliance","NightElf","HUNTER",8,1438
saved = {}
assert(ns.GuideSelect(player,saved,nightelf))
local guide
for _,g in ipairs(EZpexGuideData) do if g.id==nightelf then guide=g end end
local ordinal, cave, hunter = 0
for _, step in ipairs(guide.steps()) do
    for _, o in ipairs(step.goals) do
        ordinal = ordinal+1
        if not cave and o.t=="goto" and o.point and o.point.uiMapID==1438 then cave=ordinal end
        if o.t=="accept" and o.quest==3116 then hunter=ordinal end
    end
end
saved.guideCursors[nightelf].index=hunter
assert(plan().questID==3117, "skip the preceding warrior-only quest")
saved.guideCursors[nightelf].index=cave
current=plan()
assert(current.kind=="goto")
player=current.point
assert(plan().key ~= current.key, "arriving at the authored waypoint must advance")

local count,goals = 0,0
for _,g in ipairs(EZpexGuideData) do
    count=count+1
    assert(g.minLevel>=1 and g.maxLevel<=60)
    for _,step in ipairs(g.steps()) do
        for _,o in ipairs(step.goals) do
            goals=goals+1
            if o.point then assert(o.point.uiMapID and o.point.x and o.point.y) end
        end
    end
end
assert(count>=60 and goals>10000)
print(("Guide OK · %d chapitres · %d objectifs · 2 factions, journal, position, classes, reprise"):format(count,goals))
