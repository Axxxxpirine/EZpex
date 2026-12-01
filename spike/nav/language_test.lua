-- Load the built addon as each client language would and check that the
-- interface, the journal's names, the guides and the travel captions follow.
-- lua spike/nav/language_test.lua <built AddOns directory>
local root = assert(arg[1], "expected the built AddOns directory")
local runtime = dofile("spike/nav/runtime.lua")
local english
for _, code in ipairs({"enUS", "deDE", "esES", "esMX", "frFR", "koKR", "ptBR", "ruRU", "zhCN", "zhTW", "enGB"}) do
    local ns, env = runtime(root, code)
    local expected = code == "enGB" and "enUS" or code
    assert(ns.Locale == expected, code .. ": interface language " .. tostring(ns.Locale))
    assert(ns.L.RESUME == ns.LocaleTables[expected].RESUME, code .. ": interface texts")
    -- The journal swaps in the language pack's names on its first plan.
    env.C_QuestLog = {GetNumQuestLogEntries = function() return 0, 0 end, GetInfo = function() end}
    env.UnitLevel = function() return 10 end
    ns.JournalPlan({map = 0, x = 0, y = 0}, 2)
    local stalvan = ns.JournalDB.quests[66][1]
    if expected == "enUS" then
        english = english or stalvan
        assert(stalvan == "The Legend of Stalvan", code .. ": English quest name " .. stalvan)
    else
        assert(stalvan ~= english, code .. ": quest name not translated: " .. stalvan)
    end
    assert(not env.EZpexLangNames, code .. ": the names table must be released once applied")
    -- The guide pack of the same language loads on demand.
    assert(env.C_AddOns.LoadAddOn("EZpex_Guides_" .. expected) and #env.EZpexGuideData == 69,
        code .. ": guide pack")
    -- Travel captions are chosen when the planner loads.
    local walk = ns.JourneyPlanner.L["Walk"]
    assert(expected == "enUS" and walk == "Walk" or expected ~= "enUS" and walk ~= "Walk", code .. ": travel caption " .. walk)
    print(("%s  %-28s %s · %s"):format(code, stalvan, ns.L.RESUME, walk))
    ns.CloseRuntime()
end
print("Languages: interface, journal names, guides and travel captions follow the client in 10 languages")
