-- lua spike/nav/floor_test.lua [installed AddOns directory or build]
-- The floor under the player, which the client never reports (height 0).
local ns = {}
assert(loadfile("spike/nav/navigation.lua"))("EZpex", ns)

-- Stub cells: surfaces as {z, area, marks}.
local cells = {}
local function at(x) return cells[math.floor(x / 8)] or {} end
local function surfacesAt(_, x, _, out, areas)
    local list = at(x)
    for i, s in ipairs(list) do out[i], areas[i], out[-i] = s[1], s[2] or 0, s[3] or 0 end
    return #list
end
local f = ns.NewFloorFollower(surfacesAt)
local function walk(from, to, check)
    local step = from < to and 2 or -2
    for x = from, to, step do f:update(0, x, 0); if check then check(x) end end
end

-- Open ground settles at once; a city street keeps above its buried ground.
for i = 0, 9 do cells[i] = {{94}} end
for i = 10, 19 do cells[i] = {{48, 0, 0}, {95, 7, 2}} end
for i = 20, 24 do cells[i] = {{48, 0, 0}, {95 + (i - 20) * 4, 8, 2}} end -- stairs up to the keep
for i = 25, 29 do cells[i] = {{48, 0, 0}, {115, 9, 2}, {140, 9, 2}} end -- keep floor and the one above
walk(0, 79)
assert(f:height() == 94)
walk(80, 159)
assert(f:height() == 95, "the street, not the ground under it")
local side = ns.NewFloorFollower(surfacesAt)
cells[60], cells[61] = {{49}}, {{48, 0, 0}, {50, 7, 2}}
side:update(0, 480, 0); side:update(0, 490, 0)
assert(side:height() == 50, "buried ground level with the street")
local closer = ns.NewFloorFollower(surfacesAt)
cells[62], cells[63] = {{48.4}}, {{48, 0, 0}, {50, 7, 2}}
closer:update(0, 496, 0); closer:update(0, 504, 0)
assert(closer:height() == 50, "building floor must beat closer buried ground when both are in reach: " .. tostring(closer:height()))
walk(160, 239)
assert(f:height() == 115, "climbed the stairs onto the keep floor: " .. tostring(f:height()))

-- A hole in the floor's layer holds the floor, then gives it up.
cells[30], cells[31] = {{48, 0, 0}}, {{48, 0, 0}, {115, 9, 2}}
walk(240, 255)
assert(f:height() == 115, "a short gap keeps the keep floor")
for i = 32, 40 do cells[i] = {{48, 0, 0}} end
walk(256, 330)
assert(f:height() == 48, "a long walk on one surface settles on it")

