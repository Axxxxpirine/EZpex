-- Exercise a route with two bends through the event driver and minimap renderer.
local source = arg[1] or "spike/nav"
local playerNorth, facing, radius, ignoreRotation = 0, 0, 100, false
local playerWest = 0
local now = 0
local frames, lines, mapLines = {}, {}, {}
local function noop() end
GetTime = function() return now end
UnitPosition = function() return playerNorth, playerWest, 0, 0 end
GetPlayerFacing = function() return facing end
GetCVar = function(name) return name == "rotateMinimap" and "1" or "0" end
C_Map = {GetBestMapForUnit = function() return 1431 end}
C_Minimap = {
    GetViewRadius = function() return radius end,
    IsRotateMinimapIgnored = function() return ignoreRotation end,
}
Minimap = {GetWidth = function() return 200 end, GetHeight = function() return 200 end,
    IsVisible = function() return true end, IsShown = function() return true end}
local canvas = {GetWidth=function() return 1000 end, GetHeight=function() return 1000 end,
    GetFrameLevel=function() return 1 end}
WorldMapFrame = {IsShown=function() return true end, GetMapID=function() return 1431 end,
    GetCanvas=function() return canvas end}
OpenMapAPI = {major=1, version=2, IsStitched=function() return true end, ArtTopLevel=function() return 1 end,
    CanvasFromWorldPos=function(_, north, west) return (500-west)/1000, (500-north)/1000 end}
