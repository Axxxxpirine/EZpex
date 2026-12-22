-- Route only the player's held quests. All points returned to the walker
-- use world coordinates (north, west) and the instance ID, including 0.
local _, ns = ...
local db = ns.JournalDB
local L = ns.L

local floor, huge, max, min, sqrt = math.floor, math.huge, math.max, math.min, math.sqrt
local ipairs, pairs, tonumber, type = ipairs, pairs, tonumber, type

-- Names in the client's language come from Lang/Names-<locale>.lua, the only
-- language file that keeps its table: the client's objective lines are matched
-- against them. Without it (English client) the English names stay.
local namesLoaded
local function loadNames()
    if namesLoaded then return end
    namesLoaded = true
    local names = EZpexLangNames
    EZpexLangNames = nil
    if type(names) ~= "table" then return end
    if names.quest then
        for id, name in pairs(names.quest) do local r = db.quests[id]; if r then r[1] = name end end
    end
    if names.npc then
        local ammo, trainers, pets = ns.AmmoDB or {}, ns.ClassTrainerDB or {}, ns.PetTrainerDB or {}
        for id, name in pairs(names.npc) do
            local r = db.entities[id]
            if r then r[1] = name end
            r = ammo[id] or trainers[id] or pets[id]
            if r then r[1] = name end
        end
    end
    if names.object then
        for id, name in pairs(names.object) do local r = db.entities[-id]; if r then r[1] = name end end
    end
    if names.item then
        for id, name in pairs(names.item) do local r = db.items[id]; if r then r[1] = name end end
    end
end

local function public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function read(fn, ...)
    if not fn then return end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return public(a), public(b), public(c) end
end

local function isSet(v)
    return v == true or v == 1
end

local probeVec
local function livePoint(zone, u, v)
    if type(zone) ~= "number" or zone <= 0 or type(u) ~= "number" or type(v) ~= "number"
        or u < 0 or u > 1 or v < 0 or v > 1 or not (C_Map and CreateVector2D) then return end
    local vec
    if probeVec and probeVec.SetXY then
        probeVec:SetXY(u, v)
        vec = probeVec
    else
        vec = CreateVector2D(u, v)
        if vec and vec.SetXY then probeVec = vec end
    end
    local map, pos = read(C_Map.GetWorldPosFromMapPos, zone, vec)
    if type(map) ~= "number" or not pos then return end
    local x, y = read(pos.GetXY, pos)
    if type(x) == "number" and type(y) == "number" then return {uiMapID = zone, map = map, x = x, y = y} end
end

-- Cache live map bounds across plans while C_Map stays the same table.
local cachedCMap, cachedLiveBounds = nil, {}
local function resolveLiveBounds(zone, ctx)
    if C_Map ~= cachedCMap then
        cachedCMap, cachedLiveBounds = C_Map, {}
    end
    local bounds = cachedLiveBounds[zone]
    if bounds then return bounds end
    bounds = ctx.liveBounds[zone]
    if bounds == nil then
        local nw, se = livePoint(zone, 0, 0), livePoint(zone, 1, 1)
        if nw and se and nw.map == se.map then
            bounds = {nw.map, nw.x, se.x, nw.y, se.y}
            cachedLiveBounds[zone] = bounds
        else
            bounds = db.liveFrames[zone] or false
        end
        ctx.liveBounds[zone] = bounds
    end
    return bounds
end

local function position(zone, frame, x, y, ctx)
    local bounds
    if frame == 0 then
        bounds = db.frames[zone]
    else
        bounds = resolveLiveBounds(zone, ctx)
    end
    if bounds then
        return {uiMapID = zone, map = bounds[1], x = bounds[2] + (bounds[3] - bounds[2]) * y * 0.01,
            y = bounds[4] + (bounds[5] - bounds[4]) * x * 0.01}, bounds
    end
    if frame == 1 then return livePoint(zone, x * 0.01, y * 0.01), nil end
end

-- Parse each packed coordinate string once into a flat numeric tuple list,
-- and cache resolved points as long as the referenced map bounds stay identical.
local parsedSpots, resolvedSpots = {}, {}
local function parsePacked(packed)
    local raw = parsedSpots[packed]
    if raw then return raw end
    raw = {}
    local n = 0
    for zone, frame, x, y in packed:gmatch("(%d+),(%d+),([%-%.%d]+),([%-%.%d]+)") do
        raw[n + 1] = tonumber(zone)
        raw[n + 2] = tonumber(frame)
        raw[n + 3] = tonumber(x)
        raw[n + 4] = tonumber(y)
        n = n + 4
    end
    parsedSpots[packed] = raw
    return raw
end

local function boundsValid(entry, ctx)
    local zones, frames, refs = entry.zones, entry.frames, entry.refs
    for i = 1, #zones do
        local current = frames[i] == 0 and db.frames[zones[i]] or resolveLiveBounds(zones[i], ctx)
        if current ~= refs[i] then return false end
    end
    return true
end

