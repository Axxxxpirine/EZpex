-- Build-time reduction of the local GPL-3.0-only Polestar leveling guides.
-- Run with desktop Lua. Only data callbacks are exposed to the source chunks.
-- lua guide_compile.lua <AddOns> <output folder> [locale, default enUS]
local root, output, locale = assert(arg[1]), assert(arg[2]), arg[3] or "enUS"
local P, names, texts, era, live, taxis = {}, {}, {}, {}, {}, {}
local env = { Polestar = P }
local function source(path, ...)
    return assert(loadfile(root .. "/" .. path, "t", env))(...)
end

P.Names = { AddChunk = function(_, kind, _, _, chunk)
    for id, text in chunk:gmatch("(%d+)\t([^\n]+)") do
        names[kind .. ":" .. id] = text:gsub("%%(%x%x)", function(h) return string.char(tonumber(h,16)) end)
    end
end }
P.RegisterGuideTexts = function(_, _, registered) texts = registered.guides end
P.RegisterMapFrames = function(frames) era = frames.era end
P.RetireGuides = function() end
-- English is the guides' own language; others take Polestar's translations.
if locale ~= "enUS" then
    source("Polestar_" .. locale .. "/Names.lua")
    source("Polestar_" .. locale .. "/Texts.lua")
end
source("Polestar_Guides/MapFrames.lua")
source("Polestar/Nav/TravelData.lua", "Polestar", {Nav = {
    RegisterTravelData = function(data)
        for _, row in ipairs(data.taxi) do taxis[row[1]] = {map=row[2], x=row[3], y=row[4], uiMapID=row[5]} end
    end,
    RegisterCrossings = function(data) live = data.zones end,
}})

