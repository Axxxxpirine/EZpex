-- A quest and a manual pin share the same walker. A pin preempts the quest
-- until arrival or cancellation. Every new leg starts at the player's position.
local _, namespace = ...

local abs, floor, max, min, sqrt = math.abs, math.floor, math.max, math.min, math.sqrt

local function indoor(marks)
    return floor((marks or 0) / 2) % 2 == 1
end

-- A quest's NPC has no height. In a house, the spot's cell holds the floors
-- inside (indoor ground) under the roof, the highest surface and not indoor.
-- Asked without a height, the walker ended on the ground beside the walls (the
-- roof joins nothing) and drew its last stretch through them (Menethil Harbor,
-- Sylessa Duskwhisper, 08.12.2026). A mine under a hill has the same cells
-- (Fargodeep, Jangolode), so only a quest's NPC is aimed inside, never a map
-- click or a creature's spawn; and a top far over the floors (the Ruins of
-- Lordaeron over the Undercity, Ironforge's mountain) is no roof.
local DEEP = 20      -- yd from the highest floor inside to a roof at most
local SAME_FLOOR = 3 -- yd: floors this close are one
local RING = {6, 12} -- yd around the spot where the ground outside is read

local surfOut = {}
local function surfacesAt(engine, map, x, y)
    local ok, n = pcall(engine.SurfacesAt, map, x, y, surfOut)
    if ok then return n end
    return false
end

-- Cities dug under a mountain: its top covers every street in the terrain
-- maps, and the client does not call the streets indoors (IsIndoors, Ironforge,
-- 23.12.2026: landed in the Great Forge, the route ran over the mountain and
-- through the walls). On these city maps, only the floors inside count.
local UNDERGROUND = {[1455] = true}
-- The lowest floor inside at a spot, or in the nearest cells around it when
-- the spot is a hole in the data. Second value: true if a cell is loading.
local RINGS = {0, 4, 8, 12, 20, 30, 40} -- yards
local function streetUnder(engine, map, x, y)
    local loading = false
    for _, r in ipairs(RINGS) do
        for k = 0, r == 0 and 0 or 7 do
            local a = k * math.pi / 4
            local n = surfacesAt(engine, map, x + r * math.cos(a), y + r * math.sin(a))
            if n == nil then loading = true end
            local z
            for i = 1, n or 0 do
                if indoor(surfOut[-i]) and (not z or surfOut[i] < z) then z = surfOut[i] end
            end
            if z then return z, loading end
        end
    end
    return nil, loading
end