-- A teleport forgets the floor. Without a single choice, the candidates
-- leave out the buried ground.
f:update(0, 216, 0)
local z, floors = f:height()
assert(z == nil and #floors == 2 and floors[1] == 115 and floors[2] == 140, "buried ground offered as a start")
cells[50] = {{48, 0, 0}, {95, 7, 2}}
f:update(0, 400, 0)
assert(f:height() == 95)

-- Indoors (IsIndoors), a surface outside over the floors (Ironforge's
-- mountain) is never followed, even alone over a hole in the city's data.
local mountain = {[70] = {{766, 0, 0}, {502, 9, 2}}, [71] = {{780, 0, 0}}, [72] = {{770, 0, 0}, {502, 9, 2}}}
local under = ns.NewFloorFollower(function(_, x, _, out, areas)
    local list = mountain[math.floor(x / 8)] or {}
    for i, c in ipairs(list) do out[i], areas[i], out[-i] = c[1], c[2], c[3] end
    return #list
end)
for x = 560, 590, 2 do under:update(0, x, 0, true) end
assert(under:height() == 502, "indoors, the mountain followed: " .. tostring(under:height()))
under:forget()
for x = 568, 575, 1 do under:update(0, x, 0, false) end
assert(under:height() == 780, "outdoors, the lone surface is followed")
under:update(0, 577, 0, true)
assert(under:height() == 502, "indoors again: the floor outside is dropped at once: " .. tostring(under:height()))
for x = 568, 620, 2 do under:update(0, x, 0, true) end
assert(under:height() == 502, "indoors over a long hole, the floor inside is kept")
-- Through the door of a house with an upstairs, the street's height is kept
-- onto the ground floor; and indoors at the same spot drops a floor outside.
local street = {[80] = {{10, 0, 0}}, [81] = {{24, 0, 0}, {12, 0, 2}, {16, 0, 2}}}
local door = ns.NewFloorFollower(function(_, x, _, out, areas)
    local list = street[math.floor(x / 8)] or {}
    for i, c in ipairs(list) do out[i], areas[i], out[-i] = c[1], c[2], c[3] end
    return #list
end)
door:update(0, 640, 0, false); door:update(0, 646, 0, false)
door:update(0, 650, 0, true); door:update(0, 652, 0, true)
assert(door:height() == 12, "the ground floor lost at the door: " .. tostring(door:height()))
under:forget()
under:update(0, 568, 0, false)
assert(under:height() == 780)
under:update(0, 568, 0, true)
assert(under:height() == nil, "indoors without moving keeps the floor outside")

-- Still loading: the last floor stays.
local loading = ns.NewFloorFollower(function() return nil end)
loading:update(0, 0, 0)
assert(loading:height() == nil)

-- A quest NPC without a height inside a house: its cell has the floors inside
-- (indoor) under the roof (the highest surface, not indoor). The walk aims at
-- the floor inside level with the ground outside, never the roof or the
-- ground beside the walls. Surfaces are {z, marks} by stub cell (x).
local function stubEngine(cellsAt, costs)
    local engine, asked = {}, {}
    local queue = {}
    function engine.after(fn) if costs.sync then fn() else queue[#queue + 1] = fn end end
    function engine.flush() while queue[1] do table.remove(queue, 1)() end end
    function engine.SurfacesAt(_, x, _, out, areas)
        local list = cellsAt(x)
        if list == nil then return nil end
        for i, s in ipairs(list) do out[i], out[-i] = s[1], s[2]; if areas then areas[i] = 0 end end
        return #list
    end
    function engine.Find(_, from, to, callback)
        asked[#asked + 1] = to
        engine.after(function()
            if costs.unreachable and to.z == costs.unreachable then return callback(nil, "unreachable") end
            if costs.wrongFloor and from.z ~= nil then return callback(nil, "unreachable") end
            if costs.budget and to.z ~= nil then return callback(nil, "budget") end
            callback({from, to}, 1)
        end)
        return {}
    end
    function engine.Cancel() end
    return engine, asked
end
local house = {{24, 0}, {12, 2}, {16, 2}} -- roof, ground floor, upstairs (Menethil)
local function only(list) return function() return list end end
local function route(engine, target, npc, forgot)
    local got
    local nav = ns.NewNavigation(engine, function() return {map = 0, x = 0, y = 0, z = 10} end,
        function(points, reason, _, t) got = {points = points, reason = reason, target = t} end, nil, forgot)
    nav:setQuest(target, npc ~= false)
    engine.flush()
    return got, nav
end
do
    local engine, asked = stubEngine(only(house), {})
    local npc = {map = 0, x = 50, y = 50}
    local got = route(engine, npc)
    assert(got.points and got.target == npc, "the route keeps the quest's own target")
    assert(#asked == 1 and asked[1].z == 12, "the ground floor, not the roof: " .. tostring(asked[1].z))
    assert(npc.z == nil, "the quest's point is left as it was")
end
do -- the floor level with the ground outside: not the cellar, not upstairs
    local cellar = {{24, 0}, {5, 2}, {12, 2}, {16, 2}}
    local engine, asked = stubEngine(function(x) return x == 50 and cellar or {{11, 0}} end, {})
    route(engine, {map = 0, x = 50, y = 50})
    assert(asked[1].z == 12, "ground outside at 11: " .. tostring(asked[1].z))
    engine, asked = stubEngine(function(x) return x == 50 and cellar or {{15, 0}} end, {})
    route(engine, {map = 0, x = 50, y = 50})
    assert(asked[1].z == 16, "a house on a slope, its door upstairs")
    engine, asked = stubEngine(only({{24, 0}, {12, 2}, {13.5, 2}}), {})
    route(engine, {map = 0, x = 50, y = 50})
    assert(asked[1].z == 12, "floors 1.5 yd apart are one")
end
do -- no floor inside, a street of a city, ground under the eaves, a hill or ruins
   -- far over a cave or a city, a height given: the point as it was
    local cases = {
        {{9, 0}}, {{48, 0}, {95, 2}}, {{24, 0}, {11, 0}, {16, 2}}, {{60, 0}, {-62, 2}, {-3, 2}},
    }
    for i, case in ipairs(cases) do
        local engine, asked = stubEngine(only(case), {})
        route(engine, {map = 0, x = 50, y = 50})
        assert(#asked == 1 and asked[1].z == nil, "aimed inside, case " .. i)
    end
    local engine, asked = stubEngine(only(house), {})
    route(engine, {map = 0, x = 50, y = 50, z = 16})
    assert(#asked == 1 and asked[1].z == 16, "a height given is kept")
end
do -- not an NPC (a creature's spawn, a mine under a hill) or a map click: as it was
    local engine, asked = stubEngine(only(house), {})
    route(engine, {map = 0, x = 50, y = 50}, false)
    assert(#asked == 1 and asked[1].z == nil, "a spawn aimed inside")
    local _, nav = route(engine, {map = 0, x = 50, y = 50})
    nav:setManual({map = 0, x = 60, y = 60})
    engine.flush()
    assert(asked[#asked].z == nil and asked[#asked].x == 60, "a map click aimed inside")
end
do -- a creature's spawn no walk reaches: its other spawns in order, from the
   -- followed floor; never an NPC's or a map click's
    local asked, froms, queue = {}, {}, {}
    local engine = {}
    function engine.after(fn) queue[#queue + 1] = fn end
    function engine.flush() while queue[1] do table.remove(queue, 1)() end end
    function engine.SurfacesAt(_, _, _, out) out[1], out[-1] = 9, 0 return 1 end
    function engine.Cancel() end
    local joined = {}
    function engine.Find(_, from, to, callback)
        asked[#asked + 1], froms[#froms + 1] = to, from
        engine.after(function()
            if joined[to] then return callback({from, to}, 1) end
            callback(nil, to.x == 50 and "unreachable" or "offmesh")
        end)
        return {}
    end
    local spawn, ledge, far = {map = 0, x = 50, y = 50}, {map = 0, x = 60, y = 50}, {map = 0, x = 150, y = 50}
    local abroad, last = {map = 1, x = 80, y = 50}, {map = 0, x = 170, y = 50}
    joined[far], joined[last] = true, true
    local got, forgot = nil, 0
    local start = {map = 0, x = 0, y = 0, z = 10}
    local nav = ns.NewNavigation(engine, function() return start end,
        function(points, reason, _, t) got = {points = points, reason = reason, target = t} end,
        nil, function() forgot = forgot + 1 end)
    nav:setQuest(spawn, false, {ledge, abroad, far, last})
    engine.flush()
    -- the spawn, the spawn without the start's height, the ledge, then far (abroad skipped)
    assert(got.points and got.target == far and #asked == 4, "the spawns not tried in order: " .. #asked)
    assert(asked[2] == spawn and froms[2].z == nil and asked[3] == ledge and asked[4] == far, "the order of the tries")
    assert(froms[3] == start and froms[4] == start and forgot == 0,
        "another spawn searched from the start without its height, or the floor dropped")
    asked, froms = {}, {}
    nav:setQuest(spawn, false, {ledge})
    engine.flush()
    assert(not got.points and got.reason == "offmesh" and got.target == ledge and #asked == 3, "the last spawn's failure is not reported")
    assert(forgot == 1, "no walk at all from the followed floor keeps it")
    asked, froms = {}, {}
    nav:setQuest(spawn, true, {far})
    engine.flush()
    assert(not got.points and #asked == 2, "an NPC's turn-in walked to another spawn")
    asked, froms = {}, {}
    nav:setTargets(nil, spawn, false, {far})
    engine.flush()
    assert(not got.points and #asked == 2, "a map click walked to another spawn")
    -- a new step while another spawn is searched: the old search stops there
    asked, froms = {}, {}
    nav:setTargets(spawn, nil, false, {ledge, far})
    engine.after(function() nav:setTargets(far, nil, false) end)
    engine.flush()
    -- (the spawn, then without the start's height: stale, so no ledge after it)
    assert(got.points and got.target == far and #asked == 3 and asked[3] == far, "a stale spawn search went on: " .. #asked)
    -- a search given up (budget) tries no other spawn
    joined[spawn] = nil
    engine.Find = function(_, from, to, callback)
        asked[#asked + 1] = to
        engine.after(function() callback(nil, "budget") end)
        return {}
    end
    asked = {}
    nav:setTargets(spawn, nil, false, {far})
    engine.flush()
    assert(not got.points and got.reason == "budget" and #asked == 1, "other spawns tried after a search given up")
end
do -- the floor inside proves unreachable: the point as it was
    local engine, asked = stubEngine(only({{24, 0}, {12, 2}}), {unreachable = 12})
    local got = route(engine, {map = 0, x = 50, y = 50})
    -- (from the followed floor, then without it, then the plain point)
    assert(#asked == 3 and asked[2].z == 12 and asked[3].z == nil and got.points, "no fallback to the plain point")
    engine, asked = stubEngine(only({{24, 0}, {12, 2}}), {budget = true})
    got = route(engine, {map = 0, x = 50, y = 50})
    assert(#asked == 1 and not got.points and got.reason == "budget", "a search given up is not asked again")
end
do -- the followed floor is wrong: the floor inside again from the start without height
    local forgot = 0
    local engine, asked = stubEngine(only(house), {wrongFloor = true})
    local got = route(engine, {map = 0, x = 50, y = 50}, true, function() forgot = forgot + 1 end)
    assert(got.points and forgot == 1 and #asked == 2 and asked[2].z == 12, "the start's floor not dropped before the floor inside")
end
do -- callbacks at once, and a new target while a walk is searched
    local engine, asked = stubEngine(only(house), {sync = true})
    local got = route(engine, {map = 0, x = 50, y = 50})
    assert(got.points and asked[#asked].z == 12, "synchronous answers")
    engine, asked = stubEngine(only(house), {})
    local routes = 0
    local nav = ns.NewNavigation(engine, function() return {map = 0, x = 0, y = 0, z = 10} end,
        function() routes = routes + 1 end)
    nav:setQuest({map = 0, x = 50, y = 50}, true)
    nav:setQuest({map = 0, x = 70, y = 70}, false)
    engine.flush()
    assert(routes == 1 and #asked == 2 and asked[2].x == 70, "a stale walk went on: " .. #asked)
end
do -- the goal's cell still loading at the first ask: read again after it, then aim inside
    local loaded = false
    local engine, asked = stubEngine(function() if loaded then return {{24, 0}, {12, 2}} end end, {})
    local find = engine.Find
    engine.Find = function(...) loaded = true; return find(...) end
    local got = route(engine, {map = 0, x = 50, y = 50})
    assert(#asked == 2 and asked[1].z == nil and asked[2].z == 12 and got.points, "a loading cell never aims inside")
    -- the floor inside then unreachable: the first walk, not a third search
    loaded = false
    engine, asked = stubEngine(function() if loaded then return {{24, 0}, {12, 2}} end end, {unreachable = 12})
    find = engine.Find
    engine.Find = function(...) loaded = true; return find(...) end
    got = route(engine, {map = 0, x = 50, y = 50})
    assert(got.points and got.points[2].z == nil and #asked == 3, "the plain walk searched again: " .. #asked)
end

local root = arg[1]
if not root then
    print("Étage suivi (sans données réelles)")
    return
end

-- Stormwind, 03.12.2026: from the Trade District to Milton Sheaf in the
-- Royal Library. Without a height, both ends fell on the buried ground and the
-- line crossed the keep's walls.
local rt, env = dofile("spike/nav/runtime.lua")(root)
local pending
rt.Path.after = function(fn) pending = fn end
local function flush() while pending do local fn = pending; pending = nil; fn() end end
local P = rt.Path
local function find(from, to)
    local result
    P.Find(0, from, to, function(points, cost) result = {points = points, cost = cost} end, {profile = "Alliance"})
    flush()
    return result.points, result.cost
end
local function surfaces(_, x, y, out, areas)
    local n = P.SurfacesAt(0, x, y, out, areas)
    if n == nil then flush(); n = P.SurfacesAt(0, x, y, out, areas) end
    return n
end
local milton = {map = 0, x = -8345.6, y = 386.8}
local corridor = {map = 0, x = milton.x - 70, y = milton.y}

local straight = find(corridor, milton)
assert(straight and #straight == 2, "the bug no longer reproduces without a height")

local trade = {map = 0, x = -8830, y = 640, z = 94}
local route = assert(find(trade, corridor), "no walk from the Trade District to the keep")
local follower = ns.NewFloorFollower(surfaces)
for i = 2, #route do
    local a, b = route[i - 1], route[i]
    local d = math.sqrt((b.x - a.x)^2 + (b.y - a.y)^2)
    for s = 0, d, 2 do
        local t = d > 0 and s / d or 1
        follower:update(0, a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)
    end
end
local z = follower:height()
assert(z and math.abs(z - 121) <= 3, "the keep floor was not followed: " .. tostring(z))
corridor.z = z
local points, cost = find(corridor, milton)
assert(points and #points > 4 and cost > 1.5 * 70,
    ("still a straight line through the keep: %s points, %s yd"):format(points and #points, tostring(cost)))
-- Stormwind, 07.12.2026: by the canal between the Trade District and the
-- Mage Quarter, the data has holes where only the buried ground (z 60) is
-- left. Over them the followed floor drops to it, and a walk from that ground
-- to the Wizard's Sanctum is unreachable. Asked again without the height, it
-- leaves from the street, and the floor is read again.
local bridge = {map = 0, x = -8895, y = 749, z = 60}
local sanctum = {map = 0, x = -8989.7, y = 861.8}
assert(not find(bridge, sanctum), "the buried start no longer fails: the test lost its case")
local forgotten, routed, why = false, nil, nil
local walker = ns.NewNavigation(P, function() return bridge end, function(points, reason) routed, why = points, reason end,
    function() return {profile = "Alliance"} end, function() forgotten = true end)
walker:setManual(sanctum)
flush()
assert(routed and #routed > 3 and forgotten, "no walk to the Wizard's Sanctum from the buried floor: " .. tostring(why))
local stuck = ns.NewFloorFollower(function(_, _, _, out, areas) out[1], areas[1], out[-1] = 60, 0, 0 return 1 end)
stuck:update(0, 0, 0)
assert(stuck:height() == 60)
stuck:forget()
stuck:update(0, 0, 0)
assert(stuck:height() == 60, "forget reads the cell again, even without moving")
-- Menethil Harbor, 08.12.2026: turning a quest in to Sylessa Duskwhisper
-- (NPC 270844, Wetlands 7.9, 55.8), inside a house. Without her height the
-- walk ended on the ground beside the back wall and its last 21 yd crossed it.
-- Her cell: the roof (24, not indoor) over the ground floor (12) and upstairs (16).
local function wetlands(u, v) return {map = 0, x = -2147.917 - 2756.25 * v / 100, y = -389.583 - 4135.417 * u / 100} end
local quay, sylessa = wetlands(8.7, 57.3), wetlands(7.9, 55.8)
quay.z = 10
local plain = find(quay, sylessa)
local function throughWall(pts)
    local a, b = pts[#pts - 1], pts[#pts]
    return math.sqrt((b.x - a.x)^2 + (b.y - a.y)^2) > 15
end
assert(plain and throughWall(plain), "the walk to Sylessa no longer crosses the wall: the test lost its case")
local house
walker = ns.NewNavigation(P, function() return quay end, function(points, reason) house, why = points, reason end,
    function() return {profile = "Alliance"} end)
walker:setQuest(sylessa, true)
flush()
assert(house, "no walk into Sylessa's house: " .. tostring(why))
local last = house[#house]
assert(last.z and math.abs(last.z - 12) <= 2, "not on her ground floor: " .. tostring(last.z))
assert(not throughWall(house), "the last stretch still crosses the wall")
-- Through her door, on the house's south side (by -3689.6, -727.1).
local door
for i = 2, #house do
    local a, b = house[i - 1], house[i]
    for s = 0, 1, 0.05 do
        local x, y = a.x + (b.x - a.x) * s, a.y + (b.y - a.y) * s
        if (x + 3689.6)^2 + (y + 727.1)^2 <= 9 then door = true end
    end
end
assert(door, "the walk into the house misses her door")
local doorway = 0
for i = 2, #house do doorway = doorway + math.sqrt((house[i].x - house[i - 1].x)^2 + (house[i].y - house[i - 1].y)^2) end
-- Ironforge, 08.12.2026: after landing in the Great Forge (55.6, 52.4), the
-- floor settled on the mountain over the city (z 780) where the data has holes,
-- and the walk to a pin in the Military Ward (68.9, 69.6) crossed the city in a
-- straight line over it. Indoors, the streets (502) are followed.
local function ironforge(u, v) return {map = 0, x = -4569.241 - 527.605 * v / 100, y = -713.591 - 790.625 * u / 100} end
local function landing(indoors)
    local follower = ns.NewFloorFollower(surfaces)
    for s = 0, 40, 2 do
        local p = ironforge(55.6 - s * 0.1, 52.4)
        follower:update(0, p.x, p.y, indoors)
    end
    return follower:height()
end
assert((landing(false) or 0) > 700, "the mountain is no longer followed outdoors: the test lost its case")
local street = landing(true)
assert(street and math.abs(street - 502) <= 3, "indoors, not on Ironforge's streets: " .. tostring(street))
-- 23.12.2026: landed at the flight master, then stood on a hole in the data.
-- Around it the street is found, wherever the game first gives a position.
assert(ns.IsUnderground(1455) and not ns.IsUnderground(1453) and not ns.IsUnderground(nil), "Ironforge only")
local holes, streets = 0, 0
for u = 50, 72, 2 do
    for v = 20, 66, 2 do
        local p, out = ironforge(u, v), {}
        local n, inside = surfaces(0, p.x, p.y, out, {}) or 0, false
        for i = 1, n do inside = inside or math.floor((out[-i] or 0) / 2) % 2 == 1 end
        if not inside then
            holes = holes + 1
            local follower = ns.NewFloorFollower(surfaces)
            follower:update(0, p.x, p.y, false, true)
            local z = follower:height()
            assert(not z or z < 600, ("on the mountain at %d, %d: %s"):format(u, v, tostring(z)))
            if n == 0 and z then streets = streets + 1 end
        end
    end
end
assert(holes > 0 and streets > 0, ("no hole in Ironforge's data: %d, %d"):format(holes, streets))
local forge = ironforge(51.6, 52.4)
forge.z = street
local ward = assert(find(forge, ironforge(68.9, 69.6)), "no walk to the Military Ward")
local high = 0
for _, p in ipairs(ward) do if p.z and p.z > high then high = p.z end end
assert(#ward > 3 and high < 600, "the walk to the Military Ward still climbs the mountain: " .. high)
-- Wetlands, 11.12.2026: "Understanding Our Present" from Menethil Harbor (10.6,
-- 56.1). The route chose the Goaz Warder at 36.7, 52.0, the one closest to
-- Prospector Whelgar, on a slope the terrain maps join to nothing: "no walk
-- found". The next spawns, nearest that one first, are walked to instead.
local inn, warder = wetlands(10.6, 56.1), wetlands(36.7, 52.0)
assert(not find(inn, warder), "the Goaz Warder's spawn is walked to: the test lost its case")
local innOut, innAreas = {}, {}
assert(surfaces(0, inn.x, inn.y, innOut, innAreas) == 1, "the inn's cell holds one floor")
inn.z = innOut[1] -- the floor followed in game (12)
local others = {wetlands(35.1, 51.5), wetlands(36, 48.9), wetlands(33, 49.4)}
local goaz, goazWhy, goazTarget, dropped
walker = ns.NewNavigation(P, function() return inn end,
    function(points, reason, _, target) goaz, goazWhy, goazTarget = points, reason, target end,
    function() return {profile = "Alliance"} end, function() dropped = true end)
walker:setQuest(warder, false, others)
flush()
assert(goaz and #goaz > 3 and goazTarget == others[1], "no walk to the next Goaz Warder: " .. tostring(goazWhy))
assert(goaz[1].z and math.abs(goaz[1].z - inn.z) <= 3 and not dropped,
    "the walk to the next Warder leaves from another floor than the inn's: " .. tostring(goaz[1].z))
walker:setQuest(warder, false)
flush()
assert(not goaz and goazWhy == "unreachable" and dropped, "without other spawns, the walk is reported missing and the floor read again")
-- From the keep's corridor (z 121) to a step whose first spawn no walk
-- reaches and whose next is Milton Sheaf: the corridor's floor is kept, not
-- the ground under the city (a straight line through the keep's walls).
dropped = false
local keep = {map = 0, x = corridor.x, y = corridor.y, z = corridor.z}
walker = ns.NewNavigation(P, function() return keep end,
    function(points, reason, _, target) goaz, goazWhy, goazTarget = points, reason, target end,
    function() return {profile = "Alliance"} end, function() dropped = true end)
walker:setQuest(warder, false, {milton})
flush()
assert(goaz and goazTarget == milton and #goaz > 4 and not dropped,
    ("through the keep's walls to Milton: %s points, %s"):format(goaz and #goaz, tostring(goazWhy)))
rt.CloseRuntime()
print(("Étage suivi : rue, escalier, trou, téléportation ; Hurlevent, couloir du Donjon %.0f yd -> Milton en %d points, %.0f yd ; Menethil, Sylessa par la porte en %d points, %.0f yd ; Forgefer, rues suivies (z %.0f), garde militaire en %d points")
    :format(70, #points, cost, #house, doorway, street, #ward))
