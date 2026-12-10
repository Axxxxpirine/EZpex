-- Floating direction arrow with the remaining walking distance.
local _, ns = ...

local MEDIA = "Interface\\AddOns\\EZpex\\media\\"
local atan2 = math.atan2 or math.atan -- WoW runs Lua 5.1; tests may run 5.4
local abs, exp, floor, max, min, pi, sqrt = math.abs, math.exp, math.floor, math.max, math.min, math.pi, math.sqrt
local TWO_PI = 2 * pi
-- The aim point lies LOOKAHEAD yards along the route. 10 yards made the arrow
-- point sideways when a few yards off the line (90° at 12 yards beside it);
-- 40 gives 23° there, at the cost of cutting bends a little more.
local LOOKAHEAD, ARRIVED = 40, 4      -- yards
local BEHIND_SKIP = 15                -- yards, see scan
local AHEAD, BEHIND = {.36, .93, 1}, {1, .62, .25}
-- Size (whole arrow, text included) and the text shown under it, per character.
local SCALE_MIN, SCALE_MAX, SCALE_STEP = .5, 2, .1
local TEXT_MODES = {"full", "distance", "none"}
local HEIGHTS = {full = 96, distance = 76, none = 56}

function ns.ArrowScale(value)
    value = tonumber(value) or 1
    value = floor(value / SCALE_STEP + .5) * SCALE_STEP
    return max(SCALE_MIN, min(SCALE_MAX, value))
end
function ns.ArrowTextMode(value)
    return HEIGHTS[value] and value or "full"
end

local frame, arrow, distance, caption
local aimX, aimY, remaining, scanned, age = nil, nil, 0, nil, 0
local scannedX, scannedY, scannedIndex, scannedJoin, scannedGoal
local frameShown, arrowShown, lastCaption, lastMeters, lastArrived = false, false, nil, nil, nil
-- The aim point jumps a little at each rescan, especially in bends. The
-- route's bearing eases towards it (time constant in seconds); turning the
-- camera stays immediate since the facing is applied afterwards.
local SMOOTHING, bearing = .15, nil
local function wrap(a) return (a + pi) % TWO_PI - pi end

local function public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- The arrow aims at a point further along the walkable route,
-- so it follows bends instead of pointing straight through a cliff.
local function scan(walk)
    local head, points = walk.head, walk.points
    local px, py, map = head.x, head.y, head.map
    local total, ax, ay = 0, nil, nil
    local join, first, extra = walk.join, walk.nextIndex, 0
    -- A fresh route can start with a node a few yards behind the player, the
    -- node after it lying ahead: aiming back at it sends the arrow sideways.
    -- Aim past it (skipping the join too) while it is close, on the other side
    -- of the player from the next node, and the player has not walked towards
    -- it yet. That last test keeps bends and hairpins further along the route,
    -- which the player approaches on the road, out of it. The remaining
    -- distance still follows the route, so a short cut never fakes an arrival.
    local a, b, prev = points[first], points[first + 1], points[first - 1]
    if a and b and prev and a.map == map and b.map == map and prev.map == map then
        local adx, ady, bdx, bdy = a.x - px, a.y - py, b.x - px, b.y - py
        local sx, sy = a.x - prev.x, a.y - prev.y
        local length = sqrt(sx * sx + sy * sy)
        local walked = length > 0 and ((px - prev.x) * sx + (py - prev.y) * sy) / length or 0
        if walked < 1 and adx * adx + ady * ady < BEHIND_SKIP * BEHIND_SKIP and adx * bdx + ady * bdy < 0 then
            local abx, aby = b.x - a.x, b.y - a.y
            local via = sqrt(adx * adx + ady * ady)
            if join and join.map == map then
                local jx, jy = join.x - px, join.y - py
                local ox, oy = a.x - join.x, a.y - join.y
                via = sqrt(jx * jx + jy * jy) + sqrt(ox * ox + oy * oy)
            end
            extra = via + sqrt(abx * abx + aby * aby) - sqrt(bdx * bdx + bdy * bdy)
            join, first = nil, first + 1
        end
    end
    if join and join.map == map then
        local dx, dy = join.x - px, join.y - py
        local d = sqrt(dx * dx + dy * dy)
        if d > 0 then
            if total + d >= LOOKAHEAD then
                local f = (LOOKAHEAD - total) / d
                ax, ay = px + dx * f, py + dy * f
            end
            total, px, py = total + d, join.x, join.y
        end
    end
    local suffix = walk.suffix
    local nPoints = #points
    for i = first, nPoints do
        local p = points[i]
        if p.map ~= map then break end
        local dx, dy = p.x - px, p.y - py
        local d = sqrt(dx * dx + dy * dy)
        if d > 0 then
            if not ax and total + d >= LOOKAHEAD then
                local f = (LOOKAHEAD - total) / d
                ax, ay = px + dx * f, py + dy * f
            end
            total, px, py = total + d, p.x, p.y
        end
        if ax and suffix then
            total = total + suffix[i]
            break
        end
    end
    return ax or px, ay or py, total + extra
