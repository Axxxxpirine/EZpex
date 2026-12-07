-- Public API for other addons (EZpexAPI): guidance state, arrow host, step and arrival events.
local ns, scripts, handlers, events = {}, {}, {}, {}
local position = {map = 0, x = 0, y = 0}
local function vector(x, y) return {GetXY = function() return x, y end} end
CreateVector2D = vector
C_Map = {GetWorldPosFromMapPos = function(_, vec) return 0, vec end}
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
EventRegistry = {TriggerEvent = function(_, name, ...) events[#events + 1] = {name = name, ...} end}
CreateFrame = function()
    return {RegisterEvent = function() end, SetScript = function(_, k, fn) scripts[k] = fn end}
end
ns.Path = {
    Find = function(_, from, to, callback) callback({from, to}, 100) end,
    Cancel = function() end,
}
local goal = {map = 0, x = 100, y = 200}
local travel
ns.JournalPlan = function()
    return {{key = "q1:obj", title = "Libérer la clairière", detail = "Détail", point = goal},
        {key = "q2:end", title = "Retour au village", point = {map = 0, x = 900, y = 900}}}
end
ns.TravelLeg = function(_, target) return target, travel end
ns.UpdateTracker = function() end
ns.InitMinimapButton = function() end
ns.UpdateMinimap = function() end
ns.ToggleOptions = function() end
GetLocale = function() return "frFR" end
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
assert(loadfile("spike/nav/navigation.lua"))("EZpex", ns)
assert(loadfile("spike/nav/arrow.lua"))("EZpex", ns)
local arrowWalk
ns.UpdateArrow = function(walk) arrowWalk = walk end
assert(loadfile("spike/nav/client.lua"))("EZpex", ns)
local function near(a, b) return math.abs(a - b) < 1e-6 end
local function last(name)
    for i = #events, 1, -1 do if events[i].name == name then return events[i], i end end
end

assert(EZpexAPI and EZpexAPI.version == 1)
assert(EZpexAPI.Guide() == nil, "no guidance before login")
assert(EZpexAPI.colors.ahead[3] == 1 and EZpexAPI.colors.behind[1] == 1, "arrow colours")

scripts.OnEvent(nil, "PLAYER_ENTERING_WORLD")
scripts.OnUpdate(nil, 1)
local g = EZpexAPI.Guide()
assert(g and g.mode == "quest" and g.label == "Libérer la clairière" and g.detail == "Détail"
    and g.nextTitle == "Retour au village", "quest step, detail and next step")
assert(g.map == 0 and g.headX == 0 and g.headY == 0 and not g.offPath and not g.arrived)
local length = math.sqrt(100^2 + 200^2)
assert(near(g.remaining, length), "remaining walking distance")
assert(near(g.aimX, 40 * 100 / length) and near(g.aimY, 40 * 200 / length), "aim 40 yards along the route")
assert(g.destMap == 0 and g.destX == 100 and g.destY == 200, "final destination of the quest step")
assert(arrowWalk == nil, "EZpex arrow is off by default, the API still answers")
local step = last("EZpex.StepChanged")
assert(step and step[1] == "Libérer la clairière" and step[2] == "quest")

-- Arrow host: hides the EZpex arrow only, without saving anything.
SlashCmdList.EZPEX("arrow")
scripts.OnUpdate(nil, 1 / 60)
assert(arrowWalk and arrowWalk.visible, "EZpex arrow switched on")
EZpexAPI.SetArrowHost("Dropamine")
scripts.OnUpdate(nil, 1 / 60)
assert(arrowWalk == nil and EZpexAPI.GetArrowHost() == "Dropamine", "host hides the EZpex arrow")
assert(EZpexAPI.Guide().label == "Libérer la clairière", "guidance unchanged under a host")
for key, value in pairs(EZpexCharacter) do assert(value ~= "Dropamine", "host saved in " .. key) end
EZpexAPI.SetArrowHost(nil)
scripts.OnUpdate(nil, 1 / 60)
assert(arrowWalk, "the EZpex arrow comes back")

-- A travel leg ends the walk but not the step: no arrival there.
local count = #events
travel = "Prendre le vol"
scripts.OnEvent(nil, "QUEST_LOG_UPDATE")
scripts.OnUpdate(nil, 1)
position.x, position.y = 100, 200
scripts.OnUpdate(nil, 1)
g = EZpexAPI.Guide()
assert(g.detail == "Prendre le vol" and g.remaining < 4 and not g.arrived and not last("EZpex.Arrived"),
    "travel leg is not an arrival")
assert(g.destMap == 0 and g.destX == 100 and g.destY == 200, "destination kept during a travel leg")
-- On a boat there is no walk at all: the destination is still given.
local travelLeg = ns.TravelLeg
ns.TravelLeg = function() return nil, "En bateau" end
scripts.OnEvent(nil, "QUEST_LOG_UPDATE")
scripts.OnUpdate(nil, 1)
g = EZpexAPI.Guide()
assert(g.detail == "En bateau" and g.aimX == nil and g.destX == 100 and g.destY == 200,
    "destination without a walking route")
ns.TravelLeg = travelLeg
travel = nil
scripts.OnEvent(nil, "QUEST_LOG_UPDATE")
scripts.OnUpdate(nil, 1)
scripts.OnUpdate(nil, 1)
g = EZpexAPI.Guide()
assert(g.arrived and g.aimX == nil, "arrived at the goal, nothing left to aim at")
local arrived, at = last("EZpex.Arrived")
assert(arrived and arrived[1] == "Libérer la clairière" and at > count)
scripts.OnUpdate(nil, 1)
assert(select(2, last("EZpex.Arrived")) == at, "arrival announced once")
local changes = 0
for i = count + 1, #events do if events[i].name == "EZpex.StepChanged" then changes = changes + 1 end end
assert(changes == 0, "replanning the same step is not a step change")

-- Manual destination (shift-click): a new step in manual mode.
position.x, position.y = 300, 300 -- the marked point is at (0.5, 0.8)
assert(handlers.click(WorldMapFrame, "LeftButton"))
scripts.OnUpdate(nil, 1)
g = EZpexAPI.Guide()
assert(g.mode == "manual" and g.label == ns.L.MARKED and g.nextTitle == "Libérer la clairière")
assert(g.destMap == 0 and near(g.destX, .5) and near(g.destY, .8), "final destination of the marked point")
step = last("EZpex.StepChanged")
assert(step[2] == "manual")
print("OK: EZpexAPI version, guidance, aim point, arrow host, travel leg, arrival and step events")
