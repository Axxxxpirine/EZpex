-- A quest and a manual pin share the same walker. A pin preempts the quest
-- until arrival or cancellation. Every new leg starts at the player's position.
local _, namespace = ...

local function newNavigation(engine, getPosition, onRoute, getWalkOptions)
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

        local completed = false
        local function ready(points, costOrReason)
            completed = true
            if request == generation then
                pending = nil
                onRoute(points, costOrReason, kind, target)
            end
        end
        local options = getWalkOptions and getWalkOptions()
        local job = engine.Find(from.map, from, target, ready, options)
        if not completed and request == generation then
            pending = job
        end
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
local function project(a,b,x,y,z,minT)
    local dx,dy=b.x-a.x,b.y-a.y
    local dz=(z and a.z and b.z) and b.z-a.z or 0
    local height=(z and a.z and b.z) and z-a.z or 0
    local len=dx*dx+dy*dy+dz*dz
    local t=len>0 and ((x-a.x)*dx+(y-a.y)*dy+height*dz)/len or 1
    t=math.max(minT,math.min(1,t))
    local px,py=a.x+t*dx,a.y+t*dy
    return t,(x-px)^2+(y-py)^2+(height-t*dz)^2,px,py
end

local function newWalkProgress(points)
    if not points or not points[1] then return end
    local first=points[1]
    local walk={points=points, nextIndex=math.min(2,#points), fraction=0,
        head={}, projected={}, visible=false}
    function walk:update(x,y,z,map)
        if z==0 then z=nil end -- Forever can report a placeholder height indoors.
        local head=self.head
        if head.x==x and head.y==y and head.z==z and head.map==map then return end
        local previousX,previousY=head.x or first.x,head.y or first.y
        head.x,head.y,head.z,head.map=x,y,z,map
        self.visible=false
        if not x or map~=first.map then return end
        local step=math.sqrt((x-previousX)^2+(y-previousY)^2)
        local i=self.nextIndex
        local a,b=points[math.max(1,i-1)],points[i]
        local t,dist,px,py=project(a,b,x,y,z,self.fraction)
        while i<#points do
            local nextPoint=points[i+1]
            if nextPoint.map~=map or (x-b.x)^2+(y-b.y)^2>(step+8)^2 then break end
            local u,nextDist,nx,ny=project(b,nextPoint,x,y,z,0)
            if not (t==1 and dist<0.25) and (u<=0 or nextDist>=dist) then break end
            i=i+1
            b,t,dist,px,py=nextPoint,u,nextDist,nx,ny
        end
        -- A small lateral detour or change of height shouldn't blank either map.
        -- Separate the decision to request a new path from its presentation.
        self.visible=true
        local tolerance=self.offPath and 8 or 12
        self.offPath=dist>tolerance*tolerance
        if not self.offPath then
            self.nextIndex,self.fraction=i,t
            self.wasOnPath=true
        elseif i~=self.nextIndex then
            -- Keep the connector on the same segment until the match is reliable.
            i=self.nextIndex
            t,dist,px,py=project(points[math.max(1,i-1)],points[i],x,y,z,self.fraction)
        end
        self.projected.x,self.projected.y,self.projected.map=px,py,map
        self.join=t<1 and self.projected or nil
    end
    return walk
end

if namespace then
    namespace.NewNavigation = newNavigation
    namespace.NewWalkProgress = newWalkProgress
end
return newNavigation
