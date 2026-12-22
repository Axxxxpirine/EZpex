local _, ns = ...

local abs, cos, max, min, sin, sqrt = math.abs, math.cos, math.max, math.min, math.sin, math.sqrt
local CLIP_R = 0.94
local CLIP_R2 = CLIP_R * CLIP_R

local layer, painter, marker
local layerShown = false
local lastRoute, lastIndex, lastZ, lastX, lastY, lastMap, lastRadius, lastFacing, lastW, lastH, lastManual
local nearby, nearbyCount = {}, 0
local indexedRoute, indexedMap, indexedX, indexedY, indexedRadius, indexedStart

-- Keep the segments within one extra view radius. Between rebuilds, even a
-- segment crossing the view with both ends offscreen is in this list.
local function updateNearby(route, map, x, y, radius, startIndex)
    if route == indexedRoute and map == indexedMap and radius == indexedRadius
        and startIndex >= indexedStart
        and abs(x - indexedX) <= radius and abs(y - indexedY) <= radius then return end
    indexedRoute, indexedMap, indexedX, indexedY, indexedRadius, indexedStart = route, map, x, y, radius, startIndex
    local reach = 2 * radius
    local left, right, bottom, top = x - reach, x + reach, y - reach, y + reach
    local n = 0
    local from = startIndex > 2 and startIndex or 2
    for i = from, #route do
        local a, b = route[i - 1], route[i]
        if a.map == map and b.map == map then
            local ax, bx = a.x, b.x
            if (ax <= right or bx <= right) and (ax >= left or bx >= left) then
                local ay, by = a.y, b.y
                if (ay <= top or by <= top) and (ay >= bottom or by >= bottom) then
                    n = n + 1
                    nearby[n] = i
                end
            end
        end
    end
    nearbyCount = n
end

-- Clip the segment to the circular face before drawing it, including when
-- both ends are outside but the road passes through the visible area.
local function clip(ax, ay, bx, by)
    if (ax > CLIP_R and bx > CLIP_R) or (ax < -CLIP_R and bx < -CLIP_R)
        or (ay > CLIP_R and by > CLIP_R) or (ay < -CLIP_R and by < -CLIP_R) then
        return
    end
    local a2 = ax * ax + ay * ay
    local b2 = bx * bx + by * by
    if a2 <= CLIP_R2 and b2 <= CLIP_R2 then
        if ax == bx and ay == by then return end
        return ax, ay, bx, by, 0
    end
    local dx, dy = bx - ax, by - ay
    local a = dx * dx + dy * dy
    if a == 0 then return end
    local b = ax * dx + ay * dy
    local disc = b * b - a * (a2 - CLIP_R2)
    if disc <= 0 then return end
    local root = sqrt(disc)
    local invA = 1 / a
    local lo = (-b - root) * invA
    local hi = (-b + root) * invA
    if lo < 0 then lo = 0 end
    if hi > 1 then hi = 1 end
    if lo >= hi then return end
    -- Preserve shared vertices exactly. Reconstructing an unclipped endpoint
    -- can introduce rounding differences that look like a break in the line.
    if lo > 0 then ax, ay = ax + lo * dx, ay + lo * dy end
    if hi < 1 then bx, by = bx - (1 - hi) * dx, by - (1 - hi) * dy end
    return ax, ay, bx, by, lo
end

local function available(n)
    if issecretvalue and issecretvalue(n) then return nil end
    return n
end

local function hideRoute()
    if layerShown then
        layer:Hide()
        layerShown = false
    end
    lastRoute, indexedRoute = nil, nil
end

-- Forces the next update to redraw, after a change of route theme.
function ns.ResetMinimapRoute() lastRoute = nil end

local function project(p, x, y, c, s)
    local east, north = y - p.y, p.x - x
    return east * c + north * s, north * c - east * s
end

local function emitSegment(target, ax0, ay0, bx0, by0, w, h, distance, length)
    local ax, ay, bx, by, lo = clip(ax0, ay0, bx0, by0)
    if ax then
        target:segment(ax * w, ay * h, bx * w, by * h, distance and distance + lo * length)
    end
end

local function rotateEnabled()
    if GetCVarBool then return GetCVarBool("rotateMinimap") end
    return GetCVar("rotateMinimap") == "1"
end

local farmLayer, farmPainter, lastLoop, farmX, farmY, farmRadius, farmFacing, farmW, farmH
local function hideGathering()
    if lastLoop then farmLayer:Hide() end
    lastLoop = nil
end

