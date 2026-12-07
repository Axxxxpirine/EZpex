-- A quest and a manual pin share the same walker. A pin preempts the quest
-- until arrival or cancellation. Every new leg starts at the player's position.
local _, namespace = ...

local abs, floor, max, min, sqrt = math.abs, math.floor, math.max, math.min, math.sqrt

-- forgetFloor (optional): called when the followed floor proved wrong.
local function newNavigation(engine, getPosition, onRoute, getWalkOptions, forgetFloor)
    local navigation = {}
    local quest, manual, pending
    local generation = 0

    local function recalculate()
        generation = generation + 1
        local request = generation
        if pending then
            engine.Cancel(pending)
            pending = nil
        end

        local target = manual or quest
        local kind = manual and "manual" or "quest"
        if not target then
            onRoute(nil, "no-destination", kind, nil)
            return
        end
        local from = getPosition()
        if not from or from.map ~= target.map then
            onRoute(nil, from and "different-map" or "no-position", kind, target)
            return
        end

        local options = getWalkOptions and getWalkOptions()
        local retried = false
        local function ask(start)
            local completed = false
            local function ready(points, costOrReason)
                completed = true
                if request ~= generation then return end
                -- The client gives no height: the floor is followed, and can
                -- settle on the terrain buried under a city where its data has
                -- holes (Stormwind's canals). That ground joins the world only
                -- far away, so the walk is "unreachable". As Polestar's walker,
                -- ask again without the start's height, and drop that floor.
                if not points and costOrReason == "unreachable" and start.z ~= nil and not retried then
                    retried = true
                    if forgetFloor then forgetFloor() end
                    return ask({map = start.map, x = start.x, y = start.y, uiMapID = start.uiMapID})
                end
                pending = nil
                onRoute(points, costOrReason, kind, target)
            end
            local job = engine.Find(start.map, start, target, ready, options)
            if not completed and request == generation then
                pending = job
            end
        end
        ask(from)
    end

    function navigation:setTargets(questLeg, manualLeg)
        quest, manual = questLeg, manualLeg
        recalculate()
    end

    function navigation:setQuest(destination)
        quest = destination
        if not manual then recalculate() end
    end

    function navigation:setManual(destination)
        manual = destination
        recalculate()
    end

    function navigation:resume()
        manual = nil
        recalculate()
    end

    return navigation
end

-- Track progress on the original terrain path. A player can cut a corner or
-- miss several vertices between frames, but crossing a later road must not
-- skip the intervening walk.
local function project(a, b, x, y, z, minT)
    local dx, dy = b.x - a.x, b.y - a.y
    local dz, height = 0, 0
    if z and a.z and b.z then
        dz, height = b.z - a.z, z - a.z
    end
    local len = dx * dx + dy * dy + dz * dz
    local t = len > 0 and ((x - a.x) * dx + (y - a.y) * dy + height * dz) / len or 1
    if t < minT then t = minT elseif t > 1 then t = 1 end
    local px, py = a.x + t * dx, a.y + t * dy
    local ex, ey, ez = x - px, y - py, height - t * dz
    return t, ex * ex + ey * ey + ez * ez, px, py
end

local function newWalkProgress(points)
    if not points or not points[1] then return end
    local first = points[1]
    local nPoints = #points
    -- Precompute remaining walking distance from each vertex on the same map so
    -- ArrowScan stays O(1) per call instead of scanning the entire route.
    local suffix = {}
    suffix[nPoints] = 0
    for k = nPoints - 1, 1, -1 do
        local a, b = points[k], points[k + 1]
        if a.map == b.map then
            local dx, dy = b.x - a.x, b.y - a.y
            suffix[k] = sqrt(dx * dx + dy * dy) + suffix[k + 1]
        else
            suffix[k] = 0
        end
    end
    local walk = {
        points = points, suffix = suffix, nextIndex = min(2, nPoints), fraction = 0,
        head = {}, projected = {}, visible = false,
    }
    function walk:update(x, y, z, map)
        if z == 0 then z = nil end -- Forever can report a placeholder height indoors.
        local head = self.head
        if head.x == x and head.y == y and head.z == z and head.map == map then return end
        local previousX, previousY = head.x or first.x, head.y or first.y
        head.x, head.y, head.z, head.map = x, y, z, map
        self.visible = false
        if not x or map ~= first.map then return end
        local sdx, sdy = x - previousX, y - previousY
        local step = sqrt(sdx * sdx + sdy * sdy)
        local maxCornerSq = (step + 8) * (step + 8)
        local i = self.nextIndex
        local a, b = points[i > 1 and i - 1 or 1], points[i]
        local t, dist, px, py = project(a, b, x, y, z, self.fraction)
        while i < nPoints do
            local nextPoint = points[i + 1]
            local cdx, cdy = x - b.x, y - b.y
            if nextPoint.map ~= map or cdx * cdx + cdy * cdy > maxCornerSq then break end
            local u, nextDist, nx, ny = project(b, nextPoint, x, y, z, 0)
            if not (t == 1 and dist < 0.25) and (u <= 0 or nextDist >= dist) then break end
            i = i + 1
            b, t, dist, px, py = nextPoint, u, nextDist, nx, ny
        end
        -- A small lateral detour or change of height shouldn't blank either map.
        -- Separate the decision to request a new path from its presentation.
        self.visible = true
        local tolerance = self.offPath and 8 or 12
        self.offPath = dist > tolerance * tolerance
        if not self.offPath then
            self.nextIndex, self.fraction = i, t
            self.wasOnPath = true
        elseif i ~= self.nextIndex then
            -- Keep the connector on the same segment until the match is reliable.
            i = self.nextIndex
            t, dist, px, py = project(points[i > 1 and i - 1 or 1], points[i], x, y, z, self.fraction)
        end
        self.projected.x, self.projected.y, self.projected.map = px, py, map
        self.join = t < 1 and self.projected or nil
    end
    return walk
end

-- The client gives no player height (UnitPosition's is a placeholder 0). A walk
-- from a point without one starts on whichever surface under it is cheapest, and
-- in a capital that is often the ground the city was built over: buried under
-- the streets and the keep, it has no walls, so the line crossed the buildings
-- (Stormwind, 03.12.2026). Follow the floor under the player instead, as
-- Polestar's walker did: a cell with one surface settles it, then each sample
-- keeps the surface nearest the last height while the step is walkable.
local JUMP = 30   -- yd between samples: hearth, landing, teleport, the floor is unknown again
local SAME = 3    -- yd of height change always allowed between two samples
local SLOPE = 1.5 -- extra yd of height per yd walked (stairs, ramps)
local HOLD = 16   -- yd walked over a hole at the floor's height before giving it up

local function newFloorFollower(surfacesAt)
    local follower = {}
    local z, lastX, lastY, lastMap, held, loaded = nil, nil, nil, nil, 0, false
    local out, areas, candidates, candCount = {}, {}, {}, 0

    function follower:update(map, x, y)
        if not (map and x and y) then return end
        if loaded and lastMap == map and lastX == x and lastY == y then return end
        local moved
        if lastMap == map and lastX then
            local dx, dy = x - lastX, y - lastY
            moved = dx == 0 and dy == 0 and 0 or sqrt(dx * dx + dy * dy)
        end
        lastX, lastY, lastMap = x, y, map
        if not moved or moved > JUMP then z, held = nil, 0 end
        local n = surfacesAt(map, x, y, out, areas)
        if not n then
            loaded = false
            return -- the cluster is still loading: keep the last floor
        end
        loaded = true
        -- Ground outside any building, under a surface that belongs to one, is
        -- the buried terrain of a city (or the ground under a bridge).
        local top
        for i = 1, n do
            if (areas[i] or 0) > 0 and (not top or out[i] > top) then top = out[i] end
        end
        candCount = 0
        for i = 1, n do
            local indoor = floor((out[-i] or 0) / 2) % 2 == 1
            if not (top and out[i] < top and (areas[i] or 0) == 0 and not indoor) then
                candCount = candCount + 1
                candidates[candCount] = out[i]
            end
        end
        if z then
            -- A building's floor wins over the buried ground when both are in reach.
            local reach, best, bestDist = SAME + SLOPE * (moved or 0), nil, nil
            for i = 1, candCount do
                local h = candidates[i]
                local d = abs(h - z)
                if d <= reach and (not best or d < bestDist) then best, bestDist = h, d end
            end
            if not best then
                for i = 1, n do
                    local d = abs(out[i] - z)
                    if d <= reach and (not best or d < bestDist) then best, bestDist = out[i], d end
                end
            end
            if best then
                z, held = best, 0
            else
                held = held + (moved or 0)
                if held > HOLD then z, held = nil, 0 end
            end
        end
        if not z and candCount == 1 then z = candidates[1] end
    end

    -- The floor proved wrong (no walk from it): read it again from scratch.
    function follower:forget()
        z, held, lastX, loaded = nil, 0, nil, false
    end

    -- The followed height, or nil with the surfaces the player may stand on.
    function follower:height()
        if z then return z end
        if candCount > 0 then
            local floors = {}
            for i = 1, candCount do floors[i] = candidates[i] end
            return nil, floors
        end
    end

    return follower
end

if namespace then
    namespace.NewNavigation = newNavigation
    namespace.NewWalkProgress = newWalkProgress
    namespace.NewFloorFollower = newFloorFollower
end
return newNavigation
