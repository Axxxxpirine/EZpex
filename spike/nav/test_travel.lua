-- lua spike/nav/test_travel.lua /path/to/packaged/AddOns/EZpex
local root = assert(arg[1])
local now, hasStone, usable, enabled, start, duration, dead, flying = 500, 1, true, 1, 0, 0, false, false
local bind = "Sombre-comté"
GetTime = function() return now end
UnitFactionGroup = function() return "Alliance" end
UnitOnTaxi = function() return flying end
UnitIsDeadOrGhost = function() return dead end
UnitAffectingCombat = function() return false end
GetUnitSpeed = function() return 0, 7 end
GetBindLocation = function() return bind end
C_Item = {
    GetItemCount = function(id) return id == 6948 and hasStone or 0 end,
    IsUsableItem = function() return usable end,
}
C_Container = { GetItemCooldown = function() return start, duration, enabled end }
C_Map = { GetAreaInfo = function(area) if area == 42 then return "Sombre-comté" end end }
GetTaxiMapID = function() return 1415 end
C_TaxiMap = { GetAllTaxiNodes = function() return {
    { nodeID = 12, state = 0, name = "Sombre-comté" }, { nodeID = 2, state = 1, name = "Hurlevent" },
    { nodeID = 4, state = 2, name = "Colline des Sentinelles" },
} end }
local ns = {}
GetLocale = function() return "frFR" end
for _, file in ipairs({"locale.lua", "travel.lua", "TravelPlanner.lua", "TravelNetwork.lua"}) do
    local loader = loadfile(root .. "/" .. file)
    if loader then loader("EZpex", ns) end
end
assert(ns.TravelLeg, "missing packaged journey planner")
local function world(map, x, y, z) return { map = map, x = x, y = y, z = z } end
local darkshire, stormwind = world(0, -10515.5, -1261.7, 41.3), world(0, -8840.6, 489.7, 109.6)
local inn = world(0, -10500, -1160)
local pier = world(0, -8651, 1332.3, 5.6)
local dock = world(1, 6544.8, 930.2, 5.9)
darkshire.uiMapID, inn.uiMapID, stormwind.uiMapID, pier.uiMapID, dock.uiMapID = 1431, 1431, 1453, 1453, 1439
local saved = {}
local function leg(a,b,allowed) return ns.TravelLeg(a,b,allowed,saved) end
local point, label, state = leg(stormwind, inn, true)
assert(not point and state == "hearth" and label:find("Sombre%-comté") and label:find("min"), "localized bound inn and estimated gain")
for _, reject in ipairs({"disabled", "missing", "unusable", "cooldown", "unknown", "dead", "off"}) do
    hasStone, usable, enabled, start, duration, dead = 1, true, 1, 0, 0, false
    if reject == "missing" then hasStone = 0 elseif reject == "unusable" then usable = false
    elseif reject == "disabled" then enabled = 0 elseif reject == "cooldown" then start, duration = 400, 3600
    elseif reject == "unknown" then start, duration = nil, nil elseif reject == "dead" then dead = true end
    point, label, state = leg(stormwind, inn, reject ~= "off")
    assert(state ~= "hearth", "suggested an unavailable hearth: " .. reject)
end
hasStone, usable, enabled, start, duration, dead = 1, true, 1, 0, 0, false
-- Global cooldown (1.5s) must not look like the 1-hour hearthstone cooldown.
start, duration = now, 1.5
point, label, state = leg(stormwind, inn, true)
assert(not point and state == "hearth", "GCD must not disable hearthstone suggestion")
start, duration = 0, 0
bind = "Auberge locale"
point, label, state = leg(stormwind, inn, true)
assert(state ~= "hearth", "guessed an unknown bind")
ns.TravelEvent("HEARTHSTONE_BOUND", inn, saved)
point, label, state = leg(stormwind, inn, true)
assert(not point and state == "hearth" and label:find(bind), "remember observed bind")
point, label, state = leg(inn, darkshire, true)
assert(state ~= "hearth", "spent hearth on a short walk")
bind = "Autre auberge"
point, label, state = leg(stormwind, inn, true)
assert(state ~= "hearth", "reused the previous inn after rebind")
point, label, state = leg(darkshire, stormwind, false)
assert(state ~= "fly", "guessed a flight before seeing the flight map")
ns.TravelEvent("TAXIMAP_OPENED", darkshire, saved)
point, label, state = leg(darkshire, stormwind, false)
assert(not point and state == "fly" and label:find("Hurlevent"), "known flight to localized destination")
flying = true
point, label, state = leg(inn, stormwind, false)
assert(not point and state == "riding", "walker ran during a flight")
flying = false
point, label, state = leg(stormwind, stormwind, false)
assert(point == stormwind, "resume at landing")
point, label, state = leg(pier, dock, false)
assert(not point and state == "boat", "board the Forever Stormwind to Auberdine ship")
now = now + 12
point, label, state = leg(world(0, -8651, 1550), dock, false)
assert(not point and state == "riding", "walker ran at sea")
now = now + 50
point, label, state = leg(dock, dock, false)
assert(point == dock, "resume on the other continent")
local onFoot = world(1, dock.x + 45, dock.y, dock.z)
onFoot.uiMapID = dock.uiMapID
point, label, state = leg(onFoot, dock, false)
assert(point == dock and state == "walk", "final walk on the destination continent")
point, label, state = leg(pier, dock, false)
assert(not point and state == "boat", "teleport during final walk must replan immediately")
point, label, state = leg(stormwind, dock, false)
assert(point and point.map == 0 and label, "walk to an intermediate point on this continent")
print("Travel: localized and learned hearth, availability, known flights, ship crossing, disembarkation")
