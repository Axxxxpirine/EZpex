-- Route themes shared by the world map and the minimap.
local _, ns = ...

local MEDIA = "Interface\\AddOns\\EZpex\\media\\"
local UNDER, OVER, MARK = 1, 2, 4
local atan2 = math.atan2 or math.atan -- WoW runs Lua 5.1; tests may run 5.4

local TURQ, DARK, GOLD = {.36, .93, 1, 1}, {.04, .19, .23, 1}, {1, .80, .30}
local THEMES = {
    {key = "lisere", name = "Liseré"},
    {key = "ariane", name = "Fil d'Ariane"},
    {key = "neon", name = "Néon"},
    {key = "tresor", name = "Carte au trésor"},
    {key = "fleches", name = "Flèches"},
    {key = "fondu", name = "Fondu"},
}
local byKey = {}
for i, theme in ipairs(THEMES) do theme.index, byKey[theme.key] = i, theme end

-- k scales every dimension: the minimap draws a little finer than the map.
local style = {themes = THEMES, current = THEMES[1],
    map = {k = 1, ring = 26}, minimap = {k = .8, ring = 19}}
ns.RouteStyle = style

function ns.SetRouteTheme(key)
    style.current = byKey[key] or THEMES[1]
    return style.current.key
end

-- Widgets are pooled by role and reused on every frame. A role fixes the
-- widget kind, its texture and its draw sublevel, so lines stay under marks.
local Pool = {}
Pool.__index = Pool
local function pool(parent, kind, sublevel, file)
    return setmetatable({parent = parent, kind = kind, sublevel = sublevel, file = file, used = 0}, Pool)
end
function Pool:take()
    self.used = self.used + 1
    local w = self[self.used]
    if not w then
        if self.kind == "line" then
            w = self.parent:CreateLine(nil, "OVERLAY", nil, self.sublevel)
            w:SetColorTexture(1, 1, 1, 1)
        else
            w = self.parent:CreateTexture(nil, "OVERLAY", nil, self.sublevel)
            w:SetTexture(MEDIA .. self.file)
        end
        self[self.used] = w
    end
    w:Show()
    return w
end
function Pool:trim()
    for i = self.used + 1, #self do self[i]:Hide() end
    self.used = 0
end

local function tint(w, c, alpha)
    w:SetVertexColor(c[1], c[2], c[3], alpha or c[4] or 1)
end

local Painter = {}
Painter.__index = Painter

function ns.NewRoutePainter(parent, point, size)
    local p = setmetatable({parent = parent, point = point, size = size, xy = {}, n = 0}, Painter)
    -- Core lines are created first so their order follows the route.
    p.pools = {
        core = pool(parent, "line", OVER), casing = pool(parent, "line", UNDER),
        dot = pool(parent, "texture", OVER, "disc"), back = pool(parent, "texture", UNDER, "disc"),
        glow = pool(parent, "texture", UNDER, "glow"), arrow = pool(parent, "texture", OVER + 1, "chevron"),
    }
    return p
end

function Painter:begin() self.n = 0 end

-- Segments are collected first and drawn in finish(), once the whole
-- visible route is known (spacing and fading depend on its length).
function Painter:segment(ax, ay, bx, by)
    local xy, i = self.xy, self.n * 4
    xy[i + 1], xy[i + 2], xy[i + 3], xy[i + 4] = ax, ay, bx, by
    self.n = self.n + 1
end

function Painter:line(role, ax, ay, bx, by, width, color, alpha)
    local line = self.pools[role]:take()
    tint(line, color, alpha)
    line:SetThickness(width)
    line:SetStartPoint(self.point, self.parent, ax, ay)
    line:SetEndPoint(self.point, self.parent, bx, by)
end

function Painter:stamp(role, x, y, size, color, alpha, angle)
    local t = self.pools[role]:take()
    tint(t, color, alpha)
    t:SetSize(size, size)
    t:ClearAllPoints()
    t:SetPoint("CENTER", self.parent, self.point, x, y)
    if angle and t.SetRotation then t:SetRotation(angle) end