local function spots(packed, ctx, name)
    if not packed or packed == "" then return {} end
    local cached = resolvedSpots[packed]
    if cached and cached.name == name and cached.cmap == C_Map and boundsValid(cached, ctx) then
        return cached.points
    end
    local raw = parsePacked(packed)
    local out, count = {}, 0
    local zones, frames, refs, seenZone, cacheable = {}, {}, {}, {}, true
    for i = 1, #raw, 4 do
        local zone, frame = raw[i], raw[i + 1]
        local p, bounds = position(zone, frame, raw[i + 2], raw[i + 3], ctx)
        if p then
            p.name = name
            count = count + 1
            out[count] = p
        end
        if not bounds then
            cacheable = false
        elseif not seenZone[zone * 2 + frame] then
            seenZone[zone * 2 + frame] = true
            local k = #zones + 1
            zones[k], frames[k], refs[k] = zone, frame, bounds
        end
    end
    if cacheable and count > 0 then
        resolvedSpots[packed] = {name = name, cmap = C_Map, zones = zones, frames = frames, refs = refs, points = out}
    end
    return out
end

local function entitySpots(ref, ctx)
    local cached = ctx.entities[ref]
    if cached then return cached end
    local entity = db.entities[ref]
    if not entity then return end
    cached = spots(entity[2], ctx, entity[1])
    ctx.entities[ref] = cached
    return cached
end

