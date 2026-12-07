-- The game fonts draw a square for characters they lack. A Latin client's
-- fonts cover Windows-1252, a Russian client's add Cyrillic, and Korean and
-- Chinese clients ship full fonts for their scripts.
-- lua spike/nav/glyph_test.lua [built AddOns directory]
local latin = {}
for c = 0xA0, 0xFF do latin[c] = true end
for _, c in ipairs({0x152, 0x153, 0x160, 0x161, 0x178, 0x17D, 0x17E, 0x192, 0x2C6, 0x2DC, 0x2013, 0x2014,
    0x2018, 0x2019, 0x201A, 0x201C, 0x201D, 0x201E, 0x2020, 0x2021, 0x2022, 0x2026, 0x2030, 0x2039, 0x203A,
    0x20AC, 0x2122}) do latin[c] = true end
local function cyrillic(c) return latin[c] or (c >= 0x400 and c <= 0x4FF) or c == 0x2116 end
local function any() return true end
local ALLOWED = {enUS = latin, deDE = latin, esES = latin, esMX = latin, frFR = latin, ptBR = latin,
    ruRU = cyrillic, koKR = any, zhCN = any, zhTW = any}
local function allows(code, c)
    local rule = ALLOWED[code]
    return c < 128 or (type(rule) == "table" and rule[c]) or (type(rule) == "function" and rule(c))
end

local bad, checked = {}, 0
local function check(code, where, text)
    if not utf8.len(text) then bad[#bad + 1] = where .. " invalid UTF-8" return end
    for _, c in utf8.codes(text) do
        if not allows(code, c) then bad[#bad + 1] = ("%s [%s] U+%04X %s"):format(where, code, c, utf8.char(c)) end
    end
end
local function scan(code, path)
    checked = checked + 1
    local n = 0
    for line in assert(io.open(path)):lines() do
        n = n + 1
        check(code, path .. ":" .. n, (line:gsub("^%s*%-%-.*", ""))) -- comments are never displayed
    end
end

-- Modules: no displayed text of their own any more, only shared punctuation.
for _, name in ipairs({"arrow", "client", "journal", "mapbuttons", "minimap", "nameplates", "navigation", "style", "tracker", "trackermenu", "trackeroptions", "travel"}) do
    scan("enUS", "spike/nav/" .. name .. ".lua")
end
-- Interface texts, each language against its own client's fonts.
local ns = {}
GetLocale = function() return "enUS" end
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
for code, strings in pairs(ns.LocaleTables) do
    for key, text in pairs(strings) do check(code, "locale.lua " .. code .. "." .. key, text) end
    checked = checked + 1
end
-- Packaged data, when a build is given.
if arg[1] then
    scan("enUS", arg[1] .. "/EZpex/journal-data.lua")
    scan("enUS", arg[1] .. "/EZpex/services-data.lua")
    for code in pairs(ALLOWED) do
        if code ~= "enUS" then scan(code, arg[1] .. "/EZpex/Lang/Names-" .. code .. ".lua") end
    end
    local code, n = "enUS", 0
    for line in assert(io.open(arg[1] .. "/EZpex/TravelPlanner.lua")):lines() do
        n = n + 1
        code = line:match("^(%a%a%u%u) = {$") or (line == "}," and "enUS") or code
        check(code, "TravelPlanner.lua:" .. n, (line:gsub("^%s*%-%-.*", "")))
    end
    checked = checked + 1
end
if os.getenv("GLYPH_ALL") then print(table.concat(bad, "\n")) end
assert(#bad == 0, #bad .. " characters missing from the game fonts:\n" .. table.concat(bad, "\n", 1, math.min(#bad, 25)))
print(("Glyphs: %d sources use only characters their client's fonts can draw"):format(checked))
