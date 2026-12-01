-- Every language translates every interface text, with the same placeholders.
local ns = {}
GetLocale = function() return "deDE" end
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
local T, base = ns.LocaleTables, ns.LocaleTables.enUS
local function placeholders(text)
    local found = {}
    for p in text:gmatch("%%%a") do found[#found + 1] = p end
    return table.concat(found, " ")
end
local count = 0
for code, strings in pairs(T) do
    for key, text in pairs(base) do
        local translated = strings[key] -- esMX falls back to esES by design
        assert(type(translated) == "string" and translated ~= "", code .. " lacks " .. key)
        assert(placeholders(translated) == placeholders(text),
            ("%s.%s: placeholders %q instead of %q"):format(code, key, placeholders(translated), placeholders(text)))
    end
    for key in pairs(rawget(strings, "MODE_FREE") and strings or {}) do
        assert(base[key], code .. " has an unknown key " .. key)
    end
    count = count + 1
end
assert(count == 10, "expected ten languages, found " .. count)
assert(ns.Locale == "deDE" and ns.L.RESUME == "Quests fortsetzen", "client language picks the table")
GetLocale = function() return "enGB" end
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
assert(ns.Locale == "enUS" and ns.L.RESUME == "Resume quests", "British clients use English")
GetLocale = function() return "itIT" end
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
assert(ns.Locale == "enUS", "an unknown language falls back to English")
assert(ns.Fill(ns.L.G_fly, nil) == "Fly to" and ns.Fill(ns.L.G_fly, "Ratchet") == "Fly to Ratchet")
assert(ns.FormatDistance(1240.4) == "1,240 yd" and ns.FormatDistance(7) == "7 yd")
GetLocale = function() return "frFR" end
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
assert(ns.FormatDistance(1240) == "1 240 m" and ns.Fill(ns.L.G_sethome, nil) == "Lier la pierre de foyer")
GetLocale = function() return "zhCN" end
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
assert(ns.Fill(ns.L.G_sethome, nil) == "绑定炉石" and ns.Fill(ns.L.G_fly, nil) == "飞往")
print("Locales: 10 languages, complete and with matching placeholders")
