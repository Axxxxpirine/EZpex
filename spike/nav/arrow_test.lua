-- Direction arrow: bearing along the route, walking distance, arrival, colour, drag and right-click.
local made, options, facing, hidden = {}, {}, 0, nil
local function widget()
    local w = {shown = true, scripts = {}}
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:SetScript(e, fn) self.scripts[e] = fn end
    function w:SetText(s) self.text = s end
    function w:SetRotation(a) self.angle = a end
    function w:SetVertexColor(r, g, b) self.color = {r, g, b} end
    function w:SetTexture(f) self.file = f end
    function w:CreateTexture() local t = widget(); made.texture = t; return t end
    function w:CreateFontString() local t = widget(); made[#made + 1] = t; return t end
    function w:GetCenter() return 300, 450 end
    return setmetatable(w, {__index = function(_, k) if k:match("^%u") then return function() end end end})
end
UIParent = widget()
function UIParent:GetWidth() return 1000 end
function UIParent:GetHeight() return 600 end
GameTooltip = widget()
CreateFrame = function() local f = widget(); made.frame = f; return f end
GetPlayerFacing = function() return facing end
local ns = {Options = function() return options end, SetArrow = function(on) hidden = not on end}
GetLocale = function() return "frFR" end
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
assert(loadfile("spike/nav/arrow.lua"))("EZpex", ns)
local function near(a, b) return math.abs(a - b) < 1e-6 end

-- Head at the origin. The road goes 60 yards north, then 40 yards west.
local walk = {visible = true, nextIndex = 2, head = {x = 0, y = 0, map = 0},
    points = {{x = 0, y = 0, map = 0}, {x = 60, y = 0, map = 0}, {x = 60, y = 40, map = 0}}}
ns.UpdateArrow(walk, "Rendre la quête", 1/60)
local frame, arrow = made.frame, made.texture
local distance, caption = made[1], made[2]
assert(frame.shown and arrow.shown, "arrow must appear with a visible route")
assert(distance.text == "100 m" and caption.text == "Rendre la quête", "walking distance along the bends and title")
assert(near(arrow.angle, 0) and arrow.color[1] < .5, "facing north along the road: straight up, turquoise")
facing = math.pi / 2 -- turned to face west
ns.UpdateArrow(walk, "Rendre la quête", 1/60)
assert(near(arrow.angle, -math.pi / 2), "road ahead is now on the right")
facing = math.pi
ns.UpdateArrow(walk, "Rendre la quête", 1/60)
assert(arrow.color[1] > .9, "facing away warms the arrow to orange")

-- Past the corner, 10 yards before the end: aim west along the second leg.
facing = 0
walk.head.x, walk.head.y, walk.nextIndex = 60, 30, 3
ns.UpdateArrow(walk, nil, .2)
assert(distance.text == "10 m" and arrow.angle > .5 and arrow.angle < 1.4,
    "a new bearing eases in instead of jumping: " .. arrow.angle)
for _ = 1, 60 do ns.UpdateArrow(walk, nil, 1/60) end
assert(math.abs(arrow.angle - math.pi / 2) < 1e-3, "after the bend, point west (left)")
facing = math.pi / 4
ns.UpdateArrow(walk, nil, 1/60)
assert(math.abs(arrow.angle - math.pi / 4) < 1e-3, "turning the camera stays immediate")
facing = 0
walk.head.y = 38
ns.UpdateArrow(walk, nil, .2)
assert(distance.text == "Arrivé" and not arrow.shown, "arrival replaces the arrow")

-- Long distances keep a thousands separator.
walk.points[3] = {x = 60, y = 1240, map = 0}
walk.head.y = 0; walk.head.x = 60
ns.UpdateArrow(walk, nil, .2)
assert(distance.text == "1 240 m", "thousands separator: " .. tostring(distance.text))

facing = nil
ns.UpdateArrow(walk, nil, .2)
assert(frame.shown and not arrow.shown and distance.text == "1 240 m", "no facing (instances): distance only")
ns.UpdateArrow(nil)
assert(not frame.shown, "switching off hides the arrow")

-- Duplicate vertex (zero-length segment) must never produce NaN.
local dup = {visible = true, nextIndex = 2, head = {x = 0, y = 0, map = 0},
    points = {{x = 0, y = 0, map = 0}, {x = 0, y = 0, map = 0}, {x = 100, y = 0, map = 0}}}
local ax, ay, rem = ns.ArrowScan(dup)
assert(ax == ax and ay == ay and near(ax, 40) and near(ay, 0) and near(rem, 100),
    "zero-length segment must not yield NaN")

-- 12 yards beside a straight road, the aim point lies 40 yards ahead along
-- the route (join included): about 23° off the road, not straight sideways.
local beside = {visible = true, nextIndex = 2, head = {x = 0, y = 12, map = 0},
    join = {x = 0, y = 0, map = 0},
    points = {{x = -50, y = 0, map = 0}, {x = 200, y = 0, map = 0}}}
ax, ay = ns.ArrowScan(beside)
local off = math.deg(math.abs(math.atan(ay - 12, ax)))
assert(off > 20 and off < 26, "lateral offset must not send the arrow sideways: " .. off)

-- A fresh route starting at a node a few yards behind the player, with the
-- goal straight ahead: aim ahead, neither back at that node nor sideways.
local behind = {visible = true, nextIndex = 2, head = {x = 0, y = 0, map = 0},
    join = {x = -2, y = 3, map = 0},
    points = {{x = 0, y = 3, map = 0}, {x = -8, y = 3, map = 0}, {x = 100, y = 2, map = 0}}}
ax, ay, rem = ns.ArrowScan(behind)
assert(ax > 39 and math.abs(ay) < 3, ("close node behind is skipped: %.1f, %.1f"):format(ax, ay))
assert(math.abs(rem - (math.sqrt(13) + 6 + math.sqrt(108 * 108 + 1))) < 1e-6,
    "the remaining distance still follows the route")
-- Farther than 15 yards, the node is kept.
behind.points[2], behind.join = {x = -30, y = 3, map = 0}, nil
ax = ns.ArrowScan(behind)
assert(ax < 0, "a far node behind is still followed: " .. ax)
-- A close node ahead (bend in front of the player) is never skipped.
local bend = {visible = true, nextIndex = 2, head = {x = 0, y = 0, map = 0},
    points = {{x = 0, y = 0, map = 0}, {x = 10, y = 0, map = 0}, {x = 10, y = 100, map = 0}}}
ax, ay = ns.ArrowScan(bend)
assert(near(ax, 10) and near(ay, 30), "bend ahead is followed")
-- Walking towards a bend or a hairpin, even 2 yards inside it, never skips its
-- corner, whatever its index: the player has walked along the road to it.
local turn = {visible = true, nextIndex = 3, head = {x = -10, y = 2, map = 0},
    join = {x = -10, y = 0, map = 0},
    points = {{x = -80, y = 0, map = 0}, {x = -50, y = 0, map = 0}, {x = 0, y = 0, map = 0}, {x = 0, y = 100, map = 0}}}
ax, ay, rem = ns.ArrowScan(turn)
assert(near(ax, 0) and near(ay, 28) and near(rem, 2 + 10 + 100), "90° bend kept: " .. ax .. ", " .. ay)
local hairpin = {visible = true, nextIndex = 2, head = {x = 14, y = 0, map = 0},
    points = {{x = 50, y = 0, map = 0}, {x = 0, y = 0, map = 0}, {x = 50, y = 4, map = 0}}}
ax, ay, rem = ns.ArrowScan(hairpin)
assert(near(rem, 14 + math.sqrt(2516)) and ax > 0 and ax < 26, "hairpin kept: " .. ax)
-- A stair or door node behind at the start of the route: the aim skips it,
-- but no false arrival although the goal is 1.4 yards away in a straight line.
local stair = {visible = true, nextIndex = 2, head = {x = 11, y = 0, map = 0},
    points = {{x = 11, y = 0, map = 0}, {x = 0, y = 0, map = 0}, {x = 12, y = 1, map = 0}}}
ax, ay, rem = ns.ArrowScan(stair)
assert(near(ax, 12) and near(ay, 1) and near(rem, 11 + math.sqrt(145)), "no fake arrival: " .. rem)
-- The node after it on another map: no skip.
behind.points[2], behind.points[3] = {x = -8, y = 3, map = 0}, {x = 100, y = 2, map = 1}
ax = ns.ArrowScan(behind)
assert(ax < 0, "no skip across maps")

-- Precomputed suffix distances from NewWalkProgress match the full scan.
assert(loadfile("spike/nav/navigation.lua"))("EZpex", ns)
local pts = {}
for i = 0, 200 do pts[i + 1] = {x = i * 5, y = (i % 2) * 3, map = 0} end
local prog = ns.NewWalkProgress(pts)
prog:update(0, 0, 0, 0)
local sx, sy, srem = ns.ArrowScan(prog)
prog.suffix = nil
local fx, fy, frem = ns.ArrowScan(prog)
assert(near(sx, fx) and near(sy, fy) and math.abs(srem - frem) < 1e-6,
    "suffix shortcut must match full route scan")

frame.scripts.OnDragStop()
assert(near(options.arrowPosition.x, .3) and near(options.arrowPosition.y, .75), "drag remembers the position")
frame.scripts.OnMouseUp(frame, "RightButton")
assert(hidden, "right-click turns the arrow off")

-- Size and text (Reddit request, 10.12.2026): settings and mouse wheel.
function frame:SetScale(v) self.scale = v end
function frame:SetHeight(v) self.height = v end
local refreshed = 0
ns.RefreshOptions = function() refreshed = refreshed + 1 end
ns.ChangeArrowScale(2)
assert(near(options.arrowScale, 1.2) and near(frame.scale, 1.2) and refreshed == 1, "+ grows the arrow by 10 %")
frame.scripts.OnMouseWheel(frame, -1)
assert(near(options.arrowScale, 1.1), "wheel down shrinks it")
for _ = 1, 30 do ns.ChangeArrowScale(1) end
assert(near(options.arrowScale, 2), "capped at 200 %")
for _ = 1, 30 do ns.ChangeArrowScale(-1) end
assert(near(options.arrowScale, .5), "floored at 50 %")
assert(ns.ArrowScale(nil) == 1 and ns.ArrowScale("x") == 1 and near(ns.ArrowScale(1.23), 1.2), "saved value is cleaned")
options.arrowScale = 2
frame.scripts.OnDragStop()
assert(near(options.arrowPosition.x, .6) and near(options.arrowPosition.y, 1), "a scaled frame saves its true centre")
options.arrowScale = 1
ns.UpdateArrow(walk, "Rendre la quête", .2)
assert(options.arrowText == nil and distance.shown and caption.shown, "distance and step by default")
ns.ChangeArrowText(1)
assert(options.arrowText == "distance" and distance.shown and not caption.shown and frame.height == 76, "distance only")
ns.ChangeArrowText(1)
assert(options.arrowText == "none" and not distance.shown and not caption.shown and frame.height == 56, "no text")
ns.ChangeArrowText(1)
assert(options.arrowText == "full" and distance.shown and caption.shown and frame.height == 96, "back to full")
ns.ChangeArrowText(-1)
assert(options.arrowText == "none", "< goes backwards")
assert(ns.ArrowTextMode("bogus") == "full", "unknown mode falls back to full")
print("Arrow: bearing along bends, walking distance, arrival, colour, drag, right-click, size and text")
