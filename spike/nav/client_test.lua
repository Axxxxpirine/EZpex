-- Exercise the normal login, journal events, settings and map-click entry points.
local ns, scripts, handlers, state = {}, {}, {}, {}
local calls, plannerCalls, position = {}, 0, { map = 0, x = 0, y = 0 }
local function vector(x, y)
    return { GetXY = function() return x, y end }
end
CreateVector2D = vector
C_Map = { GetWorldPosFromMapPos = function(_, vec) return 0, vec end }
UnitPosition = function() return position.x, position.y, nil, position.map end
UnitFactionGroup = function() return "Alliance" end
WorldMapFrame = {
    IsShown = function() return false end, GetMapID = function() return 1431 end,
    GetNormalizedCursorPosition = function() return 0.5, 0.8 end,
    AddCanvasClickHandler = function(_, cb) handlers.click = cb end,
}
IsShiftKeyDown = function() return true end
IsAltKeyDown = function() return false end
IsControlKeyDown = IsAltKeyDown
SlashCmdList = {}
CreateFrame = function()
    return { RegisterEvent = function() end, SetScript = function(_, k, fn) scripts[k] = fn end }
end
ns.Path = {
    Find = function(map, from, to, callback)
        calls[#calls+1] = {from=from, to=to}
        callback({from, to}, 100)
    end,
    Cancel = function() end,
}
local a = {map=0,x=100,y=200}
local b = {map=0,x=200,y=400}
local function entry(name,point)
    return {key=name,title=name,detail="Détail",quest="Détail",level=12,have=1,need=3,questID=5,kind="objective",point=point}
end
ns.JournalPlan = function(player, gap)
    plannerCalls=plannerCalls+1
    assert(gap==2)
    return {entry("Libérer la clairière",a),entry("Retour au village",b)}
end
ns.TravelLeg = function(_,target,allowHearth) state.hearth=allowHearth;return target end
ns.UpdateTracker = function(model) state.hud=model end
ns.InitMinimapButton = function() end
ns.UpdateMinimap = function() end
ns.ToggleOptions = function() state.settings=true end
ns.QuestTargets = function() return {[6]="kill"} end
ns.SetQuestTargets = function(list) state.targets=list end
ns.EnableNameplateIcons = function(db) state.mobIcons=db.mobIcons state.always=db.alwaysPlates end
GetLocale = function() return "frFR" end
assert(loadfile("spike/nav/locale.lua"))("EZpex",ns)
assert(loadfile("spike/nav/navigation.lua"))("EZpex",ns)
assert(loadfile("spike/nav/client.lua"))("EZpex",ns)
scripts.OnEvent(nil,"PLAYER_ENTERING_WORLD")
scripts.OnUpdate(nil,1)
assert(state.hud and state.hud.title=="Libérer la clairière","no free-mode objective at login")
assert(state.hud.nextTitle=="Retour au village" and calls[#calls].to==a)
assert(state.hud.quest=="Détail" and state.hud.level==12 and state.hud.have==1 and state.hud.need==3
    and state.hud.questID==5 and not state.hud.complete,"Questie-style quest line data")
assert(state.mobIcons==true and EZpexCharacter.mobIcons==true,"quest icons on by default")
assert(state.targets and state.targets[6]=="kill","quest targets sent to the nameplates")
state.targets=nil
ns.SetMobIcons(false)
assert(state.mobIcons==false and EZpexCharacter.mobIcons==false)
scripts.OnEvent(nil,"QUEST_LOG_UPDATE")
scripts.OnUpdate(nil,1)
assert(state.targets==nil,"no target lookup with the icons off")
ns.SetMobIcons(true)
assert(state.mobIcons==true and state.targets[6]=="kill")
assert(state.always==true and EZpexCharacter.alwaysPlates==true,"always-show nameplates on by default")
ns.SetAlwaysPlates(false)
assert(state.always==false and EZpexCharacter.alwaysPlates==false)
ns.SetAlwaysPlates(true)
local count=#calls
for i=1,3 do scripts.OnEvent(nil,"QUEST_LOG_UPDATE") end
scripts.OnUpdate(nil,1)
assert(#calls==count,"unchanged quest triggered new route")
assert(handlers.click(WorldMapFrame,"LeftButton"))
assert(state.hud.mode=="GPS" and calls[#calls].to.x==0.5)
assert(SLASH_EZPEX2=="/eznav")
SlashCmdList.EZPEX("reprendre")
assert(state.hud.mode==nil and state.hud.title=="Libérer la clairière")
assert(calls[#calls].to==a)
SlashCmdList.EZPEX("")
assert(state.settings)

-- /ezpex munitions: the vendor of the ranged weapon's ammunition becomes the GPS goal.
local printed, vendorQuery, ranged = {}, nil, 2
local realPrint = print
print = function(text) printed[#printed + 1] = text end
local shop = {map = 0, x = 300, y = 120}
ns.NearestAmmoVendor = function(pos, kinds, side)
    vendorQuery = {pos = pos, kinds = kinds, side = side}
    if kinds == 1 then return nil end
    return {map = shop.map, x = shop.x, y = shop.y, uiMapID = 1431, name = "Gavin", npc = 9}, 230.4
end
INVSLOT_RANGED = 18
GetInventoryItemID = function(_, slot) assert(slot == 18) return ranged and 2508 end
C_Item = {GetItemInfoInstant = function() return 2508, "Weapon", "Guns", "", 0, 2, ranged end}
C_Map.GetMapInfo = function(id) return {name = id == 1431 and "Bois de la Pénombre"} end
C_Map.GetMapPosFromWorldPos = function() return 1431, vector(0.734, 0.452) end
ranged = 3
SlashCmdList.EZPEX("munitions")
assert(vendorQuery.kinds == 2 and vendorQuery.side == "A", "a gun asks for bullets on the player's side")
assert(state.hud.mode == "GPS" and state.hud.title == "Acheter des balles chez Gavin")
assert(calls[#calls].to.x == 300 and calls[#calls].to.y == 120)
assert(printed[1]:find("Acheter des balles chez Gavin · Bois de la Pénombre 73.4, 45.2 · 230 m à vol d'oiseau", 1, true), printed[1])
SlashCmdList.EZPEX("reprendre")
assert(state.hud.mode == nil)
ranged = 2
SlashCmdList.EZPEX("ammo")
assert(vendorQuery.kinds == 1 and state.hud.mode == nil, "a bow asks for arrows; none known keeps the quests")
assert(printed[#printed]:find("Aucun marchand de munitions", 1, true))
ranged = nil
SlashCmdList.EZPEX("ammo")
assert(vendorQuery.kinds == 3, "without a ranged weapon, either kind")
SlashCmdList.EZPEX("munitions balles")
assert(vendorQuery.kinds == 2 and state.hud.title == "Acheter des balles chez Gavin", "the word picks the kind")
SlashCmdList.EZPEX("reprendre")

-- /ezpex classe: the trainer of the character's class, side and level.
local trainerQuery
UnitClass = function() return "Mage", "MAGE", 8 end
UnitLevel = function() return 14 end
ns.NearestClassTrainer = function(pos, class, side, level)
    trainerQuery = {class = class, side = side, level = level}
    return {map = 0, x = 410, y = 90, z = 63.9, uiMapID = 1429, name = "Zaldimar", npc = 328}, 51
end
SlashCmdList.EZPEX("classe")
assert(trainerQuery.class == "MAGE" and trainerQuery.side == "A" and trainerQuery.level == 14)
assert(state.hud.mode == "GPS" and state.hud.title == "S'entraîner chez Zaldimar")
assert(calls[#calls].to.x == 410 and calls[#calls].to.z == 63.9, "the trainer's floor goes to the walk")
assert(printed[#printed - 1]:find("S'entraîner chez Zaldimar", 1, true))
SlashCmdList.EZPEX("reprendre")
ns.NearestClassTrainer = function() return nil end
SlashCmdList.EZPEX("trainer")
assert(state.hud.mode == nil and printed[#printed]:find("Aucun maître de classe", 1, true))
print = realPrint
local town={map=0,x=500,y=500}
local delivery={key="ready",title="Rendre au village",point=town,localTurnIn=true}
ns.HasNearbyTurnIn=function(pos,points)
    return points and points[1]==town and (pos.x-town.x)^2+(pos.y-town.y)^2<=150^2
end
ns.JournalPlan=function(pos)
    return {ns.HasNearbyTurnIn(pos,{town}) and delivery or entry("Aller chasser",a)},nil,{town}
end
scripts.OnEvent(nil,"QUEST_LOG_UPDATE")
scripts.OnUpdate(nil,1)
assert(state.hud.title=="Aller chasser")
position.x,position.y=500,500
scripts.OnUpdate(nil,3)
assert(state.hud.title==delivery.title,"walking into town must pick up a ready hand-in without a journal event")
-- Skip the current quest (Reddit, 10.12.2026): the step's button, the
-- tracker list mark, all skipped, then "Resume quests" brings them back.
local seenSkip
ns.JournalPlan=function(pos,gap,below,focus,all,skipped)
    seenSkip=skipped
    if skipped and skipped[5] then return {},ns.L.ALL_SKIPPED end
    return {entry("Aller chasser",a)}
end
position.x,position.y=0,0
scripts.OnEvent(nil,"QUEST_LOG_UPDATE")
scripts.OnUpdate(nil,1)
assert(state.hud.canSkip and not state.hud.allSkipped,"a quest step can be skipped")
realPrint=print
local said
print=function(text) said=text end
SlashCmdList.EZPEX("passer")
print=realPrint
assert(EZpexCharacter.skippedQuests[5] and seenSkip and seenSkip[5],"skip sends the quest to the planner")
assert(said and said:find("passée",1,true),"skip is announced: "..tostring(said))
assert(state.hud.allSkipped and not state.hud.canSkip and state.hud.skipped[5],"all skipped: resume shown")
assert(ns.IsQuestSkipped(5))
print=function() end
ns.ResumeAll()
print=realPrint
assert(EZpexCharacter.skippedQuests==nil and state.hud.title=="Aller chasser" and not state.hud.allSkipped,"resume takes them back")
ns.SkipQuest(5)
ns.FocusQuest(5)
assert(not ns.IsQuestSkipped(5) and EZpexCharacter.focusQuest==5,"guiding to a skipped quest takes it back")
ns.FocusQuest(nil)
-- "Hand in all completed quests": only the ready hand-ins, until none is left.
local toHandIn, askedAll, askedFocus = {delivery, entry("Rendre à la tour", b)}, nil, nil
ns.JournalPlan=function(pos,gap,below,focus,all,skipped,turnins)
    askedFocus=focus
    if turnins then askedAll=all return toHandIn,#toHandIn==0 and ns.L.TURNINS_NONE or nil end
    return {entry("Aller chasser",a)}
end
print=function(text) said=text end
ns.FocusQuest(5)
SlashCmdList.EZPEX("rendus")
assert(said:find("Quêtes à rendre : 2",1,true),said)
assert(ns.TurnInsActive() and state.hud.mode=="Rendus" and state.hud.title=="Rendre au village"
    and state.hud.nextTitle=="Rendre à la tour" and EZpexCharacter.focusQuest==nil,"the tour replaces the usual route")
assert(handlers.click(WorldMapFrame,"LeftButton") and state.hud.mode=="GPS")
ns.ResumeAll()
assert(state.hud.mode=="Rendus","a GPS detour comes back to the tour")
ns.ResumeAll()
assert(not ns.TurnInsActive() and state.hud.mode==nil and state.hud.title=="Aller chasser","the resume button leaves the tour")
ns.ToggleTurnIns()
ns.FocusQuest(5)
assert(not ns.TurnInsActive() and askedFocus==5,"guiding to one quest leaves the tour")
ns.FocusQuest(nil)
ns.ToggleTurnIns()
local full=toHandIn
toHandIn={}
scripts.OnEvent(nil,"QUEST_TURNED_IN")
scripts.OnUpdate(nil,1)
toHandIn=full
scripts.OnUpdate(nil,1)
assert(ns.TurnInsActive() and state.hud.title=="Rendre au village","a log empty for a moment keeps the tour")
toHandIn={}
scripts.OnEvent(nil,"QUEST_TURNED_IN")
for _=1,4 do scripts.OnUpdate(nil,1) end
assert(not ns.TurnInsActive() and said:find("Tout est rendu",1,true) and state.hud.title=="Aller chasser","the tour ends by itself")
ns.ToggleTurnIns()
assert(not ns.TurnInsActive() and said:find("Aucune quête terminée",1,true),"nothing to hand in")
print=realPrint
-- All five spots fail. Keep trying while moving, without repeating a full
-- search (including the start without height) every twelve yards.
local hunt = entry("Gardiens", a)
local c, d, e = {map=0,x=300,y=500}, {map=0,x=400,y=550}, {map=0,x=500,y=650}
hunt.alternates = {b,c,d,e}
ns.JournalPlan = function() return {hunt} end
UnitPosition = function() return position.x, position.y, 10, position.map end
local reachable, failure = nil, "unreachable"
ns.Path.Find = function(_, from, to, done)
    calls[#calls+1] = {from=from, to=to}
    if reachable == to then return done({from,to}, 100) end
    done(nil, failure)
end
local function advance(dx)
    position.x = position.x + dx
    scripts.OnUpdate(nil,3)
end
calls = {}
ns.RefreshQuestList()
assert(#calls == 6 and not calls[2].from.z and calls[6].to == e, "initial search missed a spot")
advance(12)
assert(#calls == 6, "retry too soon")
for _, target in ipairs({a,b,c,d,e,a}) do
    calls = {}
    advance(13)
    assert(#calls == 1 and calls[1].to == target and calls[1].from.z == 10,
        "expected one retry from the tracked floor, got " .. #calls)
    scripts.OnEvent(nil,"PLAYER_REGEN_ENABLED")
    scripts.OnEvent(nil,"QUEST_LOG_UPDATE")
    advance(0)
    assert(#calls == 1, "repeated a failed spawn search without moving")
end
reachable = b
advance(13)
assert(EZpexAPI.Guide().destX == b.x and not state.hud.travel, "retry missed a reachable alternate")

-- Replanning gives fresh tables. If the last reachable alternate fails
-- after a detour, the original spawn must still be an option.
hunt.alternates[1] = {map=b.map,x=b.x,y=b.y}
ns.RefreshQuestList()
calls, reachable, failure = {}, a, "offmesh"
advance(-60)
assert(#calls == 2 and calls[1].to.x == b.x and calls[2].to == a,
    "the last alternate was duplicated or the original spawn lost")
assert(EZpexAPI.Guide().destX == a.x and hunt.alternates[1].x == b.x, "wrong destination or changed plan")

-- A new step must get its full search, even at the same coordinates.
calls, reachable = {}, nil
hunt.key = "Autre groupe"
ns.RefreshQuestList()
assert(#calls == 5, "new group did not get the full search")
advance(13)
assert(#calls == 6, "offmesh triggered the entire group again")
calls, reachable = {}, e
hunt.key = "Dernier groupe"
ns.RefreshQuestList()
assert(#calls == 5 and EZpexAPI.Guide().destX == e.x, "retry cursor leaked to the next step")
-- A budget interruption is not an exhausted group. The next attempt can
-- still reach the last spot without another four movements.
calls, reachable, failure = {}, nil, "budget"
hunt.key = "Recherche interrompue"
ns.RefreshQuestList()
assert(#calls == 1, "budget interruption searched more spots")
calls, reachable, failure = {}, e, "offmesh"
advance(13)
assert(#calls == 5 and EZpexAPI.Guide().destX == e.x, "interrupted search treated as a failed group")

-- An intermediate travel leg must never try the objective's spawns.
calls, reachable = {}, nil
ns.TravelLeg = function() return town, "Vol" end
ns.RefreshQuestList()
advance(13)
assert(#calls == 2 and calls[1].to == town and calls[2].to == town, "spawn retry on a travel leg")
print("OK: login, journal, HUD, same destination, manual priority, quest resumption, settings, skip, spawn retries")
