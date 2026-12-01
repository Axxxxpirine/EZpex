-- Run from the repository root: lua spike/nav/scenario.lua /path/to/packaged/AddOns
local destination = assert(arg[1], "expected the directory containing the packaged EZpex")
local ns = dofile("spike/nav/runtime.lua")(destination)
local path = assert(ns.Path)
assert(path.Available(1), "Kalimdor terrain is unavailable")

-- Source: Polestar_Guides/MapFrames.lua, Teldrassil (UI map 1438), and
-- Polestar_Guides_Alliance/Guides.lua, forever/alliance/nightelf/01-teldrassil.
-- Map X grows east and Y south. The engine takes yards north and west on map 1.
local function teldrassil(xPercent, yPercent, z)
    return {
        map = 1,
        x = 11831.25 + (8437.5 - 11831.25) * yPercent / 100,
        y = 3814.583 + (-1277.083 - 3814.583) * xPercent / 100,
        z = z,
    }
end

local ilthalaine = teldrassil(58.67, 44.76, 1326.5) -- Conservator Ilthalaine, NPC 2079
local moonwell = teldrassil(60, 33, 1320.2) -- Quest 921: fill the phial at object 19549
local pin = teldrassil(54.55, 32.97) -- A map click near Iverron (NPC 8584) has no Z.
local atIverron = teldrassil(54.55, 32.97, 1347.3)
local player = ilthalaine

-- Drive the engine's actual asynchronous Find/Cancel callbacks without a WoW frame.
local nextFrame
path.after = function(callback)
    assert(not nextFrame, "two path scheduler callbacks armed for the same frame")
    nextFrame = callback
end

local received = {}
local nav = ns.NewNavigation(path, function() return player end, function(points, cost, kind, target)
    received[#received + 1] = { points = points, cost = cost, kind = kind, target = target }
end, function() return { profile = "Alliance" } end)

local function distance(a, b)
    return math.sqrt((b.x - a.x)^2 + (b.y - a.y)^2)
end

local function checkRoute(index, kind, from, target, description)
    local frames = 0
    while nextFrame do
        local callback = nextFrame
        nextFrame = nil
        frames = frames + 1
        assert(frames <= 10000, "walking search failed to finish")
        callback()
    end
    assert(#received == index, "expected exactly one new route for " .. description)
    local route = received[index]
    assert(route.kind == kind and route.target == target, "wrong active destination")
    local points = assert(route.points, tostring(route.cost))
    assert(type(route.cost) == "number" and route.cost > 0, "missing walking cost")
    assert(not points.coarse and #points > 2, "expected detailed terrain waypoints")
    assert(distance(from, points[1]) < 0.01, "route started at a stale location")
    assert(distance(target, points[#points]) < 0.01, "route stopped short of the target")
    if target.z then
        assert(math.abs(points[#points].z - target.z) < 1, "route ended on the wrong floor")
    end
    local length = 0
    for i, point in ipairs(points) do
        assert(point.map == from.map, "waypoint on the wrong continent")
        if i > 1 then length = length + distance(points[i - 1], point) end
    end
    local straight = distance(from, target)
    assert(length > straight + 1, "expected a path bending across the terrain")
    print(("%s | %d points | %.1f yd on map | %.1f yd direct | cost %.1f")
        :format(description, #points, length, straight, route.cost))
end

local function play()
    nav:setQuest(moonwell)
    checkRoute(1, "quest", ilthalaine, moonwell, "Ilthalaine -> Shadowglen Moonwell (quest 921)")

    -- Interrupt an in-flight quest refresh. A subsequent journal refresh must keep the pin.
    nav:setQuest(moonwell)
    nav:setManual(pin)
    nav:setQuest(moonwell)
    checkRoute(2, "manual", ilthalaine, pin, "Ilthalaine -> manual pin near Iverron")

    player = atIverron
    nav:resume()
    checkRoute(3, "quest", atIverron, moonwell, "Iverron -> Shadowglen Moonwell (quest resumed)")
end

local ok, reason = xpcall(play, debug.traceback)
ns.CloseRuntime()
if not ok then error(reason, 0) end