-- A closed circuit has no moving head or destination. Clip its segments
-- against the minimap without adding a line from the player to Goldshire.
local function drawGathering(loop, x, y, radius, facing, w, h)
    if x < loop.minX - radius or x > loop.maxX + radius
        or y < loop.minY - radius or y > loop.maxY + radius then
        hideGathering()
        return
    end
    if lastLoop == loop and x == farmX and y == farmY and radius == farmRadius
        and facing == farmFacing and w == farmW and h == farmH then return end
    if not farmLayer then
        farmLayer = CreateFrame("Frame", nil, Minimap)
        farmLayer:SetAllPoints(Minimap)
        farmLayer:EnableMouse(false)
        farmPainter = ns.NewRoutePainter(farmLayer, "CENTER", ns.RouteStyle.minimap)
    end
    lastLoop, farmX, farmY, farmRadius, farmFacing, farmW, farmH = loop, x, y, radius, facing, w, h
    local c, s = cos(facing) / radius, sin(facing) / radius
    local ax, ay = project(loop.points[1], x, y, c, s)
    farmPainter:begin()
    -- Measure from Goldshire, including the parts outside the circular view.
    -- The rim moves with the player and cannot anchor the arrow pattern.
    local distance = 0
    for i = 2, #loop.points do
        local bx, by = project(loop.points[i], x, y, c, s)
        local dx, dy = (bx - ax) * w, (by - ay) * h
        local length = sqrt(dx * dx + dy * dy)
        emitSegment(farmPainter, ax, ay, bx, by, w, h, distance, length)
        distance = distance + length
        ax, ay = bx, by
    end
    farmPainter:finish("gathering")
    if not farmLayer:IsShown() then farmLayer:Show() end
end

function ns.UpdateMinimap(walk, manual, loop, px, py, playerMap)
    if loop and (not px or not py or playerMap ~= loop.points[1].map) then loop = nil end
    if (not loop and not (walk and walk.visible)) or not Minimap or not C_Minimap
        or not C_Minimap.GetViewRadius or not Minimap:IsVisible() then
        hideRoute()
        hideGathering()
        return
    end
    local radius = available(C_Minimap.GetViewRadius())
    local facing = 0
    if rotateEnabled()
        and not (C_Minimap.IsRotateMinimapIgnored and C_Minimap.IsRotateMinimapIgnored()) then
        facing = available(GetPlayerFacing())
    end
    if not radius or radius <= 0 or not facing then
        hideRoute()
        hideGathering()
        return
    end
    local w, h = Minimap:GetWidth() * 0.5, Minimap:GetHeight() * 0.5
    if loop then drawGathering(loop, px, py, radius, facing, w, h) else hideGathering() end
    if not walk or not walk.visible or not walk.head.map then hideRoute() return end
    local route, head = walk.points, walk.head
    local x, y, map = head.x, head.y, head.map
    local nextIndex, hz = walk.nextIndex, head.z
    if lastRoute == walk and lastIndex == nextIndex and lastZ == hz and lastX == x and lastY == y and lastMap == map
        and lastRadius == radius and lastFacing == facing and lastW == w and lastH == h and lastManual == manual then
        return
    end
    lastRoute, lastIndex, lastZ = walk, nextIndex, hz
    lastX, lastY, lastMap = x, y, map
    lastRadius, lastFacing, lastW, lastH, lastManual = radius, facing, w, h, manual
    if not layer then
        layer = CreateFrame("Frame", nil, Minimap)
        layer:SetAllPoints(Minimap)
        layer:EnableMouse(false)
        painter = ns.NewRoutePainter(layer, "CENTER", ns.RouteStyle.minimap)
        marker = ns.NewRouteMarker(layer, ns.RouteStyle.minimap.ring)
    end
    if not layerShown then
        layer:Show()
        layerShown = true
    end
    updateNearby(route, map, x, y, radius, nextIndex + 1)
    local invR = 1 / radius
    local c, s = cos(facing) * invR, sin(facing) * invR
    painter:begin()
    -- The two leading segments move with the player and are independent of
    -- the cached list of terrain segments near the minimap.
    local startX, startY = 0, 0
    if walk.join then
        startX, startY = project(walk.join, x, y, c, s)
        emitSegment(painter, 0, 0, startX, startY, w, h)
    end
    local nextPx, nextPy = project(route[nextIndex], x, y, c, s)
    emitSegment(painter, startX, startY, nextPx, nextPy, w, h)
    local prevIdx, prevPx, prevPy = nextIndex, nextPx, nextPy
    for k = 1, nearbyCount do
        local i = nearby[k]
        if i > nextIndex then
            local ax0, ay0
            if i - 1 == prevIdx then
                ax0, ay0 = prevPx, prevPy
            else
                ax0, ay0 = project(route[i - 1], x, y, c, s)
            end
            local bx0, by0 = project(route[i], x, y, c, s)
            emitSegment(painter, ax0, ay0, bx0, by0, w, h)
            prevIdx, prevPx, prevPy = i, bx0, by0
        end
    end
    painter:finish()
    -- Ring the destination once it lies inside the round face.
    local goal = route[#route]
    local gx, gy = project(goal, x, y, c, s)
    if goal.map == map and gx * gx + gy * gy <= 0.7396 then
        marker:place(layer, "CENTER", gx * w, gy * h, manual)
    else
        marker:hide()
    end
end
