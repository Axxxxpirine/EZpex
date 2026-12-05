-- Route themes: each draws on both maps, reuses widgets, hides leftovers and marks the destination.
local made = {}
local function widget(kind, sublevel)
    local w = {kind = kind, sublevel = sublevel}
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:SetPoint(_, _, _, x, y) self.x, self.y = x, y end
    function w:SetStartPoint(_, _, x, y) self.x1, self.y1 = x, y end
    function w:SetEndPoint(_, _, x, y) self.x2, self.y2 = x, y end
    function w:SetVertexColor(r, g, b, a) self.color = {r, g, b, a} end
    function w:SetTexture(file) self.file = file end
    function w:SetRotation(angle) self.angle = angle end
    function w:SetSize(size) self.size = size end
    function w:SetThickness(width) self.width = width end
    made[#made + 1] = w
    return setmetatable(w, {__index = function(_, k) if k ~= "CreateAnimationGroup" and k:match("^%u") then return function() end end end})
end
local parent = {}
function parent:CreateLine(_, _, _, sublevel) return widget("line", sublevel) end
function parent:CreateTexture(_, _, _, sublevel) return widget("texture", sublevel) end
local ns = {}
assert(loadfile("spike/nav/style.lua"))("EZpex", ns)

local function shown(kind, sublevel, file)
    local n = 0
    for _, w in ipairs(made) do
        if w.kind == kind and w.shown and (not sublevel or w.sublevel == sublevel)
            and (not file or (w.file or ""):find(file, 1, true)) then n = n + 1 end
    end
    return n
end
local function route(p)
    p:begin(); p:segment(0, 0, 100, 0); p:segment(100, 0, 100, 100); p:segment(150, 150, 160, 150); p:finish()
end
local p = ns.NewRoutePainter(parent, "TOPLEFT", ns.RouteStyle.map)
assert(ns.SetRouteTheme("inconnu") == "lisere", "unknown saved theme falls back to Liseré")
route(p)
assert(shown("line", 2) == 3 and shown("line", 1) == 3, "Liseré: each segment needs a core over a casing")
assert(shown("texture", 2, "disc") == 5 and shown("texture", 1, "disc") == 5, "Liseré: round joints at every vertex")

for _, theme in ipairs(ns.RouteStyle.themes) do
    assert(ns.SetRouteTheme(theme.key) == theme.key)
    route(p)
    assert(shown("line") + shown("texture") > 0, theme.key .. ": nothing drawn")
end
ns.SetRouteTheme("fleches"); route(p)
assert(shown("texture", nil, "chevron") >= 6, "Flèches: chevrons along the route")
local arrow
for _, w in ipairs(made) do if w.shown and (w.file or ""):find("chevron") and w.y == 0 then arrow = w break end end
assert(arrow and arrow.angle == 0, "the first chevron points along the first leg")
ns.SetRouteTheme("ariane"); route(p)
assert(shown("line") == 0 and shown("texture", 2, "disc") >= 20, "Fil d'Ariane: dots only, the lines of other themes hide")
ns.SetRouteTheme("tresor"); route(p)
assert(shown("line", 2) > 3 and shown("line", 1) == 3, "Carte au trésor: dashes over a paper casing")
ns.SetRouteTheme("fondu"); route(p)
local first, last
for _, w in ipairs(made) do
    if w.kind == "line" and w.shown and w.sublevel == 2 then first = first or w; last = w end
end
assert(first.color[4] > last.color[4], "Fondu: fades towards the destination")
p:clear()
assert(shown("line") == 0 and shown("texture") == 0, "clear hides everything")

local m = ns.NewRouteMarker(parent, 26)
ns.SetRouteTheme("lisere")
m:place(parent, "TOPLEFT", 3, 4, false)
local ring = assert(m and select(2, next(made, nil)) and (function()
    for _, w in ipairs(made) do if w.shown and (w.file or ""):find("ring") then return w end end
end)(), "Liseré marks the destination with a ring")
assert(ring.x == 3 and ring.color[1] == 1, "quest destinations use the gold ring")
m:place(parent, "TOPLEFT", 3, 4, true)
assert(ring.color[1] < .5, "a manual GPS point uses the turquoise ring")
ns.SetRouteTheme("fleches")
m:place(parent, "TOPLEFT", 3, 4, false)
assert(not ring.shown and shown("texture", nil, "pin") == 1, "switching theme swaps the mark")
m:hide()
assert(shown("texture") == 0, "marker hides")

-- Zooming scales the map canvas: lines and marks counter it to keep their size on screen.
local function widest(kind)
    local most = 0
    for _, w in ipairs(made) do
        if w.kind == kind and w.shown then most = math.max(most, w.width or w.size or 0) end
    end
    return most
end
ns.SetRouteTheme("lisere")
p:begin(); p:segment(0, 0, 100, 0); p:finish()
local near = widest("line")
p:begin(4); p:segment(0, 0, 100, 0); p:finish()
assert(math.abs(widest("line") * 4 - near) < 1e-9, "a canvas zoomed 4x draws lines 4x thinner on it")
p:begin(1); p:segment(0, 0, 100, 0); p:finish()
assert(widest("line") == near, "zooming back out restores the width")
ns.SetRouteTheme("neon")
p:begin(40); p:segment(0, 0, 4000, 0); p:finish()
assert(shown("texture", nil, "glow") <= 800, "deep zoom keeps the number of stamps bounded")
ns.SetRouteTheme("tresor")
p:begin(40); p:segment(0, 0, 4000, 0); p:finish()
assert(shown("line", 2) <= 800, "deep zoom keeps treasure dashes bounded: " .. shown("line", 2))
for _, key in ipairs({"neon", "fleches", "tresor"}) do
    ns.SetRouteTheme(key)
    p:begin(); p:segment(10, 10, 10, 10); p:segment(10, 10, 40, 10); p:finish()
    for _, w in ipairs(made) do
        if w.shown then
            if w.x then assert(w.x == w.x and w.y == w.y, key .. ": NaN stamp on zero-length segment") end
            if w.x1 then assert(w.x1 == w.x1 and w.x2 == w.x2, key .. ": NaN line on zero-length segment") end
        end
    end
end
p:clear()
m:place(parent, "TOPLEFT", 3, 4, false)
local size = widest("texture")
m:place(parent, "TOPLEFT", 3, 4, false, 2)
assert(math.abs(widest("texture") * 2 - size) < 1e-9, "the mark keeps its size on screen")
m:hide()
print("Route themes: six styles, reuse, clear and destination marks")
