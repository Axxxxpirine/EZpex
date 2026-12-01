-- Player state and leg progression for Polestar's private, packaged journey planner.
local _, ns = ...
local function public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end
local function read(fn, ...)
    if not fn then return end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return public(a), public(b), public(c) end
end

local function areaName(id)
    return id and read(C_Map and C_Map.GetAreaInfo, id)
end
local function mapName(id)
    local info = id and read(C_Map and C_Map.GetMapInfo, id)
    return info and public(info.name)
end
local activeSaved
local planner = {
    Nav = ns.Nav or {},
    L = setmetatable({}, {__index = function(_, key) return key end}),
    Names = {
        Area = areaName,
        Taxi = function(id)
            return activeSaved and activeSaved.taxiNames and activeSaved.taxiNames[id]
        end,
    },
    Compat = {
        GetMapName = mapName,
        GetPlayerInfo = function()
            local _, class = read(UnitClass, "player")
            local _, race = read(UnitRace, "player")
            return { class = class, race = race }
        end,
    },
}
ns.JourneyPlanner = planner
-- The embedded walker consults Nav.travel.CuratedEnd when departing from a deck.
ns.Nav = planner.Nav
planner.Nav.danger = {
    ZoneAt = function(map, x, y)
        local path = ns.Path
        if path and path.ZoneAt and path.Resident and path.Resident(map) then return path.ZoneAt(map, x, y) end
    end,
}

local function position(value)
    return value and type(value.map) == "number" and type(value.x) == "number" and type(value.y) == "number"
end
local function same(a, b)
    return a and b and a.map == b.map and a.x == b.x and a.y == b.y and a.z == b.z
end
local function world(p)
    return { map = p.c, x = p.wx, y = p.wy, z = p.z, uiMapID = p.map }
end
local function distance(a, b)
    if not a or not b or a.map ~= b.map then return math.huge end
    return math.sqrt((a.x - b.x)^2 + (a.y - b.y)^2)
end
local function close(a, b, radius, height)
    return distance(a, b) <= radius and (not height or not a.z or not b.z or math.abs(a.z - b.z) <= height)
end
local function itemCount(id)
    return read((C_Item and C_Item.GetItemCount) or GetItemCount, id, false) or 0
end
local stone = 6948
local function hearthReady()
    if read(UnitAffectingCombat, "player") or itemCount(stone) < 1 then return false end
    local usable = (C_Item and C_Item.IsUsableItem) or IsUsableItem
    if usable and not read(usable, stone) then return false end
    local fn = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
    local start, duration, enabled = read(fn, stone)
    if type(start) == "table" then
        local info = start
        start, duration, enabled = public(info.startTime), public(info.duration), public(info.isEnabled)
    end
    if type(start) ~= "number" or type(duration) ~= "number" or (enabled ~= true and enabled ~= 1) then return false end
    return (start == 0 and duration == 0) or (start > 0 and duration >= 0 and start + duration <= GetTime())
end

local lastLookup, lastOwner
local function boundInn(saved)
    local name = read(GetBindLocation)
    if type(name) ~= "string" or name == "" then return end
    local point = saved.bindPoints and saved.bindPoints[name]
    if position(point) then return point, name end
    -- Probe the localized names at most once per ten seconds when the client
    -- has not yet loaded one, e.g. immediately after entering the world.
    local now = GetTime()
    if lastOwner == saved and lastLookup and lastLookup.name == name and now < lastLookup.retry then return end
    lastOwner, lastLookup = saved, { name = name, retry = now + 10 }
    local found
    for _, candidate in ipairs(planner.Nav.GetTravelData().inns) do
        local matches = areaName(candidate.area) == name
        for _, alias in ipairs(candidate.names) do
            if alias:lower() == name:lower() then matches = true end
        end
        if matches then
            if found then return end -- A shared city name needs an observed binding.
            found = candidate
        end
    end
    if found then
        saved.bindPoints = saved.bindPoints or {}
        point = world(found)
        saved.bindPoints[name] = point
        return point, name
    end
end

local cached
function ns.TravelEvent(event, player, saved)
    if type(saved) ~= "table" then return end
    if event == "HEARTHSTONE_BOUND" then
        local name = read(GetBindLocation)
        if type(name) == "string" and name ~= "" then
            saved.bindPoints = saved.bindPoints or {}
            saved.bindPoints[name] = position(player) and { map = player.map, x = player.x, y = player.y,
                z = player.z, uiMapID = player.uiMapID or read(C_Map and C_Map.GetBestMapForUnit, "player") } or nil
        end
        cached, lastLookup = nil, nil
    elseif event == "TAXIMAP_OPENED" then
        local map = read(GetTaxiMapID)
        local list = map and read(C_TaxiMap and C_TaxiMap.GetAllTaxiNodes, map)
        if type(list) ~= "table" then return end
        local states = Enum and Enum.FlightPathState
        local known, names = saved.taxi or {}, saved.taxiNames or {}
        for _, info in ipairs(list) do
            local id, state = public(info.nodeID), public(info.state)
            if type(id) == "number" and planner.Nav.GetTaxiNode(id) then
                if state == (states and states.Current or 0) or state == (states and states.Reachable or 1) then
                    known[id] = true
                    local name = public(info.name)
                    if type(name) == "string" and name ~= "" then names[id] = name end
                end
            end
        end
        saved.taxi, saved.taxiNames = known, names
        cached = nil
    end
end

