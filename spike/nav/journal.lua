-- Route only the player's held quests. All points returned to the walker
-- use world coordinates (north, west) and the instance ID, including 0.
local _, ns = ...
local db = ns.JournalDB
local L = ns.L

-- Names in the client's language come from EZpex_Lang_<locale>, loaded once:
-- the client's objective lines are matched against them. Without that pack
-- (English client, or a deleted folder) the English names stay.
local namesLoaded
local function loadNames()
    if namesLoaded then return end
    namesLoaded = true
    local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
    if ns.Locale ~= "enUS" and load and not EZpexLangNames then pcall(load, "EZpex_Lang_" .. ns.Locale) end
    local names = EZpexLangNames
    EZpexLangNames = nil
    if type(names) ~= "table" then return end
    for id, name in pairs(names.quest or {}) do local r = db.quests[id]; if r then r[1] = name end end
    for id, name in pairs(names.npc or {}) do local r = db.entities[id]; if r then r[1] = name end end
    for id, name in pairs(names.object or {}) do local r = db.entities[-id]; if r then r[1] = name end end
    for id, name in pairs(names.item or {}) do local r = db.items[id]; if r then r[1] = name end end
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

local function livePoint(zone, u, v)
    if type(zone) ~= "number" or zone <= 0 or type(u) ~= "number" or type(v) ~= "number"
        or u < 0 or u > 1 or v < 0 or v > 1 or not (C_Map and CreateVector2D) then return end
    local map, pos = read(C_Map.GetWorldPosFromMapPos, zone, CreateVector2D(u, v))
    if type(map) ~= "number" or not pos then return end
    local x, y = read(pos.GetXY, pos)
    if type(x) == "number" and type(y) == "number" then return {uiMapID = zone, map = map, x = x, y = y} end
end

local function position(zone, frame, x, y, ctx)
    local bounds
    if frame == 0 then
        bounds = db.frames[zone]
    else
        bounds = ctx.liveBounds[zone]
        if bounds == nil then
            local nw, se = livePoint(zone, 0, 0), livePoint(zone, 1, 1)
            bounds = nw and se and nw.map == se.map and {nw.map, nw.x, se.x, nw.y, se.y} or db.liveFrames[zone] or false
            ctx.liveBounds[zone] = bounds
        end
    end
    if bounds then
        return {uiMapID = zone, map = bounds[1], x = bounds[2] + (bounds[3] - bounds[2]) * y / 100,
            y = bounds[4] + (bounds[5] - bounds[4]) * x / 100}
    end
    if frame == 1 then return livePoint(zone, x / 100, y / 100) end
end