end

-- Shared with the public API (EZpexAPI) so another addon can draw the same arrow.
ns.ArrowScan, ns.ARROW_ARRIVED = scan, ARRIVED
ns.ArrowColors = {ahead = AHEAD, behind = BEHIND}

-- Offsets of a scaled frame count in its own units: divide by the scale so
-- the saved centre stays put whatever the size.
local function place(position)
    local scale = ns.ArrowScale(ns.Options().arrowScale)
    frame:ClearAllPoints()
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
        and position.x >= 0 and position.x <= 1 and position.y >= 0 and position.y <= 1 then
        frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
            position.x * UIParent:GetWidth() / scale, position.y * UIParent:GetHeight() / scale)
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, -110 / scale)
    end
end

local function applyStyle()
    if not frame then return end
    local db = ns.Options()
    local mode = ns.ArrowTextMode(db.arrowText)
    frame:SetScale(ns.ArrowScale(db.arrowScale))
    frame:SetHeight(HEIGHTS[mode])
    if mode == "none" then distance:Hide() else distance:Show() end
    if mode == "full" then caption:Show() else caption:Hide() end
    place(db.arrowPosition)
end
ns.ApplyArrowStyle = applyStyle

local function refreshOptions()
    if ns.RefreshOptions then ns.RefreshOptions() end
end
-- Settings panel (- and +) and the mouse wheel over the arrow.
function ns.ChangeArrowScale(delta)
    local db = ns.Options()
    db.arrowScale = ns.ArrowScale(ns.ArrowScale(db.arrowScale) + delta * SCALE_STEP)
    applyStyle()
    refreshOptions()
