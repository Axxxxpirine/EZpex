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

-- Still loading: the last floor stays.
local loading = ns.NewFloorFollower(function() return nil end)
loading:update(0, 0, 0)
assert(loading:height() == nil)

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
rt.CloseRuntime()
print(("Étage suivi : rue, escalier, trou, téléportation ; Hurlevent, couloir du Donjon %.0f yd -> Milton en %d points, %.0f yd")
    :format(70, #points, cost))