end

-- Calls fn(x, y, angle) every `spacing` along the route, carrying the
-- remainder across segments so the rhythm stays regular around bends.
function Painter:along(spacing, offset, fn)
    local xy, need = self.xy, offset
    for i = 0, self.n - 1 do
        local ax, ay, bx, by = xy[i*4+1], xy[i*4+2], xy[i*4+3], xy[i*4+4]
        if i > 0 and (ax ~= xy[i*4-1] or ay ~= xy[i*4]) then need = offset end
        local dx, dy = bx - ax, by - ay
        local length = math.sqrt(dx*dx + dy*dy)
        local t = need
        while t <= length do
            fn(ax + dx*t/length, ay + dy*t/length, atan2(dy, dx))
            t = t + spacing
        end
        need = t - length
    end
end

-- Round discs at the vertices fill the notches between straight segments.
function Painter:joints(role, width, color)
    local xy, lastX, lastY = self.xy, nil, nil
    for i = 0, self.n - 1 do
        local ax, ay = xy[i*4+1], xy[i*4+2]
        if lastX and (lastX ~= ax or lastY ~= ay) then self:stamp(role, lastX, lastY, width, color) end
        self:stamp(role, ax, ay, width, color)
        lastX, lastY = xy[i*4+3], xy[i*4+4]
    end
    if lastX then self:stamp(role, lastX, lastY, width, color) end
end

function Painter:each(fn)
    local xy = self.xy
    for i = 0, self.n - 1 do fn(xy[i*4+1], xy[i*4+2], xy[i*4+3], xy[i*4+4], i) end
end

local function cased(p, k, core, casing)
    local cw, kw = 2.5*k, 4.5*k
    p:each(function(ax, ay, bx, by)
        p:line("core", ax, ay, bx, by, cw, core)
        p:line("casing", ax, ay, bx, by, kw, casing)
    end)
    p:joints("dot", cw, core)
    p:joints("back", kw, casing)
end

local WHITE = {1, 1, 1}
local DRAW = {}
-- Thin turquoise core with an opaque dark casing: readable on parchment,
-- forests and the dark minimap of caves.
function DRAW.lisere(p, k) cased(p, k, TURQ, DARK) end
function DRAW.fleches(p, k)
    cased(p, k, TURQ, DARK)
    p:along(34*k, 17*k, function(x, y, angle) p:stamp("arrow", x, y, 11*k, WHITE, 1, angle) end)
end
function DRAW.ariane(p, k)
    p:along(9*k, 4*k, function(x, y)
        p:stamp("back", x, y, 5.5*k, DARK)
        p:stamp("dot", x, y, 3.6*k, WHITE)
    end)
end
-- Soft discs packed along the route form an even glow under a pale core.
function DRAW.neon(p, k)
    local core = {.84, .99, 1}
    p:along(4*k, 0, function(x, y) p:stamp("glow", x, y, 20*k, {.16, .88, 1}, .30) end)
    p:each(function(ax, ay, bx, by) p:line("core", ax, ay, bx, by, 2.4*k, core) end)
    p:joints("dot", 2.4*k, core)
end
function DRAW.tresor(p, k)
    local ink, paper = {.60, .11, .07}, {.96, .89, .71}
    local on, left, dash, gap = true, 7*k, 7*k, 5*k
    p:each(function(ax, ay, bx, by)
        p:line("casing", ax, ay, bx, by, 4*k, paper, .55)
        local dx, dy = bx - ax, by - ay
        local length, s = math.sqrt(dx*dx + dy*dy), 0
        while s < length do
            local step = math.min(left, length - s)
            if on then
                p:line("core", ax + dx*s/length, ay + dy*s/length,
                    ax + dx*(s+step)/length, ay + dy*(s+step)/length, 2.6*k, ink)
            end
            s, left = s + step, left - step
            if left <= 0 then on = not on; left = on and dash or gap end
        end
    end)