end
-- Settings panel (< and >): distance and step, distance only, no text.
function ns.ChangeArrowText(delta)
    local db = ns.Options()
    local mode, index = ns.ArrowTextMode(db.arrowText), 1
    for i = 1, #TEXT_MODES do if TEXT_MODES[i] == mode then index = i end end
    db.arrowText = TEXT_MODES[(index - 1 + delta) % #TEXT_MODES + 1]
    applyStyle()
    refreshOptions()
end

local function build()
    frame = CreateFrame("Frame", "EZpexArrowFrame", UIParent)
    frame:SetSize(120, 96)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function()
        GameTooltip:Hide()
        frame:StartMoving()
    end)
    frame:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local x, y = frame:GetCenter()
        local width, height = UIParent:GetWidth(), UIParent:GetHeight()
        local scale = ns.ArrowScale(ns.Options().arrowScale)
        if x and y then x, y = x * scale, y * scale end
        if x and y and width > 0 and height > 0 then
            local position = {x = max(0, min(1, x / width)), y = max(0, min(1, y / height))}
            ns.Options().arrowPosition = position
            place(position)
        end
    end)
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then ns.SetArrow(false) end
    end)
    if frame.EnableMouseWheel then frame:EnableMouseWheel(true) end
    frame:SetScript("OnMouseWheel", function(_, delta)
        ns.ChangeArrowScale(delta > 0 and 1 or -1)
    end)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(ns.L.ARROW_TITLE)
        GameTooltip:AddLine(ns.L.ARROW_DISTANCE, 1, 1, 1)
        GameTooltip:AddLine(ns.L.ARROW_DRAG, .85, .77, .55)
        GameTooltip:AddLine(ns.L.ARROW_WHEEL, .85, .77, .55)
        GameTooltip:AddLine(ns.L.ARROW_HIDE, .85, .77, .55)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    arrow = frame:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture(MEDIA .. "arrow")
    arrow:SetSize(56, 56)
    arrow:SetPoint("TOP")
    distance = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    distance:SetPoint("TOP", arrow, "BOTTOM", 0, 2)
    distance:SetTextColor(1, 1, 1)
    caption = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    caption:SetPoint("TOP", distance, "BOTTOM", 0, -2)
    caption:SetWidth(180)
    caption:SetWordWrap(false)
    caption:SetTextColor(.95, .89, .74)
    frameShown, arrowShown = true, true
    lastCaption, lastMeters, lastArrived = nil, nil, nil
    applyStyle()
end

-- Called on every frame; walk is nil while the arrow is switched off.
function ns.UpdateArrow(walk, label, dt)
    if not walk or not walk.visible or not walk.head.x then
        if frame and frameShown then
            frame:Hide()
            frameShown = false
        end
        scanned, bearing = nil, nil
        return
    end
    if not frame then build() end
    local head, points = walk.head, walk.points
    local hx, hy, idx, join, goal = head.x, head.y, walk.nextIndex, walk.join, points[#points]
    age = age + (dt or 0)
    if walk ~= scanned or (age >= .1 and (hx ~= scannedX or hy ~= scannedY
        or idx ~= scannedIndex or join ~= scannedJoin or goal ~= scannedGoal)) then
        age, scanned = 0, walk
        scannedX, scannedY, scannedIndex, scannedJoin, scannedGoal = hx, hy, idx, join, goal
        aimX, aimY, remaining = scan(walk)
    end
    if not frameShown then
        frame:Show()
        frameShown = true
    end
    local text = label or ""
    if text ~= lastCaption then
        caption:SetText(text)
        lastCaption = text
    end
    if remaining < ARRIVED then
        if arrowShown then
            arrow:Hide()
            arrowShown = false
        end
        bearing = nil
        if not lastArrived then
            distance:SetText(ns.L.ARRIVED)
            lastArrived, lastMeters = true, nil
        end
        return
    end
    local meters = floor(remaining + .5)
    if lastArrived or meters ~= lastMeters then
        distance:SetText(ns.FormatDistance(remaining))
        lastArrived, lastMeters = false, meters
    end
    local facing = GetPlayerFacing and public(GetPlayerFacing())
    if not facing or (aimX == hx and aimY == hy) then
        if arrowShown then
            arrow:Hide()
            arrowShown = false
        end
        bearing = nil
        return
    end
    -- World x grows northward and y westward; facing turns counterclockwise from north.
    local target = atan2(aimY - hy, aimX - hx)
    if not bearing then bearing = target
    else bearing = wrap(bearing + wrap(target - bearing) * (1 - exp(-(dt or 0) / SMOOTHING))) end
    local turn = bearing - facing
    arrow:SetRotation(turn)
    -- Turquoise when heading the right way, warming to orange when facing away.
    local off = abs((turn + pi) % TWO_PI - pi) / pi
    local t = (off - .1) / .6
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    arrow:SetVertexColor(AHEAD[1] + (BEHIND[1] - AHEAD[1]) * t, AHEAD[2] + (BEHIND[2] - AHEAD[2]) * t,
        AHEAD[3] + (BEHIND[3] - AHEAD[3]) * t)
    if not arrowShown then
        arrow:Show()
        arrowShown = true
    end
end
