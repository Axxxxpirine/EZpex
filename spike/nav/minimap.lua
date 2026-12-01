local _, ns = ...
local layer, painter, marker, last = nil, nil, nil, {}
local nearby = {}
local indexedRoute, indexedMap, indexedX, indexedY, indexedRadius

-- Keep the segments within one extra view radius. Between rebuilds, even a
-- segment crossing the view with both ends offscreen is in this list.
local function updateNearby(route, map, x, y, radius)
    if route == indexedRoute and map == indexedMap and radius == indexedRadius
        and math.abs(x-indexedX) <= radius and math.abs(y-indexedY) <= radius then return end
    indexedRoute, indexedMap, indexedX, indexedY, indexedRadius = route, map, x, y, radius
    local reach = 2*radius
    local left, right, bottom, top = x-reach, x+reach, y-reach, y+reach
    local n = 0
    for i=2,#route do
        local a,b = route[i-1],route[i]
        if a.map == map and b.map == map and math.min(a.x,b.x) <= right
            and math.max(a.x,b.x) >= left and math.min(a.y,b.y) <= top and math.max(a.y,b.y) >= bottom then
            n = n+1
            nearby[n] = i
        end
    end
    for i=n+1,#nearby do nearby[i]=nil end
end

-- Clip the segment to the circular face before drawing it, including when
-- both ends are outside but the road passes through the visible area.
local function clip(ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local a = dx*dx + dy*dy
    if a == 0 then return end
    local b = ax*dx + ay*dy
    local disc = b*b - a*(ax*ax + ay*ay - 0.94*0.94)
    if disc <= 0 then return end
    local root = math.sqrt(disc)
    local lo, hi = math.max(0,(-b-root)/a), math.min(1,(-b+root)/a)
    if lo >= hi then return end
    return ax+lo*dx, ay+lo*dy, ax+hi*dx, ay+hi*dy
end

local function available(n)
    if issecretvalue and issecretvalue(n) then return nil end
    return n
end
local function hideRoute()
    if last.route then
        layer:Hide()
        last.route, indexedRoute = nil, nil
    end
end

-- Forces the next update to redraw, after a change of route theme.
function ns.ResetMinimapRoute() last.route=nil end

local function project(p,x,y,cos,sin)
    local east,north=y-p.y,p.x-x
    return east*cos+north*sin, north*cos-east*sin
end

local function drawSegment(a,b,x,y,cos,sin,w,h)
    local ax0,ay0=project(a,x,y,cos,sin)
    local bx0,by0=project(b,x,y,cos,sin)
    local ax,ay,bx,by=clip(ax0,ay0,bx0,by0)
    if ax then painter:segment(ax*w,ay*h,bx*w,by*h) end
end

function ns.UpdateMinimap(walk, manual)
    if not walk or not walk.visible or not Minimap or not C_Minimap or not C_Minimap.GetViewRadius or not Minimap:IsVisible() then
        hideRoute()
        return
    end
    local route,head=walk.points,walk.head
    local x,y,map=head.x,head.y,head.map
    local radius = available(C_Minimap.GetViewRadius())
    local facing = 0
    if GetCVar("rotateMinimap")=="1"
        and not (C_Minimap.IsRotateMinimapIgnored and C_Minimap.IsRotateMinimapIgnored()) then
        facing=available(GetPlayerFacing())
    end
    if not map or not radius or radius<=0 or not facing then
        hideRoute()
        return
    end
    local w,h=Minimap:GetWidth()/2,Minimap:GetHeight()/2
    if last.route==walk and last.index==walk.nextIndex and last.z==head.z and last.x==x and last.y==y and last.map==map
        and last.radius==radius and last.facing==facing and last.w==w and last.h==h and last.manual==manual then return end
    last.route,last.index,last.z=walk,walk.nextIndex,head.z
    last.x,last.y,last.map=x,y,map
    last.radius,last.facing,last.w,last.h,last.manual=radius,facing,w,h,manual
    if not layer then
        layer=CreateFrame("Frame",nil,Minimap)
        layer:SetAllPoints(Minimap)
        layer:EnableMouse(false)
        painter=ns.NewRoutePainter(layer,"CENTER",ns.RouteStyle.minimap)
        marker=ns.NewRouteMarker(layer,ns.RouteStyle.minimap.ring)
    end
    layer:Show()
    updateNearby(route,map,x,y,radius)
    local cos,sin=math.cos(facing)/radius,math.sin(facing)/radius
    painter:begin()
    -- The two leading segments move with the player and are independent of
    -- the cached list of terrain segments near the minimap.
    if walk.join then
        drawSegment(walk.head,walk.join,x,y,cos,sin,w,h)
    end
    drawSegment(walk.join or walk.head,route[walk.nextIndex],x,y,cos,sin,w,h)
    for _,i in ipairs(nearby) do
        if i>walk.nextIndex then
            drawSegment(route[i-1],route[i],x,y,cos,sin,w,h)
        end
    end
    painter:finish()
    -- Ring the destination once it lies inside the round face.
    local goal=route[#route]
    local gx,gy=project(goal,x,y,cos,sin)
    if goal.map==map and gx*gx+gy*gy<=.86*.86 then
        marker:place(layer,"CENTER",gx*w,gy*h,manual)
    else
        marker:hide()
    end
end
