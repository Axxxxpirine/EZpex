-- Floating direction arrow with the remaining walking distance.
local _, ns = ...

local MEDIA = "Interface\\AddOns\\EZpex\\media\\"
local atan2 = math.atan2 or math.atan -- WoW runs Lua 5.1; tests may run 5.4
local LOOKAHEAD, ARRIVED = 10, 4      -- yards
local AHEAD, BEHIND = {.36, .93, 1}, {1, .62, .25}

local frame, arrow, distance, caption
local aimX, aimY, remaining, scanned, age = nil, nil, 0, nil, 0
-- The aim point jumps a little at each rescan, especially in bends. The
-- route's bearing eases towards it (time constant in seconds); turning the
-- camera stays immediate since the facing is applied afterwards.
local SMOOTHING, bearing = .15, nil
local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end

local function public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- The arrow aims at a point a few yards further along the walkable route,
-- so it follows bends instead of pointing straight through a cliff.
local function scan(walk)
    local head, points = walk.head, walk.points
    local px, py, map = head.x, head.y, head.map
    local total, ax, ay = 0, nil, nil
    local function visit(p)
        if p.map ~= map then return false end
        local d = math.sqrt((p.x - px)^2 + (p.y - py)^2)
        if not ax and total + d >= LOOKAHEAD then
            local f = (LOOKAHEAD - total) / d
            ax, ay = px + (p.x - px) * f, py + (p.y - py) * f
        end
        total, px, py = total + d, p.x, p.y
        return true
    end
    if walk.join then visit(walk.join) end
    for i = walk.nextIndex, #walk.points do
        if not visit(points[i]) then break end
    end
    return ax or px, ay or py, total
end

-- Shared with the public API (EZpexAPI) so another addon can draw the same arrow.
ns.ArrowScan, ns.ARROW_ARRIVED = scan, ARRIVED
ns.ArrowColors = {ahead = AHEAD, behind = BEHIND}

local function place(position)
    frame:ClearAllPoints()
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
        and position.x >= 0 and position.x <= 1 and position.y >= 0 and position.y <= 1 then
        frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
            position.x * UIParent:GetWidth(), position.y * UIParent:GetHeight())
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, -110)
    end
end

local function build()
    frame = CreateFrame("Frame", "EZpexArrowFrame", UIParent)
    frame:SetSize(120, 96)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    place(ns.Options().arrowPosition)
    frame:SetScript("OnDragStart", function()
        GameTooltip:Hide()
        frame:StartMoving()
    end)
    frame:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local x, y = frame:GetCenter()
        local width, height = UIParent:GetWidth(), UIParent:GetHeight()
        if x and y and width > 0 and height > 0 then
            local position = {x = math.max(0, math.min(1, x / width)), y = math.max(0, math.min(1, y / height))}
            ns.Options().arrowPosition = position
            place(position)
        end
    end)
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then ns.SetArrow(false) end
    end)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(ns.L.ARROW_TITLE)
        GameTooltip:AddLine(ns.L.ARROW_DISTANCE, 1, 1, 1)
        GameTooltip:AddLine(ns.L.ARROW_DRAG, .85, .77, .55)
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
end

-- Called on every frame; walk is nil while the arrow is switched off.
function ns.UpdateArrow(walk, label, dt)
    if not walk or not walk.visible or not walk.head.x then
        if frame then frame:Hide() end
        scanned, bearing = nil, nil
        return
    end
    if not frame then build() end
    age = age + (dt or 0)
    if walk ~= scanned or age >= .1 then
        age, scanned = 0, walk
        aimX, aimY, remaining = scan(walk)
    end
    frame:Show()
    caption:SetText(label or "")
    if remaining < ARRIVED then
        arrow:Hide()
        distance:SetText(ns.L.ARRIVED)
        return
    end
    distance:SetText(ns.FormatDistance(remaining))
    local facing = GetPlayerFacing and public(GetPlayerFacing())
    local head = walk.head
    if not facing or (aimX == head.x and aimY == head.y) then
        arrow:Hide()
        bearing = nil
        return
    end
    -- World x grows northward and y westward; facing turns counterclockwise from north.
    local target = atan2(aimY - head.y, aimX - head.x)
    if not bearing then bearing = target
    else bearing = wrap(bearing + wrap(target - bearing) * (1 - math.exp(-(dt or 0) / SMOOTHING))) end
    local turn = bearing - facing
    arrow:SetRotation(turn)
    -- Turquoise when heading the right way, warming to orange when facing away.
    local off = math.abs((turn + math.pi) % (2 * math.pi) - math.pi) / math.pi
    local t = math.max(0, math.min(1, (off - .1) / .6))
    arrow:SetVertexColor(AHEAD[1] + (BEHIND[1] - AHEAD[1]) * t, AHEAD[2] + (BEHIND[2] - AHEAD[2]) * t,
        AHEAD[3] + (BEHIND[3] - AHEAD[3]) * t)
    arrow:Show()
end