-- Stable source output. Serialize only plain data, never upstream runtime code.
local function literal(value)
    if type(value) == "string" then return string.format("%q", value):gsub("\\\n", "\\n") end
    if type(value) ~= "table" then return tostring(value) end
    local entries, keys = {}, {}
    for i, v in ipairs(value) do entries[i] = literal(v) end
    for key in pairs(value) do if type(key) ~= "number" then keys[#keys+1] = key end end
    table.sort(keys)
    for _, key in ipairs(keys) do
        entries[#entries+1] = key .. "=" .. literal(value[key])
    end
    return "{" .. table.concat(entries, ",") .. "}"
end

local function pick(sourceTable, fields)
    local result = {}
    for key in fields:gmatch("%w+") do result[key] = sourceTable[key] end
    return result
end

local function place(goal)
    if not (goal.map and goal.x and goal.y) then return end
    local f = (goal.f == "e" and era or live)[goal.map]
    if not f then
        assert(goal.f ~= "e", "Missing Era frame " .. goal.map)
        return {uiMapID=goal.map, x=goal.x, y=goal.y, z=goal.z}
    end
    return {map=f.c, uiMapID=goal.map, x=tonumber(("%.2f"):format(f.top+(f.bottom-f.top)*goal.y/100)),
            y=tonumber(("%.2f"):format(f.left+(f.right-f.left)*goal.x/100)), z=goal.z}
end

-- Keep each text drawable by the fonts of a client in that language: Latin
-- clients cover Windows-1252, Russian adds Cyrillic, Korean and Chinese have
-- full fonts. Polestar's ruRU texts contain a few arrows and stray Chinese.
local drawable = {}
for c = 0xA0, 0xFF do drawable[c] = true end
for _, c in ipairs({0x152, 0x153, 0x160, 0x161, 0x178, 0x17D, 0x17E, 0x192, 0x2C6, 0x2DC, 0x2013, 0x2014,
    0x2018, 0x2019, 0x201A, 0x201C, 0x201D, 0x201E, 0x2020, 0x2021, 0x2022, 0x2026, 0x2030, 0x2039, 0x203A,
    0x20AC, 0x2122}) do drawable[c] = true end
if locale == "ruRU" then
    for c = 0x400, 0x4FF do drawable[c] = true end
    drawable[0x2116] = true
end
local fullFonts = locale == "koKR" or locale == "zhCN" or locale == "zhTW"
local function fits(text)
    if fullFonts then return true end
    for _, c in utf8.codes(text) do
        if c > 127 and not drawable[c] then return false end
    end
    return true
end

local guides = {}
P.RegisterGuide = function(g)
    if g.category == "Leveling" and g.id:match("^forever/") then guides[#guides+1] = g end
end
for _, part in ipairs({"", "_Alliance", "_Horde"}) do source("Polestar_Guides"..part.."/Guides.lua") end
table.sort(guides, function(a,b) return a.id < b.id end)
local file = assert(io.open(output .. "/Guides.lua", "w"))
file:write("-- Polestar Forever guides, adapted by EZpex. See accompanying LICENSE and source notices.\n",
    "-- Coordinates include Polestar travel data derived in part from Shortest Path Forever,\n",
    "-- Copyright (C) 2026 Cillian Berragan, GPL-3.0-or-later.\n",
    "EZpexGuideData = {}\nlocal G = EZpexGuideData\n")
for _, guide in ipairs(guides) do
    local function token(kind, id, fallback)
        if not id then return fallback end
        local key = kind .. ":" .. id
        local raw = names[key] or fallback or (guide.names or {})[key] or tostring(id)
        -- Area and map names come from the client in its language, as in Polestar.
        if kind == "area" or kind == "zone" or kind == "spell" then
            return "{" .. key .. "|" .. raw .. "}"
        end
        return raw
    end
    local function translate(raw)
        if not raw then return end
        local s = (texts[guide.id] or {})[raw] or raw
        if not fullFonts then s = s:gsub("→", "->") end
        if not fits(s) then s = raw end -- a broken translation: keep the English text
        return (s:gsub("{(%w+):(%d+)}", token))
    end
    local g = pick(guide, "id faction races minLevel maxLevel factionLevels zone next nextChoices")
    g.title = token("zone", guide.zone, guide.zoneName)
    file:write("do\nlocal guide = ", literal(g), "\nG[#G+1] = guide\nfunction guide.steps() return {\n")
    for _, step in ipairs(assert(guide.steps, guide.id)) do
        local s = pick(step, "only when label skipto")
        s.title, s.note = translate(step.title), translate(step.note)
        file:write(literal(s):sub(1,-2), (next(s) and "," or ""), "goals={\n")
        for _, goal in ipairs(step.goals) do
            local o = pick(goal,"t quest oi count optional only item spell level frac skillLine rank node area")
            o.point = place(goal) or (goal.t == "fly" and taxis[goal.node] or nil)
            o.questName = goal.quest and token("quest",goal.quest,goal.title)
            o.npcName = goal.npc and token("npc",goal.npc,goal.npcName or goal.target)
            o.subject = (goal.t == "kill" and o.npcName)
                or (goal.t == "interact" and goal.object and token("object",goal.object,goal.objName))
                or (goal.item and token("item",goal.item,goal.itemName))
                or (goal.spell and token("spell",goal.spell,goal.spellName))
                or translate(goal.text) or (goal.area and token("area",goal.area,goal.location))
                or goal.location or o.npcName or goal.skill or goal.target
            o.note = translate(goal.note)
            if not o.point and goal.candidates then
                local picks = {}
                for _, c in ipairs(goal.candidates) do
                    if c.map == (goal.zone or guide.zone) and c.x and c.y then
                        local target = { point=place(c), classes=c.classes, faction=c.faction,
                                         name=token("npc",c.npc,c.npcName) }
                        picks[#picks+1] = target
                    end
                end
                if #picks>0 then o.candidates = picks end
            end
            file:write(literal(o), ",\n")
        end
        file:write("}},\n")
    end
    file:write("} end\nend\n")
end
assert(#guides > 0, "No leveling guides compiled")
assert(file:close())
