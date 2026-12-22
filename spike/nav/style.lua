-- Route themes shared by the world map and the minimap. Their names are
-- the THEME_<key> entries of locale.lua.
local _, ns = ...

local MEDIA = "Interface\\AddOns\\EZpex\\media\\"
local UNDER, OVER, MARK = 1, 2, 4
local MAX_STAMPS = 800 -- along() and tresor spread stamps/dashes out past this, at deep zoom
local atan2 = math.atan2 or math.atan -- WoW runs Lua 5.1; tests may run 5.4
local max, min, sqrt = math.max, math.min, math.sqrt

local TURQ, DARK, GOLD, WHITE = {.36, .93, 1, 1}, {.04, .19, .23, 1}, {1, .80, .30}, {1, 1, 1}
local NEON_CORE, NEON_GLOW = {.84, .99, 1}, {.16, .88, 1}
local NEON_ECHO_QUEST, NEON_ECHO_MANUAL = {1, .93, .63}, {.84, .99, 1}
local TRESOR_INK, TRESOR_PAPER, TRESOR_MANUAL = {.60, .11, .07}, {.96, .89, .71}, {.10, .30, .60}

local THEMES = {
    {key = "lisere"},
    {key = "ariane"},
    {key = "neon"},
    {key = "tresor"},
    {key = "fleches"},
    {key = "fondu"},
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
    return setmetatable({parent = parent, kind = kind, sublevel = sublevel, file = file, used = 0, shown = 0}, Pool)
end
function Pool:take()
    local i = self.used + 1
    self.used = i
    local w = self[i]
    if not w then
        if self.kind == "line" then
            w = self.parent:CreateLine(nil, "OVERLAY", nil, self.sublevel)
            w:SetColorTexture(1, 1, 1, 1)
        else
            w = self.parent:CreateTexture(nil, "OVERLAY", nil, self.sublevel)
            w:SetTexture(MEDIA .. self.file)
        end
        -- Let moving chevrons, lines and joints move together between pixels.
        if w.SetSnapToPixelGrid then w:SetSnapToPixelGrid(false) end
        if w.SetTexelSnappingBias then w:SetTexelSnappingBias(0) end
        self[i] = w
    end
    if i > self.shown then
        w:Show()
    end
    return w
end
function Pool:trim()
    local used, shown = self.used, self.shown
    for i = used + 1, shown do self[i]:Hide() end
    self.shown, self.used = used, 0
end

local function tint(w, c, alpha)
    w:SetVertexColor(c[1], c[2], c[3], alpha or c[4] or 1)
end

local Painter = {}
Painter.__index = Painter

function ns.NewRoutePainter(parent, point, size)
    local p = setmetatable({parent = parent, point = point, size = size, xy = {}, lengths = {}, starts = {}, n = 0}, Painter)
    -- Core lines are created first so their order follows the route.
    p.pools = {
        core = pool(parent, "line", OVER), casing = pool(parent, "line", UNDER),
        dot = pool(parent, "texture", OVER, "disc"), back = pool(parent, "texture", UNDER, "disc"),
        glow = pool(parent, "texture", UNDER, "glow"), arrow = pool(parent, "texture", OVER + 1, "chevron"),
    }
    return p
end

-- scale is the zoom of the canvas the route is drawn on (1 on the minimap):
-- every dimension is divided by it so the route keeps its size on screen.
function Painter:begin(scale)
    self.n = 0
    self.scale = scale and scale > 0 and scale or 1
end

-- Segments are collected first and drawn in finish(), once the whole
-- visible route is known (spacing and fading depend on its length).
function Painter:segment(ax, ay, bx, by, distance)
    local xy, i = self.xy, self.n * 4
    self.starts[self.n] = distance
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

function Painter:measureLengths()
    local xy, lengths, n, total = self.xy, self.lengths, self.n, 0
    for i = 0, n - 1 do
        local j = i * 4
        local dx, dy = xy[j + 3] - xy[j + 1], xy[j + 4] - xy[j + 2]
        local len = sqrt(dx * dx + dy * dy)
        lengths[i] = len
        total = total + len
    end
    return total
end

-- Calls fn(x, y, angle) every `spacing` along the route, carrying the
-- remainder across segments so the rhythm stays regular around bends.
function Painter:along(spacing, offset, fn, needAngle)
    local n = self.n
    if n == 0 then return end
    local xy, lengths = self.xy, self.lengths
    local total = self:measureLengths()
    spacing = max(spacing, total / (MAX_STAMPS - 1))
    if spacing <= 0 then return end
    local need = offset
    for i = 0, n - 1 do
        local j = i * 4
        local ax, ay, bx, by = xy[j + 1], xy[j + 2], xy[j + 3], xy[j + 4]
        if i > 0 and (ax ~= xy[j - 1] or ay ~= xy[j]) then need = offset end
        local length = lengths[i]
        if length > 0 then
            local dx, dy = bx - ax, by - ay
            local inv = 1 / length
            local ux, uy = dx * inv, dy * inv
            local angle = needAngle and atan2(dy, dx) or nil
            local t = need
            while t <= length do
                fn(ax + ux * t, ay + uy * t, angle)
                t = t + spacing
            end
            need = t - length
        end
    end
end

-- Round discs at the vertices fill the notches between straight segments.
function Painter:joints(role, width, color)
    local xy, lastX, lastY = self.xy, nil, nil
    for i = 0, self.n - 1 do
        local j = i * 4
        local ax, ay = xy[j + 1], xy[j + 2]
        if lastX and (lastX ~= ax or lastY ~= ay) then self:stamp(role, lastX, lastY, width, color) end
        self:stamp(role, ax, ay, width, color)
        lastX, lastY = xy[j + 3], xy[j + 4]
    end
    if lastX then self:stamp(role, lastX, lastY, width, color) end
end

function Painter:each(fn)
    local xy = self.xy
    for i = 0, self.n - 1 do
        local j = i * 4
        fn(xy[j + 1], xy[j + 2], xy[j + 3], xy[j + 4], i)
    end
end

local function cased(p, k, core, casing)
    local cw, kw = 2.5 * k, 4.5 * k
    local xy = p.xy
    for i = 0, p.n - 1 do
        local j = i * 4
        local ax, ay, bx, by = xy[j + 1], xy[j + 2], xy[j + 3], xy[j + 4]
        p:line("core", ax, ay, bx, by, cw, core)
        p:line("casing", ax, ay, bx, by, kw, casing)
    end
    p:joints("dot", cw, core)
    p:joints("back", kw, casing)
end

local function stampAlong(p, spacing, offset, role, size, color, alpha, needAngle, role2, size2, color2)
    local n = p.n
    if n == 0 then return end
    local xy, lengths = p.xy, p.lengths
    local total = p:measureLengths()
    spacing = max(spacing, total / (MAX_STAMPS - 1))
    if spacing <= 0 then return end
    local need = offset
    for i = 0, n - 1 do
        local j = i * 4
        local ax, ay, bx, by = xy[j + 1], xy[j + 2], xy[j + 3], xy[j + 4]
        local start = p.starts[i]
        if start then
            need = (offset - start) % spacing
            -- Assign a mark exactly at a bend to the outgoing segment only.
            if spacing - need < 1e-6 then need = 0 end
        elseif i > 0 and (ax ~= xy[j - 1] or ay ~= xy[j]) then
            need = offset
        end
        local length = lengths[i]
        if length > 0 then
            local dx, dy = bx - ax, by - ay
            local inv = 1 / length
            local ux, uy = dx * inv, dy * inv
            local angle = needAngle and atan2(dy, dx) or nil
            local t = need
            local limit = start and length - 1e-6 or length
            while t <= limit do
                local x, y = ax + ux * t, ay + uy * t
                p:stamp(role, x, y, size, color, alpha, angle)
                if role2 then p:stamp(role2, x, y, size2, color2) end
                t = t + spacing
            end
            need = t - length
        end
    end
end

local DRAW = {}
-- Gathering is always directional and remains distinct from the quest/GPS theme.
local HERB, FOREST = {.54, 1, .35}, {.04, .20, .09}
local function gathering(p, k)
    cased(p, k, HERB, FOREST)
    stampAlong(p, 48 * k, 24 * k, "arrow", 13 * k, WHITE, 1, true)
end

function Painter:gatheringDot(x, y, color)
    local pools = self.pools
    if not pools.node then
        pools.border = pool(self.parent, "texture", OVER + 1, "disc")
        pools.node = pool(self.parent, "texture", OVER + 2, "disc")
    end
    local size = (color and 5 or 11) / self.scale
    self:stamp("border", x, y, size + 2 / self.scale, FOREST)
    self:stamp("node", x, y, size, color or GOLD)
end

-- The rest of the hand-in tour: gold and finer than the live route, with
-- chevrons for the direction, whatever the theme.
local TOUR_CASING = {.24, .15, .03, .85}
local function tour(p, k)
    local xy = p.xy
    for i = 0, p.n - 1 do
        local j = i * 4
        p:line("core", xy[j + 1], xy[j + 2], xy[j + 3], xy[j + 4], 1.8 * k, GOLD)
        p:line("casing", xy[j + 1], xy[j + 2], xy[j + 3], xy[j + 4], 3.6 * k, TOUR_CASING)
    end
    stampAlong(p, 60 * k, 30 * k, "arrow", 10 * k, GOLD, 1, true)
end

-- A flight, a boat, or a way not known on foot: faint dots, never a path to walk.
local function ride(p, k)
    stampAlong(p, 14 * k, 7 * k, "dot", 3 * k, GOLD, .6)
end

-- Numbered stop. The frame counters the zoom of the canvas itself, so its
-- text keeps a real font size at any depth.
function ns.NewStopLabel(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(18, 18)
    f:EnableMouse(false)
    local function disc(sublevel, color)
        local t = f:CreateTexture(nil, "OVERLAY", nil, sublevel)
        t:SetTexture(MEDIA .. "disc")
        t:SetPoint("CENTER")
        tint(t, color)
        return t
    end
    local border, fill = disc(MARK + 1, GOLD), disc(MARK + 2, DARK)
    local text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    text:SetDrawLayer("OVERLAY", 7)
    text:SetPoint("CENTER")
    text:SetTextColor(1, 1, 1)
    local label = {frame = f}
    function label:place(x, y, caption, scale)
        scale = scale and scale > 0 and scale or 1
        local size = #caption > 3 and 32 or #caption > 2 and 26 or 18
        border:SetSize(size, size)
        fill:SetSize(size - 3, size - 3)
        text:SetText(caption)
        f:SetScale(1 / scale)
        f:ClearAllPoints()
        f:SetPoint("CENTER", parent, "TOPLEFT", x * scale, y * scale)
        f:Show()
    end
    function label:hide() f:Hide() end
    return label
end

-- Thin turquoise core with an opaque dark casing: readable on parchment,
-- forests and the dark minimap of caves.
function DRAW.lisere(p, k) cased(p, k, TURQ, DARK) end
function DRAW.fleches(p, k)
    cased(p, k, TURQ, DARK)
    stampAlong(p, 34 * k, 17 * k, "arrow", 11 * k, WHITE, 1, true)
end
function DRAW.ariane(p, k)
    stampAlong(p, 9 * k, 4 * k, "back", 5.5 * k, DARK, nil, false, "dot", 3.6 * k, WHITE)
end
-- Soft discs packed along the route form an even glow under a pale core.
function DRAW.neon(p, k)
    stampAlong(p, 4 * k, 0, "glow", 20 * k, NEON_GLOW, .30, false)
    local xy, cw = p.xy, 2.4 * k
    for i = 0, p.n - 1 do
        local j = i * 4
        p:line("core", xy[j + 1], xy[j + 2], xy[j + 3], xy[j + 4], cw, NEON_CORE)
    end
    p:joints("dot", cw, NEON_CORE)
end
function DRAW.tresor(p, k)
    local n = p.n
    if n == 0 then return end
    local xy, lengths = p.xy, p.lengths
    local total = p:measureLengths()
    local dash, gap = 7 * k, 5 * k
    local period = dash + gap
    local minPeriod = total / (MAX_STAMPS - 1)
    if minPeriod > period and period > 0 then
        local factor = minPeriod / period
        dash, gap = dash * factor, gap * factor
    end
    local on, left = true, dash
    local casingW, coreW = 4 * k, 2.6 * k
    for i = 0, n - 1 do
        local j = i * 4
        local ax, ay, bx, by = xy[j + 1], xy[j + 2], xy[j + 3], xy[j + 4]
        if i > 0 and (ax ~= xy[j - 1] or ay ~= xy[j]) then on, left = true, dash end
        p:line("casing", ax, ay, bx, by, casingW, TRESOR_PAPER, .55)
        local length = lengths[i]
        if length > 0 then
            local inv = 1 / length
            local ux, uy = (bx - ax) * inv, (by - ay) * inv
            local s = 0
            while s < length do
                local step = min(left, length - s)
                if on then
                    local s2 = s + step
                    p:line("core", ax + ux * s, ay + uy * s, ax + ux * s2, ay + uy * s2, coreW, TRESOR_INK)
                end
                s, left = s + step, left - step
                if left <= 0 then on = not on; left = on and dash or gap end
            end
        end
    end
end
-- Bright near the character, fading towards the destination.
function DRAW.fondu(p, k)
    local n = p.n
    if n == 0 then return end
    local xy, lengths = p.xy, p.lengths
    local total = p:measureLengths()
    local invTotal = total > 0 and 1 / total or 0
    local walked, w = 0, 2.5 * k
    for i = 0, n - 1 do
        local j = i * 4
        local len = lengths[i]
        local t = (walked + len * 0.5) * invTotal
        walked = walked + len
        p:line("core", xy[j + 1], xy[j + 2], xy[j + 3], xy[j + 4], w, TURQ, 1 - .65 * t)
    end
end

-- kind: "gathering", "tour", "ride", or nil for the quest/GPS route in its theme.
local KINDS = {gathering = gathering, tour = tour, ride = ride}
function Painter:finish(kind)
    if self.n > 0 then
        local draw = KINDS[kind or ""] or DRAW[style.current.key] or DRAW.lisere
        draw(self, self.size.k / (self.scale or 1))
    end
    for _, p in pairs(self.pools) do p:trim() end
end

function Painter:clear()
    self.n = 0
    for _, p in pairs(self.pools) do p:trim() end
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
    if key == "tresor" then return manual and TRESOR_MANUAL or TRESOR_INK end
    if key == "fondu" and file == "ring" then return WHITE end
    if key == "neon" and file == "echo" then return manual and NEON_ECHO_MANUAL or NEON_ECHO_QUEST end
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
    -- scale: the zoom of the canvas, countered like the painter's.
    function marker:place(relative, point, x, y, manual, scale)
        local key = style.current.key
        local s = size / (scale and scale > 0 and scale or 1)
        local wanted = MARKS[key] or MARKS.lisere
        for file, t in pairs(parts) do if not wanted[file] then t:Hide() end end
        for file, ratio in pairs(wanted) do
            local t = part(file)
            local c = markColour(key, file, manual)
            t:SetVertexColor(c[1], c[2], c[3], file == "glow" and .8 or 1)
            t:SetSize(s * ratio, s * ratio)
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