-- -> the height of the floor inside to aim at; false for none; nil while the
-- spot's cell is loading.
local function floorInside(engine, map, x, y)
    if not engine.SurfacesAt then return false end
    local n = surfacesAt(engine, map, x, y)
    if n == nil then return nil end
    if not n or n == 0 then return false end
    local top, topMarks
    for i = 1, n do
        if not top or surfOut[i] > top then top, topMarks = surfOut[i], surfOut[-i] end
    end
    if indoor(topMarks) then return false end
    local floors, highest = {}, nil
    for i = 1, n do
        local h, marks = surfOut[i], surfOut[-i] or 0
        if h < top and marks % 2 == 0 then
            -- Ground outside under the eaves: the NPC may stand there, against the wall.
            if not indoor(marks) then return false end
            floors[#floors + 1] = h
            if not highest or h > highest then highest = h end
        end
    end
    if not highest or top - highest > DEEP then return false end
    table.sort(floors)
    if floors[#floors] - floors[1] <= SAME_FLOOR then return floors[1] end
    -- Several floors: the one level with the ground outside around the spot
    -- (its door's), the ground floor mostly, not the cellar or upstairs.
    local ground
    for _, r in ipairs(RING) do
        for k = 0, 7 do
            local a = k * math.pi / 4
            local m = surfacesAt(engine, map, x + r * math.cos(a), y + r * math.sin(a))
            for i = 1, m or 0 do
                local h, marks = surfOut[i], surfOut[-i] or 0
                if not indoor(marks) and marks % 2 == 0 and h < top - 1 and (not ground or h < ground) then ground = h end
            end
        end
    end
    if not ground then return floors[1] end
    local best
    for _, h in ipairs(floors) do
        if not best or abs(h - ground) < abs(best - ground) then best = h end
    end
    return best
end

-- forgetFloor (optional): called when the followed floor proved wrong.
local function newNavigation(engine, getPosition, onRoute, getWalkOptions, forgetFloor)
    local navigation = {}
    local quest, manual, pending, questNPC, questAlternates
    local generation = 0

    local function recalculate(singleSpawn)
        generation = generation + 1
        local request = generation
        if pending then
            engine.Cancel(pending)
            pending = nil
        end

        local target = manual or quest
        local kind = manual and "manual" or "quest"
        -- Other spawns of a creature to try, in order, if none walks to this one.
        local spares = not manual and not questNPC and questAlternates or nil
        local spare = 0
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
        local retried, forgotten = false, false
        local inside = not manual and questNPC and target.z == nil
            and floorInside(engine, target.map, target.x, target.y)
        local reread = inside == nil
        local plain -- the walk to the point as given, kept while the floor inside is tried
        local function at(z)
            return {map = target.map, x = target.x, y = target.y, z = z, uiMapID = target.uiMapID}
        end
        -- The client gives no height: the floor is followed, and can settle on
        -- the terrain buried under a city where its data has holes (Stormwind's
        -- canals). That ground joins the world only far away, so the walk is
        -- "unreachable". As Polestar's walker, the same walk is asked once
        -- without the start's height. The floor is dropped only if that walk is
        -- found, or if no walk is found at all: when the goal itself is joined to
        -- nothing (a creature's spawn on a slope), the next tries still leave
        -- from the followed floor, not from the ground under a keep or a city.
        local function forget()
            if forgotten then return end
            forgotten = true
            if forgetFloor then forgetFloor() end
        end
        local function ask(start, aim)
            local completed = false
            local function ready(points, costOrReason)
                completed = true
                if request ~= generation then return end
                pending = nil
                local unreached = costOrReason == "unreachable" or costOrReason == "offmesh"
                local probe = start ~= from -- the start without its height
                if not points then
                    if costOrReason == "unreachable" and start.z ~= nil and not retried and not singleSpawn then
                        retried = true
                        return ask({map = start.map, x = start.x, y = start.y, uiMapID = start.uiMapID}, aim)
                    end
                    -- Not the start's floor: the next tries leave from it again.
                    if probe then start = from end
                    -- No walk to the floor inside: the point as it was given.
                    if aim ~= target and unreached then
                        if not plain then return ask(start, target) end
                        points, costOrReason = plain[1], plain[2]
                    end
                    -- No walk to this spawn (a slope or ledge joined to nothing): the next one.
                    if not points and spares and unreached then
                        while spare < #spares do
                            spare = spare + 1
                            local other = spares[spare]
                            if other and other.map == start.map then
                                target = other
                                return ask(start, target)
                            end
                        end
                    end
                    -- No walk at all, the start's height tried: read the floor again.
                    if not points and retried then
                        forget()
                        if request ~= generation then return end
                    end
                else
                    -- Found without the start's height: the followed floor was wrong.
                    if probe then
                        forget()
                        if request ~= generation then return end
                    end
                    if aim == target and reread then
                        -- The goal's cell was still loading: the search decoded it.
                        reread = false
                        inside = floorInside(engine, target.map, target.x, target.y)
                        if inside then
                            plain = {points, costOrReason}
                            return ask(start, at(inside))
                        end
                    end
                end
                onRoute(points, costOrReason, kind, target)
            end
            local job = engine.Find(start.map, start, aim, ready, options)
            if not completed and request == generation then
                pending = job
            end
        end
        ask(from, inside and at(inside) or target)
    end

    -- npc: the quest's leg ends at a quest's NPC (a turn-in, someone to talk to).
    -- alternates (optional): other spawns of the leg's creature, tried in order
    -- when none walks to the leg's own point.
    -- A single-spawn retry follows a failed full search. Keep the player's
    -- floor: failure at one spot is no reason to probe or forget it again.
    function navigation:setTargets(questLeg, manualLeg, npc, alternates, singleSpawn)
        quest, manual, questNPC, questAlternates = questLeg, manualLeg, npc, alternates
        recalculate(singleSpawn)
    end

    function navigation:setQuest(destination, npc, alternates)
        quest, questNPC, questAlternates = destination, npc, alternates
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

-- The way between the stops of a tour, for the world map (the walk to the
-- first stop is the live route's). planPieces(a, b), optional, splits a leg
-- into pieces {from, to, walk}: the walk to a flight master, the flight... Each
-- walk is searched, one at a time, queued behind the live one. A piece without
-- a walk (a flight, too far, none found) keeps no points: only its two ends.
local TOUR_WALK = 3000
local function newTour(engine, getWalkOptions, onChange, planPieces)
    local tour = {stops = {}, legs = {}}
    local known, pending, pendingLeg = {}, nil, nil

    local function height(p)
        local z = p.z
        if not z and UNDERGROUND[p.uiMapID or 0] then z = streetUnder(engine, p.map, p.x, p.y) end
        return {map = p.map, x = p.x, y = p.y, z = z or floorInside(engine, p.map, p.x, p.y) or nil}
    end
    local function near(a, b)
        if a.map ~= b.map then return false end
        local dx, dy = a.x - b.x, a.y - b.y
        return dx * dx + dy * dy <= TOUR_WALK * TOUR_WALK
    end
    local function search()
        if pending then return end
        for _, leg in ipairs(tour.legs) do
            for _, piece in ipairs(leg.pieces) do
                if piece.wait then
                    piece.wait = false
                    local completed = false
                    local job = engine.Find(piece.from.map, height(piece.from), height(piece.to), function(points)
                        completed = true
                        if pendingLeg == leg then pending, pendingLeg = nil, nil end
                        if points and #points > 1 then piece.points = points end
                        if known[leg.key] == leg then
                            onChange()
                            search()
                        end
                    end, getWalkOptions and getWalkOptions())
                    if not completed then
                        pending, pendingLeg = job, leg
                        return
                    end
                    if pending then return end
                end
            end
        end
    end

    local function unchanged(stops)
        if #stops ~= #tour.stops then return false end
        for i = 1, #stops do
            local a, b = stops[i], tour.stops[i]
            if a.map ~= b.map or a.x ~= b.x or a.y ~= b.y then return false end
        end
        return true
    end

    -- stops: points in visiting order. Legs already searched are kept.
    function tour:set(stops)
        if unchanged(stops) then return end
        local kept, legs = {}, {}
        for i = 2, #stops do
            local a, b = stops[i - 1], stops[i]
            if a.map ~= b.map or a.x ~= b.x or a.y ~= b.y then
                local key = ("%d:%.1f:%.1f:%d:%.1f:%.1f"):format(a.map, a.x, a.y, b.map, b.x, b.y)
                local leg = known[key] or kept[key]
                if not leg then
                    leg = {key = key, pieces = planPieces and planPieces(a, b) or {{from = a, to = b, walk = true}}}
                    for _, piece in ipairs(leg.pieces) do piece.wait = piece.walk and near(piece.from, piece.to) or false end
                end
                kept[key] = leg
                legs[#legs + 1] = leg
            end
        end
        known = kept
        self.stops, self.legs = stops, legs
        if pending and known[pendingLeg.key] ~= pendingLeg then
            engine.Cancel(pending)
            pending, pendingLeg = nil, nil
        end
        onChange()
        search()
    end

    return tour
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

-- indoors: the client's IsIndoors. Under Ironforge's mountain (08.12.2026)
-- every cell has the mountain's top over the streets, and where the city's
-- data has holes only the mountain is left: after a flight or a hearth, the
-- floor settled on the mountain, and the walk crossed the city in a straight
-- line over it. Indoors, only the floors inside are followed.
local function newFloorFollower(surfacesAt)
    local follower = {}
    local z, lastX, lastY, lastMap, held, loaded = nil, nil, nil, nil, 0, false
    local outside, lastIndoors -- outside: z is a surface outside (no indoor mark)
    local out, areas, candidates, candIndoor, candCount = {}, {}, {}, {}, 0

    -- city: under a mountain (IsUnderground), always indoors.
    function follower:update(map, x, y, indoors, city)
        if not (map and x and y) then return end
        indoors = indoors == true or city == true
        if loaded and lastMap == map and lastX == x and lastY == y and lastIndoors == indoors then return end
        lastIndoors = indoors
        local moved
        if lastMap == map and lastX then
            local dx, dy = x - lastX, y - lastY
            moved = dx == 0 and dy == 0 and 0 or sqrt(dx * dx + dy * dy)
        end
        lastX, lastY, lastMap = x, y, map
        if not moved or moved > JUMP then z, held, outside = nil, 0, nil end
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
            if not (top and out[i] < top and (areas[i] or 0) == 0 and not indoor) and (indoor or not indoors) then
                candCount = candCount + 1
                candidates[candCount], candIndoor[candCount] = out[i], indoor
            end
        end
        if z then
            -- A building's floor wins over the buried ground when both are in reach.
            local reach, best, bestDist, bestOutside = SAME + SLOPE * (moved or 0), nil, nil, nil
            for i = 1, candCount do
                local h = candidates[i]
                local d = abs(h - z)
                if d <= reach and (not best or d < bestDist) then best, bestDist, bestOutside = h, d, not candIndoor[i] end
            end
            if not best and not indoors then
                for i = 1, n do
                    local d = abs(out[i] - z)
                    if d <= reach and (not best or d < bestDist) then
                        best, bestDist, bestOutside = out[i], d, floor((out[-i] or 0) / 2) % 2 == 0
                    end
                end
            end
            if best then
                z, held, outside = best, 0, bestOutside
            elseif indoors and outside then
                z, held, outside = nil, 0, nil -- a floor outside (the mountain) while indoors
            else
                -- Indoors over a hole (no floor inside in the data), the player
                -- is still on the last floor inside: keep it.
                held = held + (moved or 0)
                if held > HOLD and not (indoors and candCount == 0) then z, held, outside = nil, 0, nil end
            end
        end
        if not z and candCount == 1 then z, outside = candidates[1], not candIndoor[1] end
        -- Landed on a hole in the data under a mountain: the street beside it.
        if not z and city and candCount == 0 then
            local loading
            z, loading = streetUnder({SurfacesAt = surfacesAt}, map, x, y)
            if z then outside = false elseif loading then loaded = false end
        end
    end

    -- The floor proved wrong (no walk from it): read it again from scratch.
    function follower:forget()
        z, held, lastX, loaded, outside, lastIndoors = nil, 0, nil, false, nil, nil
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
    namespace.NewTour = newTour
    namespace.NewWalkProgress = newWalkProgress
    namespace.NewFloorFollower = newFloorFollower
    namespace.IsUnderground = function(uiMapID) return UNDERGROUND[uiMapID or 0] == true end
end
return newNavigation