local function entityPoints(refs, ctx)
    local nRefs = #refs
    if nRefs == 0 then return {} end
    if nRefs == 1 then
        local list = entitySpots(refs[1], ctx)
        return (list and #list > 0) and list or {}
    end
    local result, n = {}, 0
    for i = 1, nRefs do
        local list = entitySpots(refs[i], ctx)
        if list then
            for j = 1, #list do
                n = n + 1
                result[n] = list[j]
            end
        end
    end
    return result
end

local function target(goal)
    local kind, id = goal[1], goal[2]
    if not id or kind == 4 then return end
    if kind == 2 then return db.items[id] end
    return db.entities[kind == 3 and -id or id]
end

local function goalPoints(goal, ctx)
    if not goal then return {} end
    local kind, id = goal[1], goal[2]
    if kind == 4 then return spots(goal[4] or "", ctx) end
    if not id then return {} end
    if kind == 2 then
        local item = db.items[id]
        return item and entityPoints(item[2], ctx) or {}
    end
    local list = entitySpots(kind == 3 and -id or id, ctx)
    return (list and #list > 0) and list or {}
end

local liveKinds = {monster = 1, item = 2, object = 3, event = 4, log = 4, talkto = 5}
-- Objective kinds 1 to 5: monster, item, object, event, talk.
local actions = {"KILL", "OBTAIN", "FIND", "OBJECTIVE", "TALK_TO"}

-- The client and the data usually enumerate the lines in the same order.
-- Match exact entity/item IDs first, then longest localized name match so a
-- shorter prefix (e.g. "Wolf") never steals a longer target ("Grey Wolf"),
-- and finally fall back to order and objective kind.
local function matchGoals(lines, goals)
    local matches, used = {}, {}
    local nLines, nGoals = #lines, #goals
    -- Pass 1a: exact objectID match.
    for i = 1, nLines do
        local line = lines[i]
        local id = public(line.objectID)
        if id and id > 0 then
            local kind = liveKinds[public(line.type)]
            for j = 1, nGoals do
                local g = goals[j]
                if not used[j] and g[2] == id and (not kind or kind == g[1]) then
                    matches[i], used[j] = g, true
                    break
                end
            end
        end
    end
    -- Pass 1b: localized name substring match, preferring matching kind and longest name.
    for i = 1, nLines do
        if not matches[i] then
            local line = lines[i]
            local label = (public(line.text) or ""):lower()
            if label ~= "" then
                local kind = liveKinds[public(line.type)]
                local bestJ, bestSameKind, bestLen = nil, false, 0
                for j = 1, nGoals do
                    if not used[j] then
                        local g = goals[j]
                        local record = target(g)
                        local name = record and record[1]
                        if name and name ~= "" then
                            local lowerName = name:lower()
                            if label:find(lowerName, 1, true) then
                                local sameKind = not kind or kind == g[1]
                                local nameLen = #lowerName
                                if (sameKind and not bestSameKind)
                                    or (sameKind == bestSameKind and nameLen > bestLen) then
                                    bestJ, bestSameKind, bestLen = j, sameKind, nameLen
                                end
                            end
                        end
                    end
                end
                if bestJ then
                    matches[i], used[bestJ] = goals[bestJ], true
                end
            end
        end
    end
    -- Pass 2: positional / kind fallback.
    for i = 1, nLines do
        if not matches[i] then
            local kind = liveKinds[public(lines[i].type)]
            local g = goals[i]
            local j
            if g and not used[i] and (not kind or kind == g[1] or (kind == 4 and g[1] == 5)) then
                j = i
            else
                for k = 1, nGoals do
                    local gk = goals[k]
                    if gk and not used[k] and (not kind or kind == gk[1] or (kind == 4 and gk[1] == 5)) then
                        j = k
                        break
                    end
                end
            end
            if j then matches[i], used[j] = goals[j], true end
        end
    end
    return matches
end

local function lineTitle(line, goal)
    local title = line and public(line.text)
    if not title or title == "" then
        local record = goal and target(goal)
        local key = goal and actions[goal[1]]
        title = record and key and ns.Fill(L[key], record[1]) or L.OBJECTIVE
    end
    local have, need
    if line then
        have, need = public(line.numFulfilled), public(line.numRequired)
    end
    if type(have) == "number" and type(need) == "number" and need > 0
        and not title:find("%d+%s*/%s*%d+") then
        title = ("%s · %d/%d"):format(title, have, need)
    end
    return title
end

local function questWaypoint(id, ctx, record)
    local api = C_QuestLog
    local function waypoint(zone, u, v)
        if type(zone) == "number" and zone > 0 and type(u) == "number" and u >= 0 and u <= 1
            and type(v) == "number" and v >= 0 and v <= 1 then
            return position(zone, 1, u * 100, v * 100, ctx)
        end
    end
    local point = waypoint(read(api.GetNextWaypoint, id))
    if point then return point end
    local zone = read(GetQuestUiMapID, id)
    if not zone or zone <= 0 then zone = record and record[5] end
    if not zone or zone <= 0 then zone = read(C_Map and C_Map.GetBestMapForUnit, "player") end
    if type(zone) ~= "number" or zone <= 0 then return end
    point = waypoint(zone, read(api.GetNextWaypointForMap, id, zone))
    if point then return point end
    if ctx.mapQuests[zone] == nil then
        ctx.mapQuests[zone] = read(api.GetQuestsOnMap, zone) or false
    end
    local pois = ctx.mapQuests[zone]
    if pois then
        for i = 1, #pois do
            local poi = pois[i]
            if public(poi.questID) == id then
                point = waypoint(zone, public(poi.x), public(poi.y))
                if point then return point end
            end
        end
    end
end

local function readyToHandIn(id, info, lines, record)
    local api = C_QuestLog
    local flagged = isSet(read(api.ReadyForTurnIn, id)) or isSet(read(api.IsComplete, id))
        or isSet(public(info.isComplete))
    if lines then
        for i = 1, #lines do
            local line = lines[i]
            local kind = public(line.type)
            local need, have = public(line.numRequired), public(line.numFulfilled)
            if (kind == "item" or kind == "monster") and not isSet(public(line.finished))
                and type(need) == "number" and type(have) == "number" and have < need then return false end
        end
    end
    if flagged then return true end
    local hasData = not HaveQuestData or isSet(read(HaveQuestData, id))
    if not record or not (record[3] and record[3][1]) or not record[4] or isSet(public(info.startEvent))
        or isSet(read(IsQuestSequenced, id)) or not hasData then
        return false
    end
    local count = read(api.GetNumQuestObjectives, id)
    -- nil while loading is ambiguous. A cached quest with an explicit native
    -- count of zero also occurs for delivery quests that return no table.
    if not lines and not (count == 0 and HaveQuestData and hasData) then return false end
    local n = lines and #lines or 0
    if (count and count ~= n) or n ~= #record[4] then return false end
    local price = read(api.GetRequiredMoney, id)
    if type(price) ~= "number" or (price > 0 and (read(GetMoney) or 0) < price) then return false end
    if n == 0 then
        local handover = record[6]
        if not handover then return false end
        local getCount = C_Item and C_Item.GetItemCount or GetItemCount
        for i = 1, #handover do
            if (read(getCount, handover[i]) or 0) < 1 then return false end
        end
    else
        -- Forever occasionally completes every item row without setting its
        -- quest-level flag. Require all known and live rows to corroborate it.
        local matched = matchGoals(lines, record[4])
        for i = 1, n do
            local line, goal = lines[i], matched[i]
            if public(line.type) ~= "item" or not isSet(public(line.finished)) or not goal or goal[1] ~= 2 then
                return false, matched
            end
            local item = public(line.objectID)
            if type(item) == "number" and item > 0 and item ~= goal[2] then return false, matched end
            local have, need = public(line.numFulfilled), public(line.numRequired)
            if type(have) ~= "number" or type(need) ~= "number" or need <= 0 or have < need or need ~= goal[3] then
                return false, matched
            end
        end
    end
    return true
end

local function questActions(ctx, info, id)
    local record = db.quests[id]
    local title = public(info.title) or read(C_QuestLog.GetTitleForQuestID, id)
        or (record and record[1]) or L.QUEST_N:format(id)
    local lines = read(C_QuestLog.GetQuestObjectives, id)
    local ready, preMatched = readyToHandIn(id, info, lines, record)
    lines = lines or {}
    local level = read(C_QuestLog.GetQuestDifficultyLevel, id)
    if not level or level <= 0 then level = public(info.level) end
    if not level or level <= 0 then level = record and record[2] end
    if not ready and level and (level > ctx.maxLevel or level < ctx.minLevel) then return false end

    local goals = record and record[4] or {}
    local finishes = record and record[3] or {}
    local handins = entityPoints(finishes, ctx)
    local ender = finishes[1] and db.entities[finishes[1]]
    local batch = {remaining = 0}
    local function add(kind, key, label, choices)
        local step = {questID = id, kind = kind, key = ("q%d:%s"):format(id, key), batch = batch,
            title = label, detail = title, quest = title, level = level, choices = choices}
        ctx.steps[#ctx.steps + 1] = step
        if kind == "objective" then batch.remaining = batch.remaining + 1 end
        return step
    end

    -- A quest-level waypoint can be a transit hint. Use it for the current
    -- open line only if the database doesn't locate that individual line.
    local first, fallback
    if not ready then
        local matched = preMatched or matchGoals(lines, goals)
        local count = #lines > 0 and #lines or #goals
        for i = 1, count do
            local line, goal = lines[i], matched[i]
            if not line then goal = goals[i] end
            if not line or not isSet(public(line.finished)) then
                local step = add("objective", "o" .. i, lineTitle(line, goal), goalPoints(goal, ctx))
                if line then step.have, step.need = public(line.numFulfilled), public(line.numRequired) end
                -- Someone to talk to is an NPC: maybe inside a house, never another spawn.
                if (line and public(line.type) == "talkto") or (goal and goal[1] == liveKinds.talkto) then step.talk = true end
                if not first then first = step end
            end
        end
        if not first then
            if count == 0 and ender then
                -- Delivery/dialogue quests often have no log lines. The
                -- recipient is the only known stop even before the flag updates.
                fallback = questWaypoint(id, ctx, record)
                local step = add("objective", "visit", L.TALK_TO:format(ender[1]), #handins > 0 and handins or {fallback})
                step.recipient = L.TALK_TO
                return true
            end
            first = add("objective", "verify", count > 0 and L.VERIFY or L.FOLLOW, {})
        end
        if #first.choices == 0 then
            fallback = questWaypoint(id, ctx, record)
            if fallback then
                first.choices[1] = fallback
            elseif #goals == 0 and #lines == 1 and ender then
                local recipient = ender[1]:lower()
                local text = (public(lines[1].text) or ""):lower()
                if public(lines[1].type) == "talkto" or (recipient ~= "" and text:find(recipient, 1, true)) then
                    first.choices, first.talk = handins, true
                end
            end
        end
    end
    if ready and #handins == 0 then handins = {questWaypoint(id, ctx, record)} end
    local label = ender and L.TURNIN_TO:format(ender[1]) or L.TURNIN
    local step = add("turnin", "end", label, handins)
    step.readyToTurnIn = ready
    step.recipient = L.TURNIN_TO
    return true
end

-- Costs in world yards. A continent change is more expensive than walking
-- within a zone. Missing coordinates go to the end of the feasible steps.
local CROSS, UNKNOWN = 100000, 10000000
local function distance(a, b)
    if not b then return UNKNOWN end
    if not a then return 0 end
    if a.map ~= b.map then return CROSS end
    local dx, dy = b.x - a.x, b.y - a.y
    return sqrt(dx * dx + dy * dy)
end

local function nearest(from, choices)
    local n = #choices
    if n == 0 then return nil, UNKNOWN end
    if not from then return choices[1], 0 end
    local fMap, fx, fy = from.map, from.x, from.y
    local bestSame, bestSq = nil, huge
    local bestCross = nil
    for i = 1, n do
        local p = choices[i]
        if p.map == fMap then
            local dx, dy = p.x - fx, p.y - fy
            local sq = dx * dx + dy * dy
            if sq < bestSq then bestSame, bestSq = p, sq end
        elseif not bestCross then
            bestCross = p
        end
    end
    if bestSame then
        local d = sqrt(bestSq)
        if not bestCross or d < CROSS then return bestSame, d end
    end
    if bestCross then return bestCross, CROSS end
    return nil, UNKNOWN
end

local function greedy(steps, player)
    local nSteps = #steps
    local ordered, current = {}, player
    for count = 1, nSteps do
        local best, point, cost
        for i = 1, nSteps do
            local step = steps[i]
            if not step.used and (step.kind ~= "turnin" or step.batch.remaining == 0) then
                local p, d = nearest(current, step.choices)
                if not cost or d < cost then best, point, cost = step, p, d end
            end
        end
        best.used, best.point = true, point
        if best.kind == "objective" then best.batch.remaining = best.batch.remaining - 1 end
        ordered[count] = best
        current = point or current
    end
    return ordered
end

-- Relocate a stop if the detour removed exceeds the detour inserted. This
-- looks beyond the closest next stop, including hand-ins unlocked later.
-- The insertion window never crosses a quest's own prerequisites.
local function shorten(route, player)
    local n = #route
    if n < 2 then return end
    for _ = 1, 3 do
        local changed = false
        for i = n, 1, -1 do
            local step = route[i]
            local p = step.point
            local prev = i == 1 and player or route[i - 1] and route[i - 1].point
            local nxt = route[i + 1] and route[i + 1].point
            if p and prev and (i == n or nxt) then
                local saved = distance(prev, p) + (nxt and distance(p, nxt) - distance(prev, nxt) or 0)
                local best, bestGain = nil, 0.5
                -- j is the index of the step before the inserted stop.
                local lo, hi = 0, n
                local qid, skind = step.questID, step.kind
                for k = 1, n do
                    local other = route[k]
                    if other.questID == qid then
                        if skind == "turnin" and other.kind == "objective" and k > lo then lo = k end
                        if skind == "objective" and other.kind == "turnin" and k - 1 < hi then hi = k - 1 end
                    end
                end
                for j = lo, hi do
                    if j ~= i and j ~= i - 1 then
                        local a = j == 0 and player or route[j] and route[j].point
                        local b = route[j + 1] and route[j + 1].point
                        if a and (j == n or b) then
                            local extra = distance(a, p) + (b and distance(p, b) - distance(a, b) or 0)
                            local gain = saved - extra
                            if gain > bestGain then best, bestGain = j, gain end
                        end
                    end
                end
                if best then
                    table.remove(route, i)
                    table.insert(route, best < i and best + 1 or best, step)
                    changed = true
                end
            end
        end
        if not changed then break end
    end
end

-- After changing the order, another spawn of the same target can now sit
-- closer to both neighbouring stops (especially for mobs in several zones).
local function refineSpawns(route, player)
    local prev, moved = player, false
    local n = #route
    for i = 1, n do
        local step = route[i]
        local choices = step.choices
        if step.point and #choices > 1 then
            local nxt = route[i + 1] and route[i + 1].point
            local cost = distance(prev, step.point) + (nxt and distance(step.point, nxt) or 0)
            for j = 1, #choices do
                local p = choices[j]
                local candidate = distance(prev, p) + (nxt and distance(p, nxt) or 0)
                if candidate < cost then
                    step.point, cost, moved = p, candidate, true
                end
            end
        end
        prev = step.point or prev
    end
    return moved
end

-- The other spawns of an objective's target, nearest the chosen one first, for
-- when the walker finds no walk to it: a spawn on a slope or ledge the terrain
-- maps join to nothing (Wetlands, 11.12.2026: a Goaz Warder at 36.7, 52.0, the
-- one closest to Prospector Whelgar, while the nine others are walked to).
-- Sources of one objective often share a spot (quest 1110: five objects at
-- the same coordinates): spots within SPREAD yd of one already kept are one.
local ALTERNATES, SPREAD = 4, 5
local function alternates(point, choices)
    if not point or not choices or #choices < 2 then return nil end
    local list = {}
    for i = 1, #choices do
        local p = choices[i]
        if p ~= point and p.map == point.map then
            local dx, dy = p.x - point.x, p.y - point.y
            list[#list + 1] = {p = p, d = dx * dx + dy * dy, i = i}
        end
    end
    table.sort(list, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.i < b.i end)
    local out, kept = {}, {point}
    for i = 1, #list do
        local p, apart = list[i].p, true
        for k = 1, #kept do
            local dx, dy = p.x - kept[k].x, p.y - kept[k].y
            if dx * dx + dy * dy <= SPREAD * SPREAD then apart = false; break end
        end
        if apart then
            out[#out + 1], kept[#kept + 1] = p, p
            if #out == ALTERNATES then break end
        end
    end
    return out[1] and out or nil
end

-- Finish the hand-ins in the player's immediate vicinity before optimising
-- the rest of the trip. Use a fixed radius from the player so a chain of
-- close recipients cannot pull a distant town into the local group.
local function nearby(player, p, radius)
    if not player or p.map ~= player.map then return false end
    radius = radius or 150
    local dx, dy = p.x - player.x, p.y - player.y
    return dx * dx + dy * dy <= radius * radius
end

function ns.HasNearbyTurnIn(player, points)
    if not points then return false end
    for i = 1, #points do
        if nearby(player, points[i]) then return true end
    end
    return false
end

-- Work around the character comes before a long trip. Over the whole tour,
-- leaving it for later can look shorter when the route comes back anyway
-- (for instance to hand in another quest in the same town), but that return
-- is far off and uncertain, while the player is here now. The nearest-first
-- stops within this radius are ordered among themselves, then the rest.
local NEIGHBOURHOOD = 400

-- Clear the marks of a previous greedy pass over these steps.
local function unmark(steps)
    for i = 1, #steps do
        local step = steps[i]
        step.used, step.point, step.batch.remaining = nil, nil, 0
    end
    for i = 1, #steps do
        local step = steps[i]
        if step.kind == "objective" then step.batch.remaining = step.batch.remaining + 1 end
    end
end

local function orderStops(steps, player, home)
    local route = greedy(steps, player)
    local n = 0
    while home and route[n + 1] and route[n + 1].point and nearby(home, route[n + 1].point, NEIGHBOURHOOD) do
        n = n + 1
    end
    if n > 0 and n < #route then
        local here, rest = {}, {}
        for i = 1, #route do
            local group = i <= n and here or rest
            group[#group + 1] = route[i]
        end
        unmark(here)
        route = orderStops(here, player)
        unmark(rest)
        local tail = orderStops(rest, route[#route].point or player)
        for i = 1, #tail do route[#route + 1] = tail[i] end
        return route
    end
    shorten(route, player)
    if refineSpawns(route, player) then
        shorten(route, player)
        refineSpawns(route, player)
    end
    return route
end

-- Is this quest in the objective tracker? nil when the client can't tell.
local function isWatched(api, id, index)
    if api.GetQuestWatchType then
        local ok, kind = pcall(api.GetQuestWatchType, id)
        if ok then return public(kind) ~= nil end
    elseif IsQuestWatched then
        local ok, watched = pcall(IsQuestWatched, index)
        if ok then return isSet(public(watched)) end
    end
end

-- The player focuses the route by unchecking quests in the tracker (or in
-- Questie, which keeps the native watch list in step): only the quests still
-- tracked count. With none tracked, for instance with auto-tracking off,
-- every held quest counts as before.
-- gap: levels allowed above the character (default 2); below: levels allowed
-- under it, or nil for no lower limit. A quest ready to hand in always counts.
-- focus: a quest ID chosen in the tracker ("Guide to this quest"); while it is
-- in the log, only that quest counts. all: every held quest counts, tracked or
-- not (the client caps the tracked quests: past it, the rest cannot be checked).
-- skipped: {[questID] = true} for the quests the player skipped ("Skip this
-- quest"); they stay out of the route until resumed, unless focused.
-- turnins: only the hand-ins of the quests ready now, tracked or not, whatever
-- the focus ("Hand in all completed quests"); skipped quests stay out.
function ns.JournalPlan(player, gap, below, focus, all, skipped, turnins)
    loadNames()
    local api = C_QuestLog
    if not (api and api.GetNumQuestLogEntries and api.GetInfo) then
        return {}, L.LOG_UNAVAILABLE
    end
    local level = read(UnitLevel, "player")
    local known = level and level > 0
    below = tonumber(below)
    local ctx = {steps = {}, entities = {}, liveBounds = {}, mapQuests = {},
        maxLevel = known and level + max(0, tonumber(gap) or 2) or huge,
        minLevel = (known and below) and level - max(0, below) or -huge}
    local entries, nEntries, seen, anyWatched = {}, 0, {}, false
    local count = read(api.GetNumQuestLogEntries) or 0
    for i = 1, count do
        local info = read(api.GetInfo, i)
        local id = info and public(info.questID)
        if type(id) == "number" and id > 0 and not seen[id] and not isSet(public(info.isHeader))
            and not isSet(public(info.isHidden)) and not isSet(read(api.IsFailed, id)) then
            seen[id] = true
            local watched = isWatched(api, id, i) and true or false
            if watched then anyWatched = true end
            nEntries = nEntries + 1
            entries[nEntries] = {info = info, id = id, watched = watched}
        end
    end
    local deferred, passed = 0, 0
    local focused = not turnins and focus and seen[focus]
    all = all or turnins
    skipped = type(skipped) == "table" and skipped or {}
    for i = 1, nEntries do
        local entry = entries[i]
        if (focused and entry.id == focus) or (not focused and (all or not anyWatched or entry.watched)) then
            if skipped[entry.id] and not (focused and entry.id == focus) then passed = passed + 1
            elseif not questActions(ctx, entry.info, entry.id) then deferred = deferred + 1 end
        end
    end
    if turnins then
        local ready = {}
        for i = 1, #ctx.steps do
            if ctx.steps[i].readyToTurnIn then ready[#ready + 1] = ctx.steps[i] end
        end
        ctx.steps = ready
        if #ready == 0 then return {}, L.TURNINS_NONE end
    end
    if #ctx.steps == 0 then
        if deferred > 0 then return {}, L.OUT_OF_RANGE end
        return {}, passed > 0 and L.ALL_SKIPPED or L.NO_ACTIVE
    end
    local localStops, otherStops, readyPoints = {}, {}, {}
    for i = 1, #ctx.steps do
        local step = ctx.steps[i]
        if step.readyToTurnIn then
            local here = {}
            local choices = step.choices
            for j = 1, #choices do
                local p = choices[j]
                readyPoints[#readyPoints + 1] = p
                if nearby(player, p) then here[#here + 1] = p end
            end
            if #here > 0 then
                step.localTurnIn, step.choices = true, here
            end
        end
        local group = step.localTurnIn and localStops or otherStops
        group[#group + 1] = step
    end
    local route = orderStops(localStops, player)
    local last = route[#route]
    local rest = orderStops(otherStops, last and last.point or player, player)
    for i = 1, #rest do route[#route + 1] = rest[i] end
    for i = 1, #route do
        local step = route[i]
        if step.recipient and step.point and step.point.name then step.title = step.recipient:format(step.point.name) end
        -- A turn-in or someone to talk to ends at a quest's NPC (client.lua).
        step.npc = (step.recipient ~= nil or step.talk) or nil
        if step.kind == "objective" and not step.npc then step.alternates = alternates(step.point, step.choices) end
        step.used, step.batch, step.choices, step.recipient, step.talk = nil, nil, nil, nil, nil
    end
    return route, nil, readyPoints
end

-- /ezpex diag: what the client reports for each held quest, what EZpex
-- concludes from it, and the resulting order of stops. Kept in the saved
-- variables so a bug seen in game can be read back after a /reload.
function ns.JournalDiagnostics(player, gap, below, all, skipped)
    loadNames()
    local api = C_QuestLog
    local out = {time = read(date, "%Y-%m-%d %H:%M:%S"), level = read(UnitLevel, "player"), gap = gap, below = below, quests = {},
        player = player and {map = player.map, x = player.x, y = player.y, uiMapID = player.uiMapID}}
    if not (api and api.GetNumQuestLogEntries and api.GetInfo) then return out end
    local ctx = {steps = {}, entities = {}, liveBounds = {}, mapQuests = {}, maxLevel = huge, minLevel = -huge}
    for i = 1, read(api.GetNumQuestLogEntries) or 0 do
        local info = read(api.GetInfo, i)
        local id = info and public(info.questID)
        if type(id) == "number" and id > 0 and not isSet(public(info.isHeader)) then
            local record = db.quests[id]
            local lines = read(api.GetQuestObjectives, id)
            local q = {id = id, title = public(info.title), level = public(info.level),
                isComplete = public(info.isComplete), hidden = public(info.isHidden),
                readyForTurnIn = read(api.ReadyForTurnIn, id), apiComplete = read(api.IsComplete, id),
                failed = read(api.IsFailed, id), objectiveCount = read(api.GetNumQuestObjectives, id),
                watched = isWatched(api, id, i),
                known = record ~= nil, ready = readyToHandIn(id, info, lines, record), lines = {}}
            for _, line in ipairs(lines or {}) do
                q.lines[#q.lines + 1] = {type = public(line.type), text = public(line.text),
                    finished = public(line.finished), have = public(line.numFulfilled),
                    need = public(line.numRequired), object = public(line.objectID)}
            end
            if record then
                q.enders, q.goals = record[3], #(record[4] or {})
                local closest
                for _, p in ipairs(entityPoints(record[3] or {}, ctx)) do
                    if player and p.map == player.map then
                        local dx, dy = p.x - player.x, p.y - player.y
                        local d = sqrt(dx * dx + dy * dy)
                        if not closest or d < closest then closest = d end
                    end
                end
                q.handinDistance = closest and floor(closest + .5)
            end
            out.quests[#out.quests + 1] = q
        end
    end
    out.route = {}
    out.skipped = {}
    for id in pairs(type(skipped) == "table" and skipped or {}) do out.skipped[#out.skipped + 1] = id end
    for i, s in ipairs(ns.JournalPlan(player, gap, below, nil, all, skipped)) do
        out.route[i] = {kind = s.kind, quest = s.questID, title = s.title, ready = s.readyToTurnIn,
            localTurnIn = s.localTurnIn, x = s.point and s.point.x, y = s.point and s.point.y}
    end
    return out
end

-- Service places (services-data.lua): the nearest one of the character's
-- side on its continent, in a straight line. Rows: {name, side, ..., spots at
-- index 4}; side "A", "H", "AH" or empty (neutral). accept(row) filters further.
-- Returns a new point {map, x, y, uiMapID, name, npc} and its distance, or nil.
local function nearestService(rows, player, side, accept)
    if not (player and rows) then return end
    loadNames()
    local ctx = {entities = {}, liveBounds = {}}
    local best, bestId, bestSq = nil, nil, huge
    for id, row in pairs(rows) do
        local faction = row[2]
        if (faction == "" or faction == "AH" or not side or faction == side) and accept(row) then
            local list = spots(row[4], ctx, row[1])
            for i = 1, #list do
                local p = list[i]
                if p.map == player.map then
                    local dx, dy = p.x - player.x, p.y - player.y
                    local sq = dx * dx + dy * dy
                    if sq < bestSq then best, bestId, bestSq = p, id, sq end
                end
            end
        end
    end
    if not best then return end
    -- The resolved spots are cached and shared: hand out a copy.
    return {map = best.map, x = best.x, y = best.y, uiMapID = best.uiMapID, name = best.name, npc = bestId},
        sqrt(bestSq)
end

-- /ezpex munitions. kinds: 1 arrows, 2 bullets, 3 either. side: "A" or "H"
-- (nil: every side).
local AMMO_ARROWS, AMMO_BULLETS = 1, 2
local function sells(have, want)
    return have % (2 * want) >= want
end
function ns.NearestAmmoVendor(player, kinds, side)
    return nearestService(ns.AmmoDB, player, side, function(vendor)
        return (sells(vendor[3], AMMO_ARROWS) and sells(kinds, AMMO_ARROWS))
            or (sells(vendor[3], AMMO_BULLETS) and sells(kinds, AMMO_BULLETS))
    end)
end

-- /ezpex classe. class: the client's class file ("MAGE"); level: the
-- character's. A starting area's trainer teaches only up to a low level: past
-- it, any other trainer of the class on the continent comes first. The point
-- carries the trainer's height, so the walk reaches its floor in a city.
function ns.NearestClassTrainer(player, class, side, level)
    local rows = ns.ClassTrainerDB
    if not (rows and class) then return end
    local function teaches(trainer)
        return (" " .. trainer[3] .. " "):find(" " .. class .. " ", 1, true) ~= nil
    end
    local point, distance = nearestService(rows, player, side, function(trainer)
        return teaches(trainer) and not (level and trainer[6] and level > trainer[6])
    end)
    if not point then point, distance = nearestService(rows, player, side, teaches) end
    if point then point.z = rows[point.npc][5] end
    return point, distance
end

-- /ezpex familiers: the hunters' nearest pet trainer of the side.
function ns.NearestPetTrainer(player, side)
    return nearestService(ns.PetTrainerDB, player, side, function() return true end)
end

-- Nameplate icons: the creatures the held quests still need, by NPC ID.
-- "kill" for a creature to defeat, "loot" for one that drops (or carries) a
-- quest item still missing; a creature to defeat keeps its sword even if it
-- also drops an item. Every held quest counts, tracked or not, whatever its
-- level, but only its unfinished lines.
function ns.QuestTargets(hidden)
    loadNames()
    hidden = type(hidden) == "table" and hidden or {}
    local api = C_QuestLog
    local targets = {}
    if not (api and api.GetNumQuestLogEntries and api.GetInfo) then return targets end
    for i = 1, read(api.GetNumQuestLogEntries) or 0 do
        local info = read(api.GetInfo, i)
        local id = info and public(info.questID)
        local record = type(id) == "number" and db.quests[id]
        if record and not hidden[id] and not isSet(public(info.isHeader)) and not isSet(public(info.isComplete))
            and not isSet(read(api.IsFailed, id)) then
            local goals = record[4] or {}
            local lines = read(api.GetQuestObjectives, id) or {}
            local matched = #lines > 0 and matchGoals(lines, goals) or goals
            for j = 1, #lines > 0 and #lines or #goals do
                local line, goal = lines[j], matched[j]
                if goal and goal[2] and not (line and isSet(public(line.finished))) then
                    if goal[1] == 1 then
                        targets[goal[2]] = "kill"
                    elseif goal[1] == 2 then
                        local item = db.items[goal[2]]
                        local sources = item and item[2] or {}
                        for k = 1, #sources do
                            local npc = sources[k]
                            if npc > 0 and not targets[npc] then targets[npc] = "loot" end
                        end
                    end
                end
            end
        end
    end
    return targets
end

-- The tracker's quest list, in log order: every held quest with its zone (the
-- log's header), level, state, live objective lines, the distance to its
-- nearest open stop (objective, or hand-in once ready), that stop's map
-- (mapID) and its hand-in title.
function ns.QuestLogList(player)
    loadNames()
    local api = C_QuestLog
    local list = {}
    if not (api and api.GetNumQuestLogEntries and api.GetInfo) then return list end
    local ctx = {steps = {}, entities = {}, liveBounds = {}, mapQuests = {}, maxLevel = huge, minLevel = -huge}
    local zone
    for i = 1, read(api.GetNumQuestLogEntries) or 0 do
        local info = read(api.GetInfo, i)
        if info and isSet(public(info.isHeader)) then
            zone = public(info.title)
        elseif info then
            local id = public(info.questID)
            if type(id) == "number" and id > 0 and not isSet(public(info.isHidden)) then
                local record = db.quests[id]
                local level = read(api.GetQuestDifficultyLevel, id)
                if not level or level <= 0 then level = public(info.level) end
                if not level or level <= 0 then level = record and record[2] end
                local q = {id = id, index = i, zone = zone, level = level, watched = isWatched(api, id, i) and true or false,
                    title = public(info.title) or read(api.GetTitleForQuestID, id) or (record and record[1]) or L.QUEST_N:format(id),
                    failed = isSet(read(api.IsFailed, id)), objectives = {}}
                local done, total = 0, 0
                for _, line in ipairs(read(api.GetQuestObjectives, id) or {}) do
                    local have, need = public(line.numFulfilled), public(line.numRequired)
                    local finished = isSet(public(line.finished))
                    q.objectives[#q.objectives + 1] = {text = public(line.text) or "", have = have, need = need, finished = finished}
                    total = total + 1
                    if finished then done = done + 1
                    elseif type(have) == "number" and type(need) == "number" and need > 0 then done = done + min(1, have / need) end
                end
                local first = #ctx.steps + 1
                questActions(ctx, info, id)
                local closest
                for k = first, #ctx.steps do
                    local step = ctx.steps[k]
                    if step.kind == "turnin" then
                        q.complete, q.handIn = step.readyToTurnIn and true or false, step.title
                    end
                end
                for k = first, #ctx.steps do
                    local step = ctx.steps[k]
                    if (step.kind == "turnin") == (q.complete == true) then
                        for _, p in ipairs(step.choices or {}) do
                            q.mapID = q.mapID or p.uiMapID
                            if player and p.map == player.map then
                                local dx, dy = p.x - player.x, p.y - player.y
                                local d = sqrt(dx * dx + dy * dy)
                                if not closest or d < closest then closest, q.mapID = d, p.uiMapID or q.mapID end
                            end
                        end
                    end
                end
                q.complete = q.complete or false
                q.distance = closest
                q.progress = q.complete and 1 or (total > 0 and done / total or 0)
                list[#list + 1] = q
            end
        end
    end
    return list
end