SlashCmdList = {}
local widget = {}
function widget:SetScript(name, callback) self.scripts[name] = callback end
function widget:SetAllPoints(anchor) self.anchor = anchor end
function widget:Show() self.shown = true end
function widget:Hide() self.shown = false end
function widget:IsShown() return self.shown end
widget.RegisterEvent = noop
widget.EnableMouse = noop
widget.SetFrameLevel = noop
widget.SetClipsChildren = noop
local chevrons = {}
function widget:CreateTexture()
    local t = {owner=self, Show=widget.Show, Hide=widget.Hide, SetSize=noop, SetColorTexture=noop,
        ClearAllPoints=noop, SetVertexColor=noop}
    function t:SetTexture(path)
        if self.owner.anchor == Minimap and path:find("chevron") then chevrons[#chevrons+1] = self end
    end
    function t:SetPoint(_, _, _, x, y) self.x, self.y = x, y end
    function t:SetRotation(angle) self.angle = angle end
    function t:SetSnapToPixelGrid(enabled) self.snap = enabled end
    function t:SetTexelSnappingBias(bias) self.bias = bias end
    return t
end
-- Only the turquoise core (draw sublevel 2) is checked; its dark casing follows it.
function widget:CreateLine(_, _, _, sublevel)
    local onMinimap=self.anchor==Minimap
    local collection=sublevel==2 and (onMinimap and lines or mapLines) or {}
    local line = {owner = self, Show = widget.Show, Hide = widget.Hide, SetThickness = noop, SetColorTexture = noop,
        SetVertexColor = noop}
    function line:SetStartPoint(anchor, relative, x, y)
        assert((onMinimap and anchor=="CENTER" and relative.anchor==Minimap)
            or (not onMinimap and anchor=="TOPLEFT" and relative.anchor==canvas), "wrong coordinate system")
        self.x1, self.y1 = x, y
    end
    function line:SetEndPoint(_, _, x, y) self.x2, self.y2 = x, y end
    collection[#collection+1] = line
    return line
end
function CreateFrame()
    local frame = setmetatable({scripts = {}, shown = true}, {__index = widget})
    frames[#frames+1] = frame
    return frame
end

local searches = 0
local goal = {map = 0, x = 20, y = -200}
local lastOrigin, pending
local ns = {
    JournalDB = {frames = {[1429] = {0, 442, -226, 424, -578}}}, -- Goldshire at (0, 0)
    Path = {
        Find = function(_, from, target, ready)
            searches = searches + 1
            lastOrigin = from
            if searches == 1 then
                ready({from, {map = 0, x = 10, y = 0}, {map = 0, x = 10, y = -200}, target}, 220)
            else
                assert(not pending, "a second path search was launched before the first completed")
                pending = function()
                    ready({from, {map = 0, x = from.x+8, y = from.y}, target}, 100)
                end
                return searches
            end
        end,
        Cancel = function() error("a pending search for the same destination was cancelled") end,
    },
    JournalPlan = function() return {{key = "north", point = goal, title = "Nord"}} end,
    TravelLeg = function(_, target) return target end,
    UpdateTracker = noop,
    InitMinimapButton = noop,
}
GetLocale = function() return "frFR" end
for _, file in ipairs({"locale.lua", "navigation.lua", "style.lua", "minimap.lua", "mapbuttons.lua", "client.lua"}) do
    assert(loadfile(source .. "/" .. file))("EZpex", ns)
end
local function tick(seconds)
    now=now+seconds
    for _, frame in ipairs(frames) do
        if frame.shown and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, seconds) end
    end
end
local function near(a,b) return math.abs(a-b)<0.00001 end
local function checkStart(scenario)
    local line=assert(lines[1], "route missing from minimap")
    assert(line.owner.shown and line.shown, scenario..": minimap route disappeared")
    assert(line.shown and near(line.x1,0) and near(line.y1,0),
        ("%s: route starts at %.2f, %.2f instead of the player icon"):format(scenario,line.x1,line.y1))
end
local function checkPoint(scenario, x, y)
    checkStart(scenario)
    local line = assert(lines[1], "route missing from minimap")
    assert(line.shown and math.abs(line.x2-x)<0.00001 and math.abs(line.y2-y)<0.00001,
        ("%s: waypoint at %.2f, %.2f; expected %.2f, %.2f"):format(scenario, line.x2, line.y2, x, y))
    local outer = assert(lines[2], "route must reach edge of minimap")
    local edge = math.sqrt(outer.x2^2 + outer.y2^2)
    assert(outer.shown and edge > 90 and edge <= 100.00001, "route must be clipped at the circular rim")
    assert(searches == 1, "drawing the minimap must not relaunch pathfinding")
end
for _, frame in ipairs(frames) do
    if frame.scripts.OnEvent then frame.scripts.OnEvent(frame, "PLAYER_ENTERING_WORLD") end
end
tick(0.3)
checkPoint("initial projection", 0, 10)
playerNorth = 2
tick(1/60)
checkPoint("first moving frame", 0, 8)
tick(.25)
assert(mapLines[1].shown and near(mapLines[1].x1,500) and near(mapLines[1].y1,-498),
    "the world map route must also originate at the current character position")
facing = math.pi/2
tick(1/60)
checkPoint("turning in place", 8, 0)
radius = 50
tick(1/60)
checkPoint("zoom while stationary", 16, 0)
ignoreRotation, facing = true, math.pi
tick(1/60)
checkPoint("north locked indoors", 0, 16)

-- Pass the first bend and approach the second. The westward tail is now behind us.
for north=3,10 do
    playerNorth=north
    tick(.1)
    checkStart("walking north")
end
for east=1,165 do
    playerWest=-east
    tick(.1)
    checkStart("walking east")
end
tick(.25)
local entering, ending = lines[1], lines[2]
checkStart("past first bend")
assert(near(entering.x2,70) and near(entering.y2,0),"retain the next corner to the east")
assert(ending.shown and near(ending.x1,70) and near(ending.y1,0)
    and near(ending.x2,70) and near(ending.y2,20),"retain the northbound leg after the second corner")
for i=3,#lines do assert(not lines[i].shown,"walked segments should be hidden") end
assert(mapLines[1].shown and near(mapLines[1].x1,665) and near(mapLines[1].y1,-490)
    and near(mapLines[1].x2,700) and near(mapLines[1].y2,-490), "world map must trim the visited route")
assert(mapLines[2].shown and near(mapLines[2].x1,700) and near(mapLines[2].y2,-480)
    and not mapLines[3].shown, "world map must preserve only the two remaining legs")
playerNorth=13
tick(1/60)
checkStart("slightly beside the route")
assert(searches == 1, "entering a different part of the route must not relaunch the search")

-- Brush the edge of the road, then recover on the next few frames.
for _,north in ipairs({17.7,18.3,17.9,18.2,17.8,10}) do
    playerNorth=north
    tick(1/60)
    checkStart("brief deviation near eight yards")
    assert(mapLines[1].owner.shown and mapLines[1].shown, "world map blinked on a brief deviation")
end
assert(searches==1,"a brief step to the edge of the road must not start another search")

-- Give the router multiple frames to finish. Nothing else in the journal changed.
playerNorth=36
for i=1,300 do
    tick(1/60)
    checkStart("persistent deviation")
    assert(mapLines[1].owner.shown and mapLines[1].shown, "world map route disappeared during reroute")
    if pending then break end
end
assert(searches==2 and lastOrigin.x==playerNorth and lastOrigin.y==playerWest,
    "leaving the route must request a walkable route from the current player position")
for i=1,120 do
    playerNorth=36 + math.min(i/60,1)
    tick(1/60)
    checkStart("asynchronous path search")
    assert(mapLines[1].owner.shown and mapLines[1].shown, "no route displayed during pending search")
end
tick(.25)
assert(near(mapLines[1].x1,500-playerWest) and near(mapLines[1].y1,-500+playerNorth),
    "the route shown while searching must follow the character on the world map")
assert(pending, "pending search was lost")()
pending=nil
tick(1/60)
checkStart("fresh route after leaving the road")
assert(near(lines[1].x2,0) and near(lines[1].y2,14),"show the first leg of the new walkable route")
assert(searches==2,"one sustained deviation must trigger exactly one extra search")

-- Resetting the minimap route theme before hiding must still hide the overlay.
ns.ResetMinimapRoute()
ns.UpdateMinimap(nil, false)
assert(not lines[1].owner.shown, "minimap layer stayed visible after ResetMinimapRoute + hide")

-- Independent circuit, including the stitched map and an empty quest log.
local start = #mapLines + 1
SlashCmdList.EZPEX("farm court")
assert(mapLines[1].shown and mapLines[1].owner.shown and searches == 2)
local first = mapLines[start]
assert(near(first.x1, 500) and near(first.y1, -500) and near(first.x2, 505) and near(first.y2, -466))
assert(#mapLines == start+22, "short circuit on OpenMap")
ns.JournalPlan = function() return {} end
frames[1].scripts.OnEvent(nil, "QUEST_LOG_UPDATE")
playerNorth, playerWest, radius, facing, ignoreRotation = 0, 10, 100, 0, false
local miniStart = #lines + 1
tick(1)
assert(not mapLines[1].shown and first.owner.shown and first.shown, "world circuit without quests")
local edge = assert(lines[miniStart])
assert(near(edge.x1,10) and near(edge.y1,0) and near(edge.x2,15) and near(edge.y2,34),
    "fixed circuit must not start at the moving character")
facing = math.pi/2
tick(1/60)
assert(near(edge.x1,0) and near(edge.y1,-10) and near(edge.x2,34) and near(edge.y2,-15))
for i=miniStart,#lines do
    local l = lines[i]
    assert(not l.shown or (l.x1^2+l.y1^2 <= 94^2+.01 and l.x2^2+l.y2^2 <= 94^2+.01))
end

-- A chevron inside the rim must stay over the same ground, even when the
-- clipped start of the polyline moves past a bend. Undo the minimap rotation.
local function fixedArrows(zoom, turn, north, west)
    local previous, checks = {}, 0
    radius = zoom
    for i=0,180 do
        playerNorth, playerWest, facing = north + .04*i, west + .18*i, turn*i
        tick(1/60)
        local current = {}
        for _, t in ipairs(chevrons) do
            if t.owner.shown and t.shown then
                local c, s = math.cos(facing)*radius/100, math.sin(facing)*radius/100
                current[#current+1] = {north=playerNorth + t.y*c + t.x*s, west=playerWest - t.x*c + t.y*s,
                    angle=t.angle + facing, inside=t.x^2+t.y^2 < 80^2}
            end
        end
        for _, a in ipairs(previous) do
            if a.inside then
                local drift = math.huge
                for _, b in ipairs(current) do
                    if near(math.cos(a.angle-b.angle), 1) then
                        drift = math.min(drift, math.sqrt((a.north-b.north)^2 + (a.west-b.west)^2))
                    end
                end
                assert(drift < .00001, ("chevron drift %.6f yd on frame %d"):format(drift, i))
                checks = checks + 1
            end
        end
        previous = current
    end
    assert(checks > 300, "exercise visible arrows throughout the walk")
end
fixedArrows(100, 0, 54, 85)
fixedArrows(55, .023, 54, 85)
for _, t in ipairs(chevrons) do assert(t.snap == false and t.bias == 0, "allow subpixel movement") end
OpenMapAPI = nil
tick(.3)
assert(not first.owner.shown, "no loop on an unrelated zone map")
WorldMapFrame.GetMapID = function() return 1429 end
canvas.GetWidth = function() return 1002 end
canvas.GetHeight = function() return 668 end
canvas.GetScale = function() return 3 end
SlashCmdList.EZPEX("farm long")
assert(first.owner.shown and near(first.x1,424) and near(first.y1,-442) and #mapLines == start+53)
fixedArrows(75, -.015, -44, -340) -- east of the bridge
SlashCmdList.EZPEX("farm short")
assert(not mapLines[start+23].shown and first.shown, "hides the eastern extension")
SlashCmdList.EZPEX("farm off")
tick(1/60)
assert(not edge.owner.shown and not first.owner.shown and not EZpexCharacter.farm)
print("Live route on both maps, upcoming corners, zoom, rotation, transient deviation and seamless async reroute")
