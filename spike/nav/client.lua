-- WoW event adapter, quest tracker and shared walking route.
local _, ns = ...

local abs, huge, max, min = math.abs, math.huge, math.max, math.min

local function public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function read(fn, ...)
    if not fn then return end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return public(a), public(b), public(c), public(d) end
end

local function fraction(v)
    return type(v) == "number" and v >= 0 and v <= 1
end

local probeVec
local function mapPoint(mapID, u, v)
    if not mapID or not fraction(u) or not fraction(v) then return end
    local vec
    if probeVec and probeVec.SetXY then
        probeVec:SetXY(u, v)
        vec = probeVec
    else
        vec = CreateVector2D(u, v)
        if vec and vec.SetXY then probeVec = vec end
    end
    local map, worldVec = read(C_Map.GetWorldPosFromMapPos, mapID, vec)
    if not map or not worldVec then return end
    local x, y = read(worldVec.GetXY, worldVec)
    if x and y then return { map = map, x = x, y = y, uiMapID = mapID } end
end

local function playerWorldCoordinates()
    local x, y, z, map = read(UnitPosition, "player")
    if x and y and map then return x, y, z, map end
    local mapID = read(C_Map.GetBestMapForUnit, "player")
    if not mapID then return end
    local pos = read(C_Map.GetPlayerMapPosition, mapID, "player")
    if not pos then return end
    local u, v = read(pos.GetXY, pos)
    if not fraction(u) or not fraction(v) then return end
    local point = mapPoint(mapID, u, v)
    if point then return point.x, point.y, nil, point.map, mapID end
end

local floorFollower = ns.NewFloorFollower and ns.Path and ns.Path.SurfacesAt
    and ns.NewFloorFollower(function(...) return read(ns.Path.SurfacesAt, ...) end)

local function playerPosition()
    local x, y, z, map, mapID = playerWorldCoordinates()
    if not x then return end
    -- Forever supplies zero as a placeholder height: follow the floor instead.
    local floors
    if z == 0 then z = nil end
    if not z and floorFollower then
        local indoors = read(IsIndoors)
        mapID = mapID or read(C_Map.GetBestMapForUnit, "player")
        floorFollower:update(map, x, y, indoors == true or indoors == 1, ns.IsUnderground(mapID))
        z, floors = floorFollower:height()
    end
    return {map = map, x = x, y = y, z = z, floors = floors,
        uiMapID = mapID or read(C_Map.GetBestMapForUnit, "player")}
end

local function stitchedMap()
    local api = OpenMapAPI
    if type(api) == "table" and api.major == 1 and (api.version or 0) >= 2
        and api.IsStitched() then return api end
end

local route, walk, drawnRoute, overlay, drawnMap, drawnWidth, drawnHeight, drawnAPI, drawnArt
local drawnIndex, drawnX, drawnY, drawnZ, drawnScale
local painter, endpoint, drawnManual
local manual
local boundsCMap, boundsCache = nil, {}

local function mapBounds(mapID)
    if C_Map ~= boundsCMap then
        boundsCMap, boundsCache = C_Map, {}
    end
    local b = boundsCache[mapID]
    if b then return b end
    local nw, se = mapPoint(mapID, 0, 0), mapPoint(mapID, 1, 1)
    if not nw or not se or se.map ~= nw.map or se.x == nw.x or se.y == nw.y then return nil end
    b = {map = nw.map, nwX = nw.x, nwY = nw.y, invDx = 1 / (se.x - nw.x), invDy = 1 / (se.y - nw.y)}
    boundsCache[mapID] = b
    return b
end

local function clearMap()
    if painter then painter:clear() end
    if endpoint then endpoint:hide() end
end

local function mapLevel(map, canvas, art)
    local levels = map.GetPinFrameLevelsManager and map:GetPinFrameLevelsManager()
    local level = levels and levels:GetValidFrameLevel("PIN_FRAME_LEVEL_QUEST_BLOB")
    return max(level or canvas:GetFrameLevel() + 1, art and art + 1 or 0)
end

