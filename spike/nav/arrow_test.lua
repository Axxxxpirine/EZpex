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

-- Head at the origin. The road goes 30 yards north, then 40 yards west.
local walk = {visible = true, nextIndex = 2, head = {x = 0, y = 0, map = 0},
    points = {{x = 0, y = 0, map = 0}, {x = 30, y = 0, map = 0}, {x = 30, y = 40, map = 0}}}
ns.UpdateArrow(walk, "Rendre la quête", 1/60)
local frame, arrow = made.frame, made.texture
local distance, caption = made[1], made[2]
assert(frame.shown and arrow.shown, "arrow must appear with a visible route")
assert(distance.text == "70 m" and caption.text == "Rendre la quête", "walking distance along the bends and title")
assert(near(arrow.angle, 0) and arrow.color[1] < .5, "facing north along the road: straight up, turquoise")
facing = math.pi / 2 -- turned to face west
ns.UpdateArrow(walk, "Rendre la quête", 1/60)
assert(near(arrow.angle, -math.pi / 2), "road ahead is now on the right")
facing = math.pi
ns.UpdateArrow(walk, "Rendre la quête", 1/60)
assert(arrow.color[1] > .9, "facing away warms the arrow to orange")

-- Past the corner, 10 yards before the end: aim west along the second leg.
facing = 0
walk.head.x, walk.head.y, walk.nextIndex = 30, 30, 3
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
walk.points[3] = {x = 30, y = 1240, map = 0}
walk.head.y = 0; walk.head.x = 30
ns.UpdateArrow(walk, nil, .2)
assert(distance.text == "1 240 m", "thousands separator: " .. tostring(distance.text))

facing = nil
ns.UpdateArrow(walk, nil, .2)
assert(frame.shown and not arrow.shown and distance.text == "1 240 m", "no facing (instances): distance only")
ns.UpdateArrow(nil)
assert(not frame.shown, "switching off hides the arrow")

-- Duplicate vertex (zero-length segment) must never produce NaN.
local dup = {visible = true, nextIndex = 2, head = {x = 0, y = 0, map = 0},
    points = {{x = 0, y = 0, map = 0}, {x = 0, y = 0, map = 0}, {x = 25, y = 0, map = 0}}}
local ax, ay, rem = ns.ArrowScan(dup)
assert(ax == ax and ay == ay and near(ax, 10) and near(ay, 0) and near(rem, 25),
    "zero-length segment must not yield NaN")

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
print("Arrow: bearing along bends, walking distance, arrival, colour, drag and right-click")