local function plan(player, target, saved, inn, name, dead, speed)
    local faction = read(UnitFactionGroup, "player")
    local data = planner.Nav.GetTravelData()
    local unknown = {}
    for _, node in ipairs(data.taxi) do
        if not (saved.taxi and saved.taxi[node.id]) then unknown[node.id] = true end
    end
    local items = {}
    for _, portal in ipairs(data.portals) do
        if portal.item and itemCount(portal.item) > 0 then items[portal.item] = true end
    end
    return planner.Nav.PlanRoute({
        c = player.map, wx = player.x, wy = player.y, z = player.z,
        map = player.uiMapID or read(C_Map and C_Map.GetBestMapForUnit, "player"),
        target = { c = target.map, wx = target.x, wy = target.y, z = target.z, map = target.uiMapID },
        faction = faction == "Alliance" and 1 or faction == "Horde" and 2 or 0,
        known = saved.taxi, skip = { taxi = unknown, transports = {}, spells = {} },
        speed = speed, walkOnly = dead, items = items,
        hearth = inn and { c = inn.map, wx = inn.x, wy = inn.y, z = inn.z, map = inn.uiMapID, name = name },
        hearthName = name,
    })
end

local rides = { boat = true, zeppelin = true, airship = true, tram = true }
local function step(player, target, journey, now, moving)
    local steps = journey.legs
    while steps and steps[journey.index] do
        local leg = steps[journey.index]
        local from, to = world(leg.from), world(leg.to)
        if leg.kind == "walk" then
            if player.map ~= to.map then return nil, nil, "replan" end
            if journey.index == #steps then return target, nil, "walk" end
            if not close(player, to, leg.radius or 10, 18) then
                local label = leg.label
                if leg.waypoint then
                    local place = mapName(to.uiMapID)
                    label = place and ("Suivre le passage vers " .. place) or "Suivre le passage indiqué"
                end
                local nextStep = steps[journey.index + 1]
                if nextStep and nextStep.kind ~= "walk" and not leg.waypoint then
                    label = (label or "Continuer") .. " · " .. nextStep.label
                end
                return to, label, "approach"
            end
        elseif leg.kind == "hearth" then
            if not close(player, to, 35, 20) then return nil, leg.label, "hearth" end
        else
            -- A near-vertical portal or lift requires the destination floor.
            local vertical = distance(from, to) < 30 and from.z and to.z and math.abs(from.z - to.z) > 12
            local arrived = close(player, to, rides[leg.kind] and 36 or 15, 12)
            if vertical and not player.z then arrived = false end
            if not arrived then
                local boardingDistance = distance(player, from)
                if rides[leg.kind] and journey.boarded then
                    if now - journey.boarded > 2 * (leg.seconds + 60) then return nil, nil, "replan" end
                    if boardingDistance > 70 then
                        if journey.underway or not moving or player.map ~= from.map then
                            journey.underway = true
                            return nil, leg.rideLabel or leg.label, "riding"
                        end
                        return nil, nil, "replan"
                    end
                elseif boardingDistance > 24 then
                    return nil, nil, "replan"
                end
                if rides[leg.kind] and not journey.boarded then journey.boarded = now end
                return nil, leg.label, leg.kind
            end
        end
        journey.index = journey.index + 1
        journey.boarded, journey.underway = nil, nil
    end
    if player.map == target.map then return target, nil, "walk" end
    return nil, "Aucune liaison connue vers cette destination.", "unreachable"
end

-- point, caption, state. An action (hearth, fly, boat, etc.) has no walking
-- point. Call periodically, including while standing still at a dock or inn.
function ns.TravelLeg(player, target, allowHearth, saved)
    if not position(target) then cached = nil return nil, nil, "no-destination" end
    if read(UnitOnTaxi, "player") then cached = nil return nil, "Vol en cours", "riding" end
    if not position(player) then return nil, "Position du personnage indisponible.", "no-position" end
    activeSaved = saved
    if close(player, target, 6, 8) then cached = nil return target, nil, "walk" end
    local now = GetTime()
    local dead = read(UnitIsDeadOrGhost, "player")
    local moving, run = read(GetUnitSpeed, "player")
    local speed = type(run) == "number" and math.max(4, math.min(run, 14)) or 7
    local inn, name
    if allowHearth and not dead and hearthReady() then inn, name = boundInn(saved) end
    local function renew()
        cached = { saved = saved, target = target, inn = inn, name = name, dead = dead, speed = speed,
            origin = player, since = now, index = 1, legs = plan(player, target, saved, inn, name, dead, speed) }
    end
    local changed = not cached or cached.saved ~= saved or not same(cached.target, target)
    if not changed then
        local jumped = cached.last and cached.last.map == player.map
            and distance(cached.last, player) > math.max(100, 45 * (now - cached.sample) + 20)
        changed = jumped or cached.dead ~= dead
            or (not cached.underway and (cached.inn ~= inn or cached.name ~= name or cached.speed ~= speed))
    end
    if changed or (not cached.boarded and now - cached.since >= 30 and distance(cached.origin, player) > 150) then renew() end
    local p, label, state = step(player, target, cached, now, type(moving) == "number" and moving > 1)
    if state == "replan" then
        renew()
        p, label, state = step(player, target, cached, now, type(moving) == "number" and moving > 1)
        if state == "replan" then return nil, "Accès au transport à vérifier.", "unreachable" end
    end
    cached.last, cached.sample = player, now
    return p, label, state
end