-- Independent of the moving quest path. Only reproject the fixed loop and
-- its optional resource dots when the map or the selection changes.
local farmLayer, farmPainter, lastLoop, farmMap, farmAPI, farmArt, farmW, farmH, farmScale
local function drawGathering(map, canvas, mapID, api, art, w, h, scale)
    local loop = ns.gatheringLoop
    if not loop or (not api and mapID ~= loop.zone) or w <= 0 or h <= 0 then
        if lastLoop then farmLayer:Hide() end
        lastLoop = nil
        return
    end
    if loop == lastLoop and farmMap == mapID and farmAPI == api and farmArt == art
        and farmW == w and farmH == h and farmScale == scale then return end
    if not farmLayer then
        farmLayer = CreateFrame("Frame", nil, canvas)
        farmLayer:SetAllPoints(canvas)
        farmLayer:EnableMouse(false)
        farmPainter = ns.NewRoutePainter(farmLayer, "TOPLEFT", ns.RouteStyle.map)
    end
    lastLoop, farmMap, farmAPI, farmArt, farmW, farmH, farmScale = loop, mapID, api, art, w, h, scale
    farmLayer:SetClipsChildren(not api)
    farmLayer:SetFrameLevel(mapLevel(map, canvas, art))
    farmLayer:Show()
    local function project(point)
        local u, v = point.u, point.v
        if api then u, v = api.CanvasFromWorldPos(point.map, point.x, point.y) end
        if u and v then return u * w, -v * h end
    end
    farmPainter:begin(scale)
    local px, py
    for _, point in ipairs(loop.points) do
        local x, y = project(point)
        if px and x then farmPainter:segment(px, py, x, y) end
        px, py = x, y
    end
    -- Keep dots apart in screen pixels, giving herbs priority over copper.
    local used, gap = {}, 7 / farmPainter.scale
    local function dot(x, y, color)
        if not x then return end
        for i = 1, #used, 2 do
            if (x - used[i])^2 + (y - used[i+1])^2 < gap * gap then return end
        end
        used[#used+1], used[#used+2] = x, y
        farmPainter:gatheringDot(x, y, color)
    end
    dot(project(loop.points[1]))
    for _, node in ipairs(loop.nodes) do
        local x, y = project(node)
        dot(x, y, node.color)
    end
    farmPainter:finish("gathering")
end

-- The hand-in tour: every stop numbered in visiting order, and the walks from
-- one to the next. The walk to the first stop is the live route.
local tour, tourChanged
local tourLayer, tourPainter, ridePainter, tourLabels, tourShown = nil, nil, nil, {}, false
local tourMap, tourAPI, tourArt, tourW, tourH, tourScale
local STOP_GAP = 16 -- screen pixels: consecutive stops closer than this share one label
local function drawTour(map, canvas, mapID, api, art, w, h, scale)
    local stops = tour and not manual and tour.stops or nil
    local b = not api and stops and mapBounds(mapID) or nil
    if not stops or #stops == 0 or w <= 0 or h <= 0 or not (api or b) then
        if tourShown then tourLayer:Hide() end
        tourShown = false
        return
    end
    if tourShown and not tourChanged and tourMap == mapID and tourAPI == api and tourArt == art
        and tourW == w and tourH == h and tourScale == scale then return end
    if not tourLayer then
        tourLayer = CreateFrame("Frame", nil, canvas)
        tourLayer:SetAllPoints(canvas)
        tourLayer:EnableMouse(false)
        tourPainter = ns.NewRoutePainter(tourLayer, "TOPLEFT", ns.RouteStyle.map)
        ridePainter = ns.NewRoutePainter(tourLayer, "TOPLEFT", ns.RouteStyle.map)
    end
    tourShown, tourChanged = true, false
    tourMap, tourAPI, tourArt, tourW, tourH, tourScale = mapID, api, art, w, h, scale
    tourLayer:SetClipsChildren(not api)
    tourLayer:SetFrameLevel(mapLevel(map, canvas, art))
    tourLayer:Show()
    local function project(point)
        local u, v
        if api then u, v = api.CanvasFromWorldPos(point.map, point.x, point.y)
        elseif point.map == b.map then u, v = (point.y - b.nwY) * b.invDy, (point.x - b.nwX) * b.invDx end
        if u and v then return u * w, -v * h, api ~= nil or (fraction(u) and fraction(v)) end
    end
    tourPainter:begin(scale)
    ridePainter:begin(scale)
    local function line(target, points)
        local px, py
        for _, point in ipairs(points) do
            local x, y = project(point)
            -- Off a zone map, keep only what can cross it: its frame clips the rest.
            if px and x and (px ~= x or py ~= y) and (api or (max(px, x) >= 0 and min(px, x) <= w
                and min(py, y) <= 0 and max(py, y) >= -h)) then
                target:segment(px, py, x, y)
            end
            px, py = x, y
        end
    end
    for _, leg in ipairs(tour.legs) do
        for _, piece in ipairs(leg.pieces) do
            if piece.points then line(tourPainter, piece.points)
            elseif piece.from.map == piece.to.map then line(ridePainter, {piece.from, piece.to}) end
        end
    end
    tourPainter:finish("tour")
    ridePainter:finish("ride")
    local used, gap = 0, STOP_GAP / scale
    local first, last, fx, fy
    local function flush()
        if not first then return end
        used = used + 1
        tourLabels[used] = tourLabels[used] or ns.NewStopLabel(tourLayer)
        tourLabels[used]:place(fx, fy, first == last and tostring(first) or first .. "-" .. last, scale)
        first = nil
    end
    for i, stop in ipairs(stops) do
        local x, y, visible = project(stop)
        if not visible then flush()
        elseif first and (x - fx) ^ 2 + (y - fy) ^ 2 < gap * gap then last = i
        else flush(); first, last, fx, fy = i, i, x, y end
    end
    flush()
    for i = used + 1, #tourLabels do tourLabels[i]:hide() end
end

local function drawMap()
    local map = WorldMapFrame
    if not map or not map:IsShown() or not map.GetCanvas then return end
    local canvas, mapID = map:GetCanvas(), map:GetMapID()
    if not canvas or not mapID then return end
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    -- Zooming scales the canvas (OpenMap goes much deeper than Blizzard): the route counters it.
    local scale = canvas.GetScale and canvas:GetScale() or 1
    local api = stitchedMap()
    local art = api and api.ArtTopLevel()
    drawGathering(map, canvas, mapID, api, art, w, h, scale)
    drawTour(map, canvas, mapID, api, art, w, h, scale)
    local path = walk and walk.visible and walk or nil
    local nextIndex = path and path.nextIndex
    local head = path and path.head
    local isManual = manual ~= nil
    if path == drawnRoute and nextIndex == drawnIndex and (not head or (drawnX == head.x and drawnY == head.y and drawnZ == head.z))
        and mapID == drawnMap and w == drawnWidth and h == drawnHeight
        and api == drawnAPI and art == drawnArt and drawnManual == isManual
        and scale == drawnScale then return end
    drawnRoute, drawnMap, drawnWidth, drawnHeight = path, mapID, w, h
    drawnIndex, drawnX, drawnY = nextIndex, head and head.x, head and head.y
    drawnZ = head and head.z
    drawnAPI, drawnArt, drawnManual, drawnScale = api, art, isManual, scale
    if not path or w <= 0 or h <= 0 then clearMap(); return end

    local b
    if not api then
        b = mapBounds(mapID)
        if not b then
            drawnMap = nil -- The map art can appear before its bounds are available.
            clearMap()
            return
        end
    end
    if not overlay then
        overlay = CreateFrame("Frame", nil, canvas)
        overlay:SetAllPoints(canvas)
        overlay:EnableMouse(false)
        painter = ns.NewRoutePainter(overlay, "TOPLEFT", ns.RouteStyle.map)
        endpoint = ns.NewRouteMarker(overlay, ns.RouteStyle.map.ring)
    end
    -- On OpenMap neighbouring zones extend beyond the host canvas. Its scroll frame clips the view.
    overlay:SetClipsChildren(not api)
    overlay:SetFrameLevel(mapLevel(map, canvas, art))

    local points = path.points
    local bMap, nwX, nwY, invDx, invDy
    if b then bMap, nwX, nwY, invDx, invDy = b.map, b.nwX, b.nwY, b.invDx, b.invDy end
    local prevU, prevV, prevMap = nil, nil, nil
    painter:begin(scale)
    local first = nextIndex - (path.join and 2 or 1)
    for i = first, #points do
        local point = i == first and head or (i < nextIndex and path.join or points[i])
        local u, v
        if api then
            u, v = api.CanvasFromWorldPos(point.map, point.x, point.y)
        elseif point.map == bMap then
            -- UnitPosition x increases northward and y westward. Canvas u is horizontal.
            u, v = (point.y - nwY) * invDy, (point.x - nwX) * invDx
        end
        if prevU and u and v and prevMap == point.map and (prevU ~= u or prevV ~= v)
            and (api or ((prevU >= 0 or u >= 0) and (prevU <= 1 or u <= 1)
                and (prevV >= 0 or v >= 0) and (prevV <= 1 or v <= 1))) then
            painter:segment(prevU * w, -prevV * h, u * w, -v * h)
        end
        prevU, prevV, prevMap = u, v, point.map
    end
    painter:finish()
    if prevU and prevV and (api or (fraction(prevU) and fraction(prevV))) then
        endpoint:place(overlay, "TOPLEFT", prevU * w, -prevV * h, isManual, scale)
    else endpoint:hide() end
end

local nav, db, current, following, emptyMessage
local readyPoints, questList
local listAge = 0
local walkTarget, activeKey, travelText, routeError, lastAttempt
-- The creature's other spawn the walk leads to, when none reached the step's
-- own (navigation.lua); walkTarget stays the step's point.
local spawnReached
-- After exhausting the group, rotate through its spots on movement. Index
-- zero is the original point. A new leg always gets the full search.
local retrySpawn
local dirty, planAge, travelAge, drawAge = true, 0, 0, 0
local retry = false
-- "Hand in all completed quests": the route holds only the ready hand-ins.
-- Not saved. Ends by itself once nothing is left to hand in (turninsEmpty:
-- plans in a row without one, as the log can read empty for a moment).
local turnins, turninsEmpty = false, 0
local searching, replacingDeviation, offPathAge = false, false, 0
-- Public API: another addon showing the arrow (never saved), last step announced, arrival announced.
local arrowHost, announcedStep, arrivedStep
local cachedPos, routeUpdated = nil, false

local L = ns.L
local function notice(message) print("|cffffce75EZpex|r — " .. message) end
local function squared(a, b)
    if not a or not b or a.map ~= b.map then return huge end
    local dx, dy = a.x - b.x, a.y - b.y
    return dx * dx + dy * dy
end
local function samePoint(a, b)
    return a == b or (a and b and a.map == b.map and a.x == b.x and a.y == b.y and a.z == b.z)
end
local failures = {
    ["different-map"] = L.ERR_DIFFERENT_MAP,
    ["no-position"] = L.ERR_NO_POSITION,
    ["nodata"] = L.ERR_NODATA,
    ["outside"] = L.ERR_OUTSIDE,
    ["offmesh"] = L.ERR_OFFMESH,
    ["unreachable"] = L.ERR_UNREACHABLE,
}
local function updateTracker()
    local text = routeError or travelText or (not manual and current and current.detail)
    local nextTitle = not manual and following and following.title or nil
    if manual and current then nextTitle = current.title end
    local step = not manual and current or nil
    ns.UpdateTracker({
        quests = questList, focus = db and db.focusQuest, acceptOrder = db and db.acceptOrder,
        currentQuest = step and step.questID,
        -- Skipped quests: marked in the list; the step's skip button; resume when all are skipped.
        skipped = db and db.skippedQuests, canSkip = step and step.questID ~= nil or nil,
        allSkipped = not manual and not current and emptyMessage == L.ALL_SKIPPED or nil,
        mode = manual and L.MODE_GPS or turnins and L.MODE_TURNINS or nil,
        title = manual and (manual.label or L.GO_MARKED) or (current and current.title) or emptyMessage or L.NO_QUEST_LOG,
        detail = text, nextTitle = nextTitle, note = step and step.note or nil,
        -- Questie-style lines: the quest with its level, then the step under it.
        quest = step and step.quest, level = step and step.level, questID = step and step.questID,
        complete = step and step.kind == "turnin" or nil, have = step and step.have, need = step and step.need,
        travel = routeError or travelText,
    })
end

local refreshTravel
local function onRoute(points, reason, _, target)
    routeUpdated = true
    local returnedToPath = replacingDeviation and walk and walk.visible and not walk.offPath
    searching, replacingDeviation, offPathAge = false, false, 0
    if returnedToPath or points or (reason ~= "unreachable" and reason ~= "offmesh") then
        retrySpawn = nil
    end
    if returnedToPath then return end
    local nextWalk = ns.NewWalkProgress(points)
    if ns.UseCrossing and ns.UseCrossing(walkTarget, nextWalk) then
        return refreshTravel(true)
    end
    spawnReached = points and target ~= nil and not manual and not samePoint(target, walkTarget) and target or nil
    route = points
    walk = nextWalk
    if walk then walk:update(playerWorldCoordinates()) end
    routeError = nil
    retry = false
    if not points and reason ~= "no-destination" then
        routeError = failures[reason] or L.ERR_UNREACHABLE
        retry = true
    elseif points and manual and manual.announce then
        manual.announce = nil
        notice(L.DETOUR)
    end
    updateTracker()
    drawMap()
end

local function leftPath(pos)
    -- After leaving a previously valid path, allow a new search even if the
    -- player backtracked to its original start. Do not loop on an unusable result.
    return not searching and walk and walk.visible and walk.offPath and offPathAge >= 0.75
        and pos and (walk.wasOnPath or squared(lastAttempt, pos) > 36)
end

-- A fresh plan can hold new point tables. Move the last reachable spot to
-- the front by coordinates, without losing the original or editing the plan.
local function preferSpawn(leg, spares, preferred)
    for i, point in ipairs(spares) do
        if samePoint(point, preferred) then
            local rest = {leg}
            for j, other in ipairs(spares) do
                if j ~= i then rest[#rest + 1] = other end
            end
            return point, rest
        end
    end
    return leg, spares
end

refreshTravel = function(force, pos)
    travelAge = 0
    if pos == nil then pos = playerPosition() end
    local goal = manual or (current and current.point)
    local key = manual and "manual" or (current and current.key)
    local leg, instruction
    if goal and pos then leg, instruction = ns.TravelLeg(pos, goal, db.hearth, db.travel) end
    travelText = instruction
    if goal and not pos then travelText = L.ERR_NO_POSITION end
    if goal and not pos and key == activeKey then updateTracker(); return end
    local changed = key ~= activeKey or not samePoint(leg, walkTarget)
        or (leg and pos and lastAttempt and lastAttempt.map ~= pos.map)
    local deviated = leftPath(pos)
    local retryDue = retry and pos and leg and squared(lastAttempt, pos) > 144
    routeUpdated = false
    if changed or (not searching and (force or deviated or retryDue)) then
        if changed then route, walk, spawnReached = nil, nil, nil end
        activeKey, walkTarget, lastAttempt = key, leg, pos
        searching, replacingDeviation, offPathAge = true, not changed and deviated, 0
        routeError, retry = nil, false
        cachedPos = pos
        -- A turn-in or someone to talk to: an NPC, maybe inside a house.
        local npc = not manual and leg ~= nil and leg == goal and current and current.npc == true
        -- A creature: its other spawns, if none walks to this one.
        local spares = not manual and not npc and leg ~= nil and leg == goal and current and current.alternates or nil
        local questLeg = not manual and leg or nil
        local single = not changed and not force and retryDue and retrySpawn ~= nil and spares ~= nil
        if single then
            local index = retrySpawn % (#spares + 1)
            questLeg, spares, retrySpawn = spares[index] or leg, nil, index + 1
        else
            retrySpawn = spares and 0 or nil
            if spawnReached and spares then
                questLeg, spares = preferSpawn(leg, spares, spawnReached)
            end
            if questLeg == leg then spawnReached = nil end
        end
        nav:setTargets(questLeg, manual and leg or nil, npc, spares, single)
        cachedPos = nil
    end
    if not routeUpdated then
        updateTracker()
        drawMap()
    end
end

-- For /ezpex diag: when the plan was last computed and the recent events.
local plannedAt, recentEvents = nil, {}
-- The tracker lists every quest of the log (journal.lua QuestLogList). A
-- quest focused from the tracker leaves the log: the route takes them all again.
local function refreshList(pos)
    listAge = 0
    questList = ns.QuestLogList and ns.QuestLogList(pos) or nil
    -- Per-quest marks of quests no longer held go (never on an empty read).
    if questList and #questList > 0 then
        local held = {}
        for i = 1, #questList do held[questList[i].id] = true end
        for _, key in ipairs({"acceptOrder", "hiddenIcons", "collapsedQuests", "skippedQuests"}) do
            if type(db[key]) == "table" then
                for id in pairs(db[key]) do if not held[id] then db[key][id] = nil end end
            end
        end
    end
    if db.focusQuest and questList then
        local held = false
        for i = 1, #questList do if questList[i].id == db.focusQuest then held = true end end
        if not held then db.focusQuest = nil end
    end
end
local function setTurnIns(enabled)
    turnins, turninsEmpty = enabled, 0
    if not enabled and tour then tour:set({}) end
    if ns.RefreshMapButtons then ns.RefreshMapButtons() end
end
local function refreshTour(steps)
    if not ns.NewTour then return end
    tour = tour or ns.NewTour(ns.Path, function()
        return {profile = read(UnitFactionGroup, "player")}
    end, function() tourChanged = true end, ns.PlanPieces and function(a, b) return ns.PlanPieces(a, b, db.travel) end)
    local stops = {}
    for _, step in ipairs(steps) do if step.point then stops[#stops + 1] = step.point end end
    tour:set(stops)
end
local function refreshPlan(force, pos)
    if not db then return end
    dirty, planAge = false, 0
    plannedAt = read(GetTime)
    if pos == nil then pos = playerPosition() end
    refreshList(pos)
    local steps, message
    steps, message, readyPoints = ns.JournalPlan(pos, db.gap, db.gapBelow, db.focusQuest, db.allQuests, db.skippedQuests, turnins)
    if turnins then
        turninsEmpty = steps and steps[1] and 0 or turninsEmpty + 1
        if turninsEmpty >= 4 then
            setTurnIns(false)
            notice(L.TURNINS_DONE)
            return refreshPlan(true, pos)
        end
        if turninsEmpty > 0 then dirty = true end -- look again shortly
    end
    current, following, emptyMessage = steps and steps[1], steps and steps[2], message
    refreshTravel(force, pos)
    if turnins then refreshTour(steps or {}) end -- after the live walk, which searches first
    if db.mobIcons and ns.SetQuestTargets then ns.SetQuestTargets(ns.QuestTargets(db.hiddenIcons)) end
    updateTracker()
    if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Map button and /ezpex rendus: a tour of every quest ready to hand in,
-- instead of the usual route. A second click goes back to it.
function ns.TurnInsActive() return turnins end
function ns.CountTurnIns()
    if not db then return 0 end
    return #ns.JournalPlan(playerPosition(), db.gap, db.gapBelow, nil, true, db.skippedQuests, true)
end
function ns.ToggleTurnIns()
    if not db then return end
    if turnins and not manual then
        setTurnIns(false)
        return refreshPlan(true)
    end
    local count = ns.CountTurnIns()
    if count == 0 then return notice(L.TURNINS_NONE) end
    manual, db.focusQuest = nil, nil
    setTurnIns(true)
    notice(L.TURNINS_ON:format(count))
    refreshPlan(true)
end

-- Tracker menu: guide to one quest only, or to all again (id nil or the same).
function ns.FocusQuest(id)
    db.focusQuest = (id and id ~= db.focusQuest) and id or nil
    if db.focusQuest and turnins then setTurnIns(false) end
    -- Guiding to a skipped quest takes it back.
    if db.focusQuest and type(db.skippedQuests) == "table" then db.skippedQuests[db.focusQuest] = nil end
    refreshPlan(true)
end
-- Skip a quest (the current step's when id is nil): the route leaves it out,
-- objectives and hand-in, until it is resumed or leaves the log.
function ns.SkipQuest(id)
    if not db then return end
    local step = not manual and current or nil
    id = id or (step and step.questID)
    if type(id) ~= "number" then return notice(L.NOTHING_TO_SKIP) end
    local title = step and step.questID == id and step.quest or nil
    if not title then
        for _, q in ipairs(questList or {}) do if q.id == id then title = q.title end end
    end
    db.skippedQuests = type(db.skippedQuests) == "table" and db.skippedQuests or {}
    db.skippedQuests[id] = true
    if db.focusQuest == id then db.focusQuest = nil end
    notice(L.SKIPPED:format(title or L.QUEST_N:format(id)))
    refreshPlan(true)
end
function ns.UnskipQuest(id)
    if not db or type(db.skippedQuests) ~= "table" or not db.skippedQuests[id] then return end
    db.skippedQuests[id] = nil
    refreshPlan(true)
end
function ns.IsQuestSkipped(id)
    return db ~= nil and type(db.skippedQuests) == "table" and db.skippedQuests[id] == true
end
function ns.RefreshQuestList()
    if db then refreshPlan(false) end
end
-- Tracker menu: show or hide one quest's icons above the creatures.
function ns.ToggleQuestIcons(id)
    db.hiddenIcons = type(db.hiddenIcons) == "table" and db.hiddenIcons or {}
    db.hiddenIcons[id] = not db.hiddenIcons[id] or nil
    if db.mobIcons and ns.SetQuestTargets then ns.SetQuestTargets(ns.QuestTargets(db.hiddenIcons)) end
end

function ns.Options() return db end
function ns.ChangeGap(delta)
    db.gap = max(0, min(60, db.gap + delta))
    refreshPlan(false)
end
-- Levels allowed under the character: 0 to GAP_BELOW_MAX, then no limit
-- (false). Off by default, so low quests keep counting until it is set.
local GAP_BELOW_MAX = 15
ns.GAP_BELOW_MAX = GAP_BELOW_MAX
function ns.ChangeGapBelow(delta)
    local below = db.gapBelow
    if not below then
        if delta >= 0 then return end
        below = GAP_BELOW_MAX + 1
    end
    below = max(0, below + delta)
    db.gapBelow = below <= GAP_BELOW_MAX and below or false
    refreshPlan(false)
end
function ns.SetHearth(enabled)
    db.hearth = enabled
    refreshTravel(true)
    if ns.RefreshOptions then ns.RefreshOptions() end
end
-- Untracked quests count too (the client caps the tracked ones).
function ns.SetAllQuests(enabled)
    db.allQuests = enabled
    refreshPlan(false)
    if ns.RefreshOptions then ns.RefreshOptions() end
end
function ns.SetArrow(enabled)
    db.arrow = enabled
    if ns.RefreshOptions then ns.RefreshOptions() end
end
-- Quest icons above the creatures to defeat or loot (nameplates.lua).
function ns.SetMobIcons(enabled)
    db.mobIcons = enabled
    if ns.EnableNameplateIcons then
        if enabled then ns.SetQuestTargets(ns.QuestTargets(db.hiddenIcons)) end
        ns.EnableNameplateIcons(db)
    end
    if ns.RefreshOptions then ns.RefreshOptions() end
end
-- Nameplates on every enemy, not only the target, so every icon shows.
function ns.SetAlwaysPlates(enabled)
    db.alwaysPlates = enabled
    if ns.EnableNameplateIcons then ns.EnableNameplateIcons(db) end
    if ns.RefreshOptions then ns.RefreshOptions() end
end
function ns.ChangeRouteTheme(delta)
    local themes = ns.RouteStyle.themes
    local i = (ns.RouteStyle.current.index - 1 + delta) % #themes + 1
    db.theme = ns.SetRouteTheme(themes[i].key)
    drawnRoute = nil
    if ns.ResetMinimapRoute then ns.ResetMinimapRoute() end
    drawMap()
    if ns.RefreshOptions then ns.RefreshOptions() end
end
function ns.ResumeQuests()
    if not manual then return end
    manual = nil
    refreshPlan(true)
end
-- "Resume quests" (button, /ezpex reprendre): leave the GPS detour, then the
-- hand-in tour, otherwise take back every skipped quest.
function ns.ResumeAll()
    if manual then return ns.ResumeQuests() end
    if turnins then return ns.ToggleTurnIns() end
    if db and type(db.skippedQuests) == "table" and next(db.skippedQuests) then
        db.skippedQuests = nil
        notice(L.UNSKIPPED_ALL)
        refreshPlan(true)
    end
end

local function onMapClick(canvas, button)
    if button ~= "LeftButton" or not IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown() then return false end
    local activeChat = ChatFrameUtil and ChatFrameUtil.GetActiveWindow or ChatEdit_GetActiveWindow
    if activeChat and activeChat() then return false end

    local goal
    local api = stitchedMap()
    if api then
        local u, v = api.CursorPosition()
        local mapID = u and v and api.MapAt(u, v)
        if mapID then goal = mapPoint(mapID, api.MapFromWorld(mapID, u, v)) end
    else
        goal = mapPoint(canvas:GetMapID(), canvas:GetNormalizedCursorPosition())
    end
    if not goal then return false end
    manual = goal
    manual.announce = true
    refreshTravel(true)
    return true
end

-- /ezpex munitions [flèches|balles]: guide to the nearest vendor of the
-- ammunition the ranged weapon fires (either kind without bow, crossbow or gun).
local BOWS, GUNS, CROSSBOWS, RANGED_SLOT = 2, 3, 18, 18
local ARROWS, BULLETS, EITHER = 1, 2, 3 -- as ns.NearestAmmoVendor reads them
local AMMO_WORDS = {fleches = ARROWS, ["flèches"] = ARROWS, arrows = ARROWS, balles = BULLETS, bullets = BULLETS}
local function weaponAmmo()
    local id = read(GetInventoryItemID, "player", INVSLOT_RANGED or RANGED_SLOT)
    local info = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if not id or not info then return EITHER end
    local ok, _, _, _, _, _, classID, subclassID = pcall(info, id)
    if not ok or public(classID) ~= 2 then return EITHER end
    subclassID = public(subclassID)
    if subclassID == BOWS or subclassID == CROSSBOWS then return ARROWS end
    if subclassID == GUNS then return BULLETS end
    return EITHER
end
ns.WeaponAmmo = weaponAmmo
local AMMO_TITLES = {[ARROWS] = L.BUY_ARROWS, [BULLETS] = L.BUY_BULLETS, [EITHER] = L.BUY_AMMO}
local function playerSide()
    local faction = read(UnitFactionGroup, "player")
    return faction == "Alliance" and "A" or faction == "Horde" and "H" or nil
end

-- A service place found for a command: one chat line (title, zone with the map
-- coordinates players type, straight-line distance), then the GPS goal.
local function guideToService(place, title, distance)
    place.label = title:format(place.name)
    local info = place.uiMapID and read(C_Map.GetMapInfo, place.uiMapID)
    local where = info and public(info.name)
    if where and C_Map.GetMapPosFromWorldPos and CreateVector2D then
        local _, mapPos = read(C_Map.GetMapPosFromWorldPos, place.map, CreateVector2D(place.x, place.y), place.uiMapID)
        local u, v
        if mapPos then u, v = read(mapPos.GetXY, mapPos) end
        if fraction(u) and fraction(v) then where = ("%s %.1f, %.1f"):format(where, u * 100, v * 100) end
    end
    notice(("%s · %s%s"):format(place.label, where and where .. " · " or "", L.STRAIGHT:format(ns.FormatDistance(distance))))
    manual = place
    manual.announce = true
    refreshTravel(true)
end

function ns.GoToAmmoVendor(word)
    local kinds = AMMO_WORDS[word or ""] or weaponAmmo()
    local pos = playerPosition()
    if not pos then notice(L.ERR_NO_POSITION) return end
    local vendor, distance = ns.NearestAmmoVendor(pos, kinds, playerSide())
    if not vendor then notice(L.AMMO_NONE) return end
    guideToService(vendor, AMMO_TITLES[kinds], distance)
end

-- /ezpex classe: the nearest trainer of the character's class.
function ns.GoToClassTrainer()
    local pos = playerPosition()
    if not pos then notice(L.ERR_NO_POSITION) return end
    local _, class = read(UnitClass, "player")
    local trainer, distance = ns.NearestClassTrainer(pos, class, playerSide(), read(UnitLevel, "player"))
    if not trainer then notice(L.TRAINER_NONE) return end
    guideToService(trainer, L.TRAIN_WITH, distance)
end

-- /ezpex familiers: the nearest pet trainer, for hunters.
function ns.GoToPetTrainer()
    local pos = playerPosition()
    if not pos then notice(L.ERR_NO_POSITION) return end
    local trainer, distance = ns.NearestPetTrainer(pos, playerSide())
    if not trainer then notice(L.PET_NONE) return end
    guideToService(trainer, L.PET_WITH, distance)
end

local hooked
local function attachMap()
    local map = WorldMapFrame
    if not hooked and map and map.AddCanvasClickHandler and map.GetNormalizedCursorPosition then
        -- Shortest Path Forever uses 1001 for the same gesture.
        map:AddCanvasClickHandler(onMapClick, 1002)
        -- Redrawn at each zoom step rather than at the next tick, so the route never lags the map.
        if hooksecurefunc and map.OnCanvasScaleChanged then hooksecurefunc(map, "OnCanvasScaleChanged", drawMap) end
        if ns.InitMapButtons then ns.InitMapButtons() end
        hooked = true
    end
end

local driver = CreateFrame("Frame")
local journalEvents = {
    "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
    "QUEST_WATCH_UPDATE", "QUEST_WATCH_LIST_CHANGED", "PLAYER_LEVEL_UP", "BAG_UPDATE_DELAYED", "ZONE_CHANGED_NEW_AREA",
    "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_REGEN_ENABLED",
}
local travelEvents = {"TAXIMAP_OPENED", "HEARTHSTONE_BOUND", "PLAYER_BIND_CHANGED",
    "PLAYER_CONTROL_GAINED", "PLAYER_CONTROL_LOST"}
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:RegisterEvent("ADDON_LOADED")
for _, event in ipairs(journalEvents) do pcall(driver.RegisterEvent, driver, event) end
for _, event in ipairs(travelEvents) do pcall(driver.RegisterEvent, driver, event) end
driver:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if nav and (...) == "Blizzard_WorldMap" then attachMap() end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        EZpexCharacter = type(EZpexCharacter) == "table" and EZpexCharacter or {}
        db = EZpexCharacter
        if ns.InitGathering then ns.InitGathering(db, drawMap) end
        db.mode, db.guide = nil, nil -- the Guide mode was removed on 04.12.2026
        db.gap = max(0, min(60, tonumber(db.gap) or 2))
        local below = tonumber(db.gapBelow)
        db.gapBelow = below and max(0, min(GAP_BELOW_MAX, math.floor(below))) or false
        db.hearth = db.hearth == true
        db.allQuests = db.allQuests == true
        db.arrow = db.arrow == true
        if ns.ArrowScale then db.arrowScale = ns.ArrowScale(db.arrowScale) end
        if ns.ArrowTextMode then db.arrowText = ns.ArrowTextMode(db.arrowText) end
        if type(db.skippedQuests) ~= "table" then db.skippedQuests = nil end
        db.mobIcons = db.mobIcons ~= false
        db.alwaysPlates = db.alwaysPlates ~= false
        if type(db.plateShowAllBefore) ~= "string" then db.plateShowAllBefore = nil end
        if ns.EnableNameplateIcons then ns.EnableNameplateIcons(db) end
        db.travel = type(db.travel) == "table" and db.travel or {}
        if ns.SetRouteTheme then db.theme = ns.SetRouteTheme(db.theme) end
        if not nav then
            nav = ns.NewNavigation(ns.Path, function() return cachedPos or playerPosition() end, onRoute, function()
                return {profile = read(UnitFactionGroup, "player")}
            end, function()
                if floorFollower then floorFollower:forget() end
                cachedPos = nil
            end)
        end
        ns.InitMinimapButton()
        attachMap()
    end
    if not nav then return end
    table.insert(recentEvents, 1, {event = event, time = read(GetTime)})
    recentEvents[13] = nil
    if ns.TravelEvent and (event == "HEARTHSTONE_BOUND" or event == "PLAYER_BIND_CHANGED" or event == "TAXIMAP_OPENED") then
        ns.TravelEvent(event, event == "HEARTHSTONE_BOUND" and playerPosition() or nil, db.travel, ...)
    end
    if event == "QUEST_ACCEPTED" then
        -- Classic passes (log index, quest ID), newer clients the quest ID alone.
        local a, b = ...
        local id = type(b) == "number" and b or nil
        if not id and type(a) == "number" then
            id = read(C_QuestLog and C_QuestLog.GetLogIndexForQuestID, a) and a
                or (read(C_QuestLog and C_QuestLog.GetInfo, a) or {}).questID
        end
        if type(id) == "number" then
            db.acceptOrder = type(db.acceptOrder) == "table" and db.acceptOrder or {}
            db.acceptOrder[id] = read(time) or 0
            if ns.TrackerStyle and ns.TrackerStyle().autoTrack and C_QuestLog and C_QuestLog.AddQuestWatch then
                pcall(C_QuestLog.AddQuestWatch, id)
            end
        end
    end
    if event == "PLAYER_ENTERING_WORLD" then refreshPlan(true)
    elseif event == "PLAYER_REGEN_ENABLED" and retry and not retrySpawn then
        refreshTravel(true)
    else dirty = true end
end)

driver:SetScript("OnUpdate", function(_, dt)
    if not nav then return end
    local x, y, z, map
    if walk or ns.gatheringLoop then x, y, z, map = playerWorldCoordinates() end
    if walk then walk:update(x, y, z, map) end
    if walk and walk.visible and walk.offPath then offPathAge = offPathAge + dt else offPathAge = 0 end
    ns.UpdateMinimap(walk, manual ~= nil, ns.gatheringLoop, x, y, map)
    if ns.UpdateArrow then
        ns.UpdateArrow(db.arrow and not arrowHost and walk or nil, manual and (manual.label or L.MARKED) or (current and current.title), dt)
    end
    planAge, travelAge, drawAge = planAge + dt, travelAge + dt, drawAge + dt
    listAge = listAge + dt
    if listAge >= 5 and ns.TrackerUsesProximity and ns.TrackerUsesProximity() then
        refreshList(playerPosition())
        updateTracker()
    end
    if drawAge < 0.25 then return end
    drawAge = 0
    if ns.AnnounceGuide then ns.AnnounceGuide() end
    local pos = playerPosition()
    if manual and squared(manual, pos) <= 64 then
        local lastPoint = route and route[#route]
        if not lastPoint or not pos.z or not lastPoint.z or abs(pos.z - lastPoint.z) <= 8 then
            ns.ResumeQuests()
            pos = nil
        end
    end
    if dirty and planAge >= 0.45 then
        refreshPlan(false, pos)
    elseif travelAge >= 3 or leftPath(pos) then
        if readyPoints and #readyPoints > 0 and not manual and current and not current.localTurnIn
            and ns.HasNearbyTurnIn(pos, readyPoints) then
            refreshPlan(false, pos)
        elseif manual or current then
            refreshTravel(false, pos)
        else
            travelAge = 0
        end
    end
    drawMap()
end)

SLASH_EZPEX1 = "/ezpex"
SLASH_EZPEX2 = "/eznav"
local function command(input)
    if not db then return end
    local cmd = (input or ""):lower():match("^%s*(.-)%s*$")
    local verb, rest = cmd:match("^(%S*)%s*(.-)$")
    -- French and English words work on every client.
    if cmd == "reprendre" or cmd == "resume" then ns.ResumeAll()
    elseif cmd == "rendus" or cmd == "rendu" or cmd == "rendre" or cmd == "turnins" or cmd == "turnin" then ns.ToggleTurnIns()
    elseif cmd == "passer" or cmd == "skip" then ns.SkipQuest()
    elseif cmd == "fleche" or cmd == "flèche" or cmd == "arrow" then ns.SetArrow(not db.arrow)
    elseif verb == "farm" or verb == "recolte" or verb == "récolte" then
        local aliases = {court = "short", courte = "short", longue = "long", stop = "off"}
        local label = ns.SelectGathering(aliases[rest] or rest)
        notice(label and (L.FARM_TITLE .. " · " .. label) or "/ezpex farm [short | long | off]")
    elseif verb == "munitions" or verb == "ammo" then ns.GoToAmmoVendor(rest)
    elseif cmd == "classe" or cmd == "class" or cmd == "maitre" or cmd == "maître" or cmd == "trainer" then
        ns.GoToClassTrainer()
    elseif cmd == "familiers" or cmd == "familier" or cmd == "pet" or cmd == "pets" or cmd == "dresseur" then
        ns.GoToPetTrainer()
    elseif cmd == "suivi" or cmd == "tracker" then
        if ns.ToggleTrackerOptions then ns.ToggleTrackerOptions() end
    elseif cmd == "diag" then
        -- Keep the step shown on screen before recomputing: a stale plan only
        -- shows as a difference between the two.
        local now = read(GetTime)
        local shown = current and {title = current.title, quest = current.questID, kind = current.kind,
            ready = current.readyToTurnIn} or nil
        db.diag = ns.JournalDiagnostics(playerPosition(), db.gap, db.gapBelow, db.allQuests, db.skippedQuests)
        db.diag.shown, db.diag.manual = shown, manual ~= nil
        db.diag.planAge = plannedAt and now and now - plannedAt
        db.diag.events = {}
        for i, e in ipairs(recentEvents) do db.diag.events[i] = {event = e.event, ago = now and e.time and now - e.time} end
        notice(L.DIAG:format(#db.diag.quests))
    else ns.ToggleOptions() end
end
SlashCmdList.EZPEX = command

-- Public read-only API for other addons (Dropamine shows the arrow in its own
-- widget). Coordinates and distances are world units, as UnitPosition returns.
local function trigger(event, ...)
    local registry = EventRegistry
    if type(registry) == "table" and registry.TriggerEvent then pcall(registry.TriggerEvent, registry, event, ...) end
end

local function guide()
    if not db then return end
    local step = manual or current
    if not step then return end
    local state = {
        mode = manual and "manual" or "quest",
        label = manual and (manual.label or L.MARKED) or current.title,
        detail = routeError or travelText or (not manual and current.detail) or nil,
        nextTitle = manual and (current and current.title) or (following and following.title) or nil,
        searching = searching,
        offPath = false, arrived = false,
    }
    -- Final destination of the step, so a reader can also point straight at it.
    local dest = manual or spawnReached or current.point
    if dest then state.destMap, state.destX, state.destY = dest.map, dest.x, dest.y end
    local path = walk and walk.visible and walk.head and walk.head.x and walk or nil
    if path and ns.ArrowScan then
        local head = path.head
        local aimX, aimY, remaining = ns.ArrowScan(path)
        state.map, state.headX, state.headY = head.map, head.x, head.y
        state.remaining, state.offPath = remaining, path.offPath == true
        -- At the end of the route there is nothing left to aim at.
        if aimX ~= head.x or aimY ~= head.y then state.aimX, state.aimY = aimX, aimY end
        -- A travel leg (flight master, boat) only ends the walk, not the step.
        state.arrived = not travelText and remaining < (ns.ARROW_ARRIVED or 4)
    end
    return state
end

-- Announce step changes and arrivals four times per second without allocating
-- a guide table on ticks where nothing changed.
function ns.AnnounceGuide()
    local key = manual or (current and current.key) or nil
    if key ~= announcedStep then
        announcedStep, arrivedStep = key, nil
        local label = key and (manual and (manual.label or L.MARKED) or current.title) or nil
        local mode = key and (manual and "manual" or "quest") or nil
        trigger("EZpex.StepChanged", label, mode)
    end
    if key and key ~= arrivedStep and not travelText then
        local path = walk and walk.visible and walk.head and walk.head.x and walk or nil
        if path and ns.ArrowScan then
            local limit = ns.ARROW_ARRIVED or 4
            local points = path.points
            local lastPt = points and points[#points]
            if not lastPt or lastPt.map ~= path.head.map or squared(path.head, lastPt) < limit * limit then
                local _, _, remaining = ns.ArrowScan(path)
                if remaining < limit then
                    arrivedStep = key
                    trigger("EZpex.Arrived", manual and (manual.label or L.MARKED) or current.title, manual and "manual" or "quest")
                end
            end
        end
    end
end

EZpexAPI = {
    version = 1,
    -- Guide(): nil without a destination, otherwise a new table:
    -- mode ("quest" or "manual"), label, detail, nextTitle, searching, offPath, arrived,
    -- destMap, destX, destY (the step's final destination, also during a flight
    -- or a boat; nil when the step has no position),
    -- and while a walking route exists: map, headX, headY, remaining, aimX, aimY
    -- (aim point 40 yards further along the route; nil at its very end).
    -- Works whether or not EZpex shows its own arrow.
    Guide = function()
        local ok, state = pcall(guide)
        if ok then return state end
    end,
    -- SetArrowHost("Name") hides the EZpex arrow while another addon shows it;
    -- SetArrowHost(nil) gives it back. Not saved: call it again after each reload.
    SetArrowHost = function(name)
        arrowHost = type(name) == "string" and name ~= "" and name or nil
    end,
    GetArrowHost = function() return arrowHost end,
    -- EZpex colours for an arrow facing the route (ahead) or turned away (behind).
    colors = {},
}
for key, rgb in pairs(ns.ArrowColors or {}) do EZpexAPI.colors[key] = {rgb[1], rgb[2], rgb[3]} end