local function spots(packed, ctx, name)
    local out = {}
    for zone, frame, x, y in packed:gmatch("(%d+),(%d+),([%-%.%d]+),([%-%.%d]+)") do
        local p = position(tonumber(zone), tonumber(frame), tonumber(x), tonumber(y), ctx)
        if p then
            p.name = name
            out[#out + 1] = p
        end
    end
    return out
end

local function entityPoints(refs, ctx)
    local result = {}
    for _, ref in ipairs(refs) do
        local entity = db.entities[ref]
        if entity then
            if not ctx.entities[ref] then ctx.entities[ref] = spots(entity[2], ctx, entity[1]) end
            for _, p in ipairs(ctx.entities[ref]) do result[#result + 1] = p end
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
    return entityPoints({kind == 3 and -id or id}, ctx)
end

local liveKinds = {monster = 1, item = 2, object = 3, event = 4, log = 4, talkto = 5}
-- Objective kinds 1 to 5: monster, item, object, event, talk.
local actions = {"KILL", "OBTAIN", "FIND", "OBJECTIVE", "TALK_TO"}

-- The client and the data usually enumerate the lines in the same order.
-- Match on the entity or localized name first, so completed lines stay
-- attached to their own spawn when the two lists disagree.
local function matchGoals(lines, goals)
    local matches, used = {}, {}
    for i, line in ipairs(lines) do
        local label = (public(line.text) or ""):lower()
        local id, kind = public(line.objectID), liveKinds[public(line.type)]
        for j, g in ipairs(goals) do
            local record = target(g)
            if not used[j] and ((id and id > 0 and g[2] == id and (not kind or kind == g[1]))
                or (record and label:find(record[1]:lower(), 1, true))) then
                matches[i], used[j] = g, true
                break
            end
        end
    end
    for i, line in ipairs(lines) do
        if not matches[i] then
            local kind = liveKinds[public(line.type)]
            local function fits(j)
                local g = goals[j]
                return g and not used[j] and (not kind or kind == g[1] or (kind == 4 and g[1] == 5))
            end
            local j = i
            if not fits(j) then
                for k = 1, #goals do if fits(k) then j = k break end end
            end
            if fits(j) then matches[i], used[j] = goals[j], true end
        end
    end
    return matches
end

local function lineTitle(line, goal)
    local title = line and public(line.text)
    if not title or title == "" then
        local record = goal and target(goal)
        title = record and ns.Fill(L[actions[goal[1]]], record[1]) or L.OBJECTIVE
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
    for _, poi in ipairs(ctx.mapQuests[zone] or {}) do
        if public(poi.questID) == id then
            point = waypoint(zone, public(poi.x), public(poi.y))
            if point then return point end
        end
    end
end

local function readyToHandIn(id, info, lines, record)
    local api = C_QuestLog
    local flagged = isSet(read(api.ReadyForTurnIn, id)) or isSet(read(api.IsComplete, id))
        or isSet(public(info.isComplete))
    for _, line in ipairs(lines or {}) do
        local kind = public(line.type)
        local need, have = public(line.numRequired), public(line.numFulfilled)
        if (kind == "item" or kind == "monster") and not isSet(public(line.finished))
            and type(need) == "number" and type(have) == "number" and have < need then return false end
    end
    if flagged then return true end
    if not record or not (record[3] and record[3][1]) or not record[4] or isSet(public(info.startEvent))
        or isSet(read(IsQuestSequenced, id)) or (HaveQuestData and not isSet(read(HaveQuestData, id))) then
        return false
    end
    local count = read(api.GetNumQuestObjectives, id)
    -- nil while loading is ambiguous. A cached quest with an explicit native
    -- count of zero also occurs for delivery quests that return no table.
    if not lines and not (count == 0 and isSet(read(HaveQuestData, id))) then return false end
    local n = lines and #lines or 0
    if (count and count ~= n) or n ~= #record[4] then return false end
    local price = read(api.GetRequiredMoney, id)
    if type(price) ~= "number" or (price > 0 and (read(GetMoney) or 0) < price) then return false end
    if n == 0 then
        local handover = record[6]
        if not handover then return false end
        for _, item in ipairs(handover) do
            if (read(C_Item and C_Item.GetItemCount or GetItemCount, item) or 0) < 1 then return false end
        end
    else
        -- Forever occasionally completes every item row without setting its
        -- quest-level flag. Require all known and live rows to corroborate it.
        local matched = matchGoals(lines, record[4])
        for i, line in ipairs(lines) do
            local goal = matched[i]
            if public(line.type) ~= "item" or not isSet(public(line.finished)) or not goal or goal[1] ~= 2 then return false end
            local item = public(line.objectID)
            if type(item) == "number" and item > 0 and item ~= goal[2] then return false end
            local have, need = public(line.numFulfilled), public(line.numRequired)
            if type(have) ~= "number" or type(need) ~= "number" or need <= 0 or have < need or need ~= goal[3] then return false end
        end
    end
    return true
end

local function questActions(ctx, info, id)
    local record = db.quests[id]
    local title = public(info.title) or read(C_QuestLog.GetTitleForQuestID, id)
        or (record and record[1]) or L.QUEST_N:format(id)
    local lines = read(C_QuestLog.GetQuestObjectives, id)
    local ready = readyToHandIn(id, info, lines, record)
    lines = lines or {}
    local level = read(C_QuestLog.GetQuestDifficultyLevel, id)
    if not level or level <= 0 then level = public(info.level) end
    if not level or level <= 0 then level = record and record[2] end
    if not ready and level and level > ctx.maxLevel then return false end

    local goals = record and record[4] or {}
    local finishes = record and record[3] or {}
    local handins = entityPoints(finishes, ctx)
    local ender = finishes[1] and db.entities[finishes[1]]
    local batch = {remaining = 0}
    local function add(kind, key, label, choices)
        local step = {questID = id, kind = kind, key = ("q%d:%s"):format(id, key), batch = batch,
            title = label, detail = title, choices = choices}
        ctx.steps[#ctx.steps + 1] = step
        if kind == "objective" then batch.remaining = batch.remaining + 1 end
        return step
    end

    -- A quest-level waypoint can be a transit hint. Use it for the current
    -- open line only if the database doesn't locate that individual line.
    local first, fallback
    if not ready then
        local matched = matchGoals(lines, goals)
        local count = #lines > 0 and #lines or #goals
        for i = 1, count do
            local line, goal = lines[i], matched[i]
            if not line then goal = goals[i] end
            if not line or not isSet(public(line.finished)) then
                local step = add("objective", "o" .. i, lineTitle(line, goal), goalPoints(goal, ctx))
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
                if public(lines[1].type) == "talkto" or text:find(recipient, 1, true) then
                    first.choices = handins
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
    return ((b.x - a.x)^2 + (b.y - a.y)^2)^0.5
end

local function nearest(from, choices)
    local best, cost = nil, UNKNOWN
    for _, p in ipairs(choices) do
        local d = distance(from, p)
        if d < cost then best, cost = p, d end
    end
    return best, cost
end

local function greedy(steps, player)
    local ordered, current = {}, player
    while #ordered < #steps do
        local best, point, cost
        for _, step in ipairs(steps) do
            if not step.used and (step.kind ~= "turnin" or step.batch.remaining == 0) then
                local p, d = nearest(current, step.choices)
                if not cost or d < cost then best, point, cost = step, p, d end
            end
        end
        best.used, best.point = true, point
        if best.kind == "objective" then best.batch.remaining = best.batch.remaining - 1 end
        ordered[#ordered + 1] = best
        current = point or current
    end
    return ordered
end

-- Relocate a stop if the detour removed exceeds the detour inserted. This
-- looks beyond the closest next stop, including hand-ins unlocked later.
-- The insertion window never crosses a quest's own prerequisites.
local function shorten(route, player)
    local n = #route
    for pass = 1, 3 do
        local changed = false
        for i = n, 1, -1 do
            local step = route[i]
            local p = step.point
            local prev = i == 1 and player or route[i-1] and route[i-1].point
            local nxt = route[i+1] and route[i+1].point
            if p and prev and (i == n or nxt) then
                local saved = distance(prev, p) + (nxt and distance(p, nxt) - distance(prev, nxt) or 0)
                local best, bestGain = nil, 0.5
                -- j is the index of the step before the inserted stop.
                local lo, hi = 0, n
                for k, other in ipairs(route) do
                    if other.questID == step.questID then
                        if step.kind == "turnin" and other.kind == "objective" then lo = math.max(lo, k) end
                        if step.kind == "objective" and other.kind == "turnin" then hi = k - 1 end
                    end
                end
                for j = lo, hi do
                    local a = j == 0 and player or route[j] and route[j].point
                    local b = route[j+1] and route[j+1].point
                    if j ~= i and j ~= i-1 and a and (j == n or b) then
                        local extra = distance(a, p) + (b and distance(p, b) - distance(a, b) or 0)
                        if saved - extra > bestGain then best, bestGain = j, saved - extra end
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
    local prev = player
    for i, step in ipairs(route) do
        if step.point and #step.choices > 1 then
            local nxt = route[i+1] and route[i+1].point
            local function localCost(p)
                return distance(prev, p) + (nxt and distance(p, nxt) or 0)
            end
            local cost = localCost(step.point)
            for _, p in ipairs(step.choices) do
                local candidate = localCost(p)
                if candidate < cost then step.point, cost = p, candidate end
            end
        end
        prev = step.point or prev
    end
end

-- Finish the hand-ins in the player's immediate vicinity before optimising
-- the rest of the trip. Use a fixed radius from the player so a chain of
-- close recipients cannot pull a distant town into the local group.
local function nearby(player, p, radius)
    radius = radius or 150
    return player and p.map == player.map and (p.x-player.x)^2 + (p.y-player.y)^2 <= radius^2
end

function ns.HasNearbyTurnIn(player, points)
    for _, p in ipairs(points or {}) do
        if nearby(player, p) then return true end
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
    for _, step in ipairs(steps) do step.used, step.point, step.batch.remaining = nil, nil, 0 end
    for _, step in ipairs(steps) do
        if step.kind == "objective" then step.batch.remaining = step.batch.remaining + 1 end
    end
end

local function orderStops(steps, player, home)
    local route = greedy(steps, player)
    local n = 0
    while home and route[n+1] and route[n+1].point and nearby(home, route[n+1].point, NEIGHBOURHOOD) do
        n = n + 1
    end
    if n > 0 and n < #route then
        local here, rest = {}, {}
        for i, step in ipairs(route) do
            local group = i <= n and here or rest
            group[#group+1] = step
        end
        unmark(here)
        route = orderStops(here, player)
        unmark(rest)
        for _, step in ipairs(orderStops(rest, route[#route].point or player)) do route[#route+1] = step end
        return route
    end
    shorten(route, player)
    refineSpawns(route, player)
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
local function trackedQuests(api, count)
    local tracked, any = {}, false
    for i = 1, count do
        local info = read(api.GetInfo, i)
        local id = info and public(info.questID)
        if type(id) == "number" and id > 0 and not isSet(public(info.isHeader)) and isWatched(api, id, i) then
            tracked[id], any = true, true
        end
    end
    return any and tracked or nil
end

function ns.JournalPlan(player, gap)
    loadNames()
    local api = C_QuestLog
    if not (api and api.GetNumQuestLogEntries and api.GetInfo) then
        return {}, L.LOG_UNAVAILABLE
    end
    local level = read(UnitLevel, "player")
    local ctx = {steps = {}, entities = {}, liveBounds = {}, mapQuests = {},
        maxLevel = (level and level > 0) and level + math.max(0, tonumber(gap) or 2) or math.huge}
    local deferred, seen = 0, {}
    local count = read(api.GetNumQuestLogEntries) or 0
    local tracked = trackedQuests(api, count)
    for i = 1, count do
        local info = read(api.GetInfo, i)
        local id = info and public(info.questID)
        if type(id) == "number" and id > 0 and not seen[id] and not isSet(public(info.isHeader))
            and not isSet(public(info.isHidden)) and not isSet(read(api.IsFailed, id))
            and (not tracked or tracked[id]) then
            seen[id] = true
            if not questActions(ctx, info, id) then deferred = deferred + 1 end
        end
    end
    if #ctx.steps == 0 then
        return {}, deferred > 0 and L.ALL_ABOVE or L.NO_ACTIVE
    end
    local localStops, otherStops, readyPoints = {}, {}, {}
    for _, step in ipairs(ctx.steps) do
        if step.readyToTurnIn then
            local here = {}
            for _, p in ipairs(step.choices) do
                readyPoints[#readyPoints+1] = p
                if nearby(player, p) then here[#here+1] = p end
            end
            if #here > 0 then
                step.localTurnIn, step.choices = true, here
            end
        end
        local group = step.localTurnIn and localStops or otherStops
        group[#group+1] = step
    end
    local route = orderStops(localStops, player)
    local last = route[#route]
    for _, step in ipairs(orderStops(otherStops, last and last.point or player, player)) do
        route[#route+1] = step
    end
    for _, step in ipairs(route) do
        if step.recipient and step.point and step.point.name then step.title = step.recipient:format(step.point.name) end
        step.used, step.batch, step.choices, step.recipient = nil, nil, nil, nil
    end
    return route, nil, readyPoints
end

-- /ezpex diag: what the client reports for each held quest, what EZpex
-- concludes from it, and the resulting order of stops. Kept in the saved
-- variables so a bug seen in game can be read back after a /reload.
function ns.JournalDiagnostics(player, gap)
    loadNames()
    local api = C_QuestLog
    local out = {time = read(date, "%Y-%m-%d %H:%M:%S"), level = read(UnitLevel, "player"), gap = gap, quests = {},
        player = player and {map = player.map, x = player.x, y = player.y, uiMapID = player.uiMapID}}
    if not (api and api.GetNumQuestLogEntries and api.GetInfo) then return out end
    local ctx = {steps = {}, entities = {}, liveBounds = {}, mapQuests = {}, maxLevel = math.huge}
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
                        local d = math.sqrt((p.x - player.x)^2 + (p.y - player.y)^2)
                        if not closest or d < closest then closest = d end
                    end
                end
                q.handinDistance = closest and math.floor(closest + .5)
            end
            out.quests[#out.quests + 1] = q
        end
    end
    out.route = {}
    for i, s in ipairs(ns.JournalPlan(player, gap)) do
        out.route[i] = {kind = s.kind, quest = s.questID, title = s.title, ready = s.readyToTurnIn,
            localTurnIn = s.localTurnIn, x = s.point and s.point.x, y = s.point and s.point.y}
    end
    return out
end