end
-- Bright near the character, fading towards the destination.
function DRAW.fondu(p, k)
    local total, lengths = 0, {}
    p:each(function(ax, ay, bx, by, i)
        lengths[i] = math.sqrt((bx-ax)^2 + (by-ay)^2)
        total = total + lengths[i]
    end)
    local walked = 0
    p:each(function(ax, ay, bx, by, i)
        local t = total > 0 and (walked + lengths[i]/2)/total or 0
        walked = walked + lengths[i]
        p:line("core", ax, ay, bx, by, 2.5*k, TURQ, 1 - .65*t)
    end)
end

function Painter:finish()
    local draw = DRAW[style.current.key] or DRAW.lisere
    draw(self, self.size.k)
    for _, pool in pairs(self.pools) do pool:trim() end
end

function Painter:clear()
    self:begin()
    self:finish()
end

-- Destination mark, as {texture = scale}. Rings keep an open centre so the
-- quest giver's ? or ! stays visible; a soft echo widens around calm marks.
local MARKS = {
    lisere = {ring = 1, echo = 1},
    ariane = {diamond = 1, echo = 1},
    neon = {glow = 1.5, echo = .8},
    tresor = {cross = .9},
    fleches = {pin = 1},
    fondu = {ring = .85, disc = .22},
}
local PULSE = {lisere = true, ariane = true, neon = true}

local function markColour(key, file, manual)
    if key == "tresor" then return manual and {.10, .30, .60} or {.60, .11, .07} end
    if key == "fondu" and file == "ring" then return WHITE end
    if key == "neon" and file == "echo" then return manual and {.84, .99, 1} or {1, .93, .63} end
    return manual and TURQ or GOLD
end

function ns.NewRouteMarker(parent, size)
    local marker, parts = {}, {}
    local function part(file)
        if parts[file] then return parts[file] end
        local t = parent:CreateTexture(nil, "OVERLAY", nil, file == "echo" and MARK - 1 or MARK)
        t:SetTexture(MEDIA .. file)
        parts[file] = t
        if file == "echo" and t.CreateAnimationGroup then
            local pulse = t:CreateAnimationGroup()
            pulse:SetLooping("REPEAT")
            local grow = pulse:CreateAnimation("Scale")
            grow:SetScale(1.9, 1.9)
            grow:SetOrigin("CENTER", 0, 0)
            grow:SetDuration(1.6)
            grow:SetSmoothing("OUT")
            local fade = pulse:CreateAnimation("Alpha")
            if fade.SetFromAlpha then fade:SetFromAlpha(.75); fade:SetToAlpha(0) else fade:SetChange(-.75) end
            fade:SetDuration(1.6)
            fade:SetSmoothing("IN")
            marker.pulse = pulse
        end
        return t
    end
    function marker:place(relative, point, x, y, manual)
        local key = style.current.key
        local wanted = MARKS[key] or MARKS.lisere
        for file, t in pairs(parts) do if not wanted[file] then t:Hide() end end
        for file, scale in pairs(wanted) do
            local t = part(file)
            local c = markColour(key, file, manual)
            t:SetVertexColor(c[1], c[2], c[3], file == "glow" and .8 or 1)
            t:SetSize(size*scale, size*scale)
            t:ClearAllPoints()
            -- The pin's tip, at the bottom of its texture, marks the spot.
            if file == "pin" then t:SetPoint("BOTTOM", relative, point, x, y)
            else t:SetPoint("CENTER", relative, point, x, y) end
            t:Show()
        end
        if self.pulse then
            if not PULSE[key] then self.pulse:Stop()
            elseif not self.pulse:IsPlaying() then self.pulse:Play() end
        end
    end
    function marker:hide()
        for _, t in pairs(parts) do t:Hide() end
        if self.pulse then self.pulse:Stop() end
    end
    return marker
end
