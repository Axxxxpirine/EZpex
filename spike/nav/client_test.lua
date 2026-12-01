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
    return {key=name,title=name,detail="Détail",point=point}
end
ns.JournalPlan = function(player, gap)
    plannerCalls=plannerCalls+1
    assert(gap==2)
    return {entry("Libérer la clairière",a),entry("Retour au village",b)}
end
ns.GuidePlan = function() return {entry("Suivre le guide",b)} end
ns.TravelLeg = function(_,target,allowHearth) state.hearth=allowHearth;return target end
ns.UpdateTracker = function(model) state.hud=model end
ns.InitMinimapButton = function() end
ns.UpdateMinimap = function() end
ns.ToggleOptions = function() state.settings=true end
GetLocale = function() return "frFR" end
assert(loadfile("spike/nav/locale.lua"))("EZpex",ns)
assert(loadfile("spike/nav/navigation.lua"))("EZpex",ns)
assert(loadfile("spike/nav/client.lua"))("EZpex",ns)
scripts.OnEvent(nil,"PLAYER_ENTERING_WORLD")
scripts.OnUpdate(nil,1)
assert(state.hud and state.hud.title=="Libérer la clairière","no free-mode objective at login")
assert(state.hud.nextTitle=="Retour au village" and calls[#calls].to==a)
local count=#calls
for i=1,3 do scripts.OnEvent(nil,"QUEST_LOG_UPDATE") end
scripts.OnUpdate(nil,1)
assert(#calls==count,"unchanged quest triggered new route")
assert(handlers.click(WorldMapFrame,"LeftButton"))
assert(state.hud.mode=="GPS" and calls[#calls].to.x==0.5)
SlashCmdList.EZPEX("guide")
assert(state.hud.mode=="GPS","guide switch must preserve manual GPS")
assert(SLASH_EZPEX2=="/eznav")
SlashCmdList.EZPEX("reprendre")
assert(state.hud.mode=="Guide" and state.hud.title=="Suivre le guide")
assert(calls[#calls].to==b)
SlashCmdList.EZPEX("")
assert(state.settings)
local town={map=0,x=500,y=500}
local delivery={key="ready",title="Rendre au village",point=town,localTurnIn=true}
ns.HasNearbyTurnIn=function(pos,points)
    return points and points[1]==town and (pos.x-town.x)^2+(pos.y-town.y)^2<=150^2
end
ns.JournalPlan=function(pos)
    return {ns.HasNearbyTurnIn(pos,{town}) and delivery or entry("Aller chasser",a)},nil,{town}
end
SlashCmdList.EZPEX("libre")
position.x,position.y=500,500
scripts.OnUpdate(nil,3)
assert(state.hud.title==delivery.title,"walking into town must pick up a ready hand-in without a journal event")
print("OK: login, journal, HUD, same destination, manual priority, guide resumption, settings")
