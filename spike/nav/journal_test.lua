-- lua spike/nav/journal_test.lua <built EZpex directory> [journal.lua to test]
local ns, pack = {}, assert(arg[1], "built EZpex folder required")
GetLocale = function() return "frFR" end
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
-- Every language file loads; only the client's keeps its names.
assert(loadfile(pack .. "/Lang/Names-deDE.lua"))("EZpex", ns)
assert(EZpexLangNames == nil, "another language's names must not stay")
assert(loadfile(pack .. "/Lang/Names-frFR.lua"))("EZpex", ns)
assert(loadfile(pack .. "/journal-data.lua"))("EZpex", ns)
assert(loadfile(pack .. "/services-data.lua"))("EZpex", ns)
assert(loadfile(arg[2] or "spike/nav/journal.lua"))("EZpex", ns)

local db, rows, objects, ready, nextPoints = ns.JournalDB, {}, {}, {}, {}
local level = 22
UnitLevel = function() return level end
C_QuestLog = {
    GetNumQuestLogEntries = function() return #rows end,
    GetInfo = function(i) return rows[i] end,
    GetQuestObjectives = function(id) return objects[id] end,
    ReadyForTurnIn = function(id) return ready[id] end,
    GetNextWaypoint = function(id)
        local p = nextPoints[id]
        if p then return p[1], p[2], p[3] end
    end,
}
local function quest(id)
    return {questID=id}
end
local darkshire = {map=0, x=-10516, y=-1161.2}
local function assertNear(a,b) assert(math.abs(a-b) < 0.1, tostring(a) .. " != " .. tostring(b)) end
local function countQuest(route, id)
    local n = 0
    for _, step in ipairs(route) do if step.questID == id then n = n + 1 end end
    return n
end

-- Real quest records, real Forever map bounds, no waypoint, no C_Map,
-- no supertracking or quest watches. Same quest ID on both sides of +2.
rows = {{isHeader=true}, quest(66), {questID=66}, {questID=7,isHidden=true}}
assert(db.quests[66][2] == 28)
local route, why = ns.JournalPlan(darkshire, 2)
assert(#route == 0 and why:find("écarts de niveau"))
ready[66] = true
route = ns.JournalPlan(darkshire, 2)
assert(#route == 1 and route[1].kind == "turnin")
assert(route[1].title == "Rendre à Greffier Daltry" and route[1].detail == "La légende de Stalvan")
assert(route[1].npc == true and route[1].recipient == nil, "a turn-in's NPC is not flagged for the walk to her floor inside")
local p = route[1].point
assert(p.map == 0 and p.uiMapID == 1431)
assertNear(p.x,-10559.066)
assertNear(p.y,-1124.167)
print(("66, personnage 22, quête 28, seuil +2 : %s (%.1f, %.1f)"):format(route[1].title,p.x,p.y))
ready[66] = false
route = ns.JournalPlan(darkshire, 6)
assert(#route == 1 and route[1].kind == "objective" and route[1].point.uiMapID == 1431)
assert(route[1].npc == (route[1].key == "q66:visit" or nil), "only someone to talk to is flagged as an NPC: " .. route[1].key)
assert(route[1].level == 28 and route[1].quest == "La légende de Stalvan", "the tracker gets the quest and its level")
-- The lower gap is separate: at level 40, a level 28 quest is 12 levels under.
level = 40
assert(#ns.JournalPlan(darkshire, 2) == 1, "no lower limit by default")
assert(#ns.JournalPlan(darkshire, 2, 12) == 1, "a quest exactly at the lower gap counts")
route, why = ns.JournalPlan(darkshire, 2, 11)
assert(#route == 0 and why:find("écarts de niveau"), "a quest under the lower gap waits")
ready[66] = true
route = ns.JournalPlan(darkshire, 2, 0)
assert(#route == 1 and route[1].kind == "turnin", "a ready quest ignores the lower gap")
ready[66] = false
level = 22

-- Forever can leave its completion flag false for a delivery and for item
-- collections whose last line just finished. Verify live data before inferring.
local bags = {}
C_Item = {GetItemCount = function(id) return bags[id] or 0 end}
HaveQuestData = function() return true end
C_QuestLog.GetRequiredMoney = function() return -1 end
objects[66]={}
route=ns.JournalPlan(darkshire,2)
assert(#route==1 and route[1].kind=="turnin","known dialogue delivery should bypass the level cap")
HaveQuestData=function() return false end
assert(#ns.JournalPlan(darkshire,2)==0,"uncached quest mistaken for delivery")
HaveQuestData=function() return true end
C_QuestLog.GetNumQuestObjectives=function() return 1 end
assert(#ns.JournalPlan(darkshire,2)==0,"empty snapshot hid a native objective")
C_QuestLog.GetNumQuestObjectives=nil
C_QuestLog.GetRequiredMoney=function() return 100 end
GetMoney=function() return 50 end
assert(#ns.JournalPlan(darkshire,2)==0,"missing turn-in money")
C_QuestLog.GetRequiredMoney=function() return -1 end
objects[66]=nil
rows,objects[337]={quest(337)},{}
assert(#ns.JournalPlan(darkshire,2)==0,"missing delivery book")
bags[2794]=1
route=ns.JournalPlan(darkshire,2)
assert(#route==1 and route[1].kind=="turnin","book is in the character's bags")
rows,objects[93]={quest(93)},{{type="item",objectID=2251,finished=true,numFulfilled=6,numRequired=6}}
route=ns.JournalPlan(darkshire,2)
assert(#route==1 and route[1].kind=="turnin","Grual can accept six crab legs")
IsQuestSequenced=function() return true end
assert(ns.JournalPlan(darkshire,2)[1].kind~="turnin","sequenced quest can reveal another objective")
IsQuestSequenced=nil
objects[93],objects[337]=nil,nil

-- Real Darkshire stops, with the character on the street at 75,45. Both
-- Grual (93) and Daltry (66, above the level cap) can take a quest now.
-- Sven (164) can too, but is on the opposite side of the zone.
local bounds = db.liveFrames[1431]
local street = {map = 0, uiMapID = 1431, x = bounds[2] + .45 * (bounds[3] - bounds[2]),
    y = bounds[4] + .75 * (bounds[5] - bounds[4])}
ready[93], ready[66], ready[164] = true, true, true
rows = {quest(93), quest(66), quest(56), quest(96139), quest(164)}
route = ns.JournalPlan(street, 2)
local localRecipients = {[93] = "Chef Grual", [66] = "Greffier Daltry"}
for i = 1, 2 do
    local stop = route[i]
    assert(stop.kind == "turnin" and localRecipients[stop.questID] and
        stop.point and stop.point.name == localRecipients[stop.questID],
        ("Darkshire stop %d heads to %s (%s) before both local hand-ins"):format(i, stop.title, stop.detail))
    localRecipients[stop.questID] = nil
end
assert(countQuest(route, 164) == 1, "distant ready hand-in disappeared")
rows = {quest(56), quest(164)}
route = ns.JournalPlan(street, 2)
assert(route[1].questID == 56 and route[1].kind == "objective" and countQuest(route, 164) == 1,
    "a distant ready hand-in should not preempt the local hunting grounds")
ready[93], ready[66], ready[164] = nil, nil, nil

-- Real item/droppers, kill, object, event, talk, cross-continent itinerary,
-- multiple open lines, readiness flags and per-line localized progression.
rows = {quest(6), quest(12), quest(29), quest(62), quest(921)}
level = 60
objects[6] = {{type="item", objectID=182, text="Tête de Garrick", numFulfilled=0, numRequired=1}}
objects[12] = {{type="monster", objectID=95, text="Contrebandier", numFulfilled=15, numRequired=15, finished=true},
               {type="monster", objectID=504, text="Trappeur", numFulfilled=3, numRequired=15}}
objects[29] = {{type="object", objectID=15885, text="Trouver le sanctuaire"}}
objects[62] = {{type="event", text="Explorer la mine"}}
ready[6] = true -- inconsistent incomplete kill/item must remain open
rows[#rows+1] = quest(1090) -- talk to Piznik in Stonetalon
route = ns.JournalPlan(darkshire, 2)
local lastObj, endAt, kinds = {}, {}, {}
for i, step in ipairs(route) do
    if step.kind == "turnin" then
        assert(not endAt[step.questID])
        endAt[step.questID] = i
    else
        assert(not endAt[step.questID], "hand-in precedes a prerequisite")
        lastObj[step.questID] = step
        kinds[step.questID] = step.point and true or kinds[step.questID]
    end
end
for _, row in ipairs(rows) do assert(kinds[row.questID] and endAt[row.questID], tostring(row.questID)) end
assert(countQuest(route,12) == 2 and lastObj[12].title:find("3/15"))
assert(lastObj[12].point.name == db.entities[504][1], "line reordering changed target")
assert(lastObj[6].title:find("0/1") and lastObj[6].point.name == db.entities[103][1])
assert(lastObj[62].point.map == 0 and lastObj[921].point.map == 1)
assertNear(lastObj[62].point.x, -7939.583 + (-10254.166 + 7939.583) * .823)

-- Unknown quest fallback: a waypoint applies only to one open line, then
-- the client can advance the objective on the next actual journal change.
rows, objects = {quest(999900)}, {[999900]={{text="Premier"}, {text="Deuxième"}}}
nextPoints[999900] = {2500, 0.25, 0.50}
CreateVector2D = function(x,y) return {GetXY=function() return x,y end} end
C_Map = {GetWorldPosFromMapPos=function(_,v) return 99,v end}
route = ns.JournalPlan(darkshire,2)
assert(#route == 3 and route[1].point.map == 99 and route[1].point.uiMapID == 2500 and not route[2].point)
objects[999900][1].finished = true
route = ns.JournalPlan(darkshire,2)
assert(route[1].key == "q999900:o2" and route[1].point)
ready[999900] = true
route = ns.JournalPlan(nil,2)
assert(#route == 1 and route[1].kind == "turnin" and route[1].point)

-- The zone quest POI also works when GetNextWaypoint is empty. Its local
-- coordinates use the map queried on Forever, even if the row names a parent.
nextPoints[999900] = nil
GetQuestUiMapID = function() return 1431 end
C_Map = nil
C_QuestLog.GetQuestsOnMap = function(zone)
    assert(zone == 1431)
    return {{questID=999900, mapID=1415, x=0.725, y=0.468}}
end
route = ns.JournalPlan(darkshire,2)
assert(route[1].point.uiMapID == 1431 and route[1].point.map == 0)
assertNear(route[1].point.x,-10559.066)

-- A nearest-neighbour tour would go 12 -> 0 -> 50 from 10. Looking at
-- the full tour places the left-hand stop before its right-hand neighbour.
C_Map = nil
local ids, xs = {700001,700002,700003}, {12,0,50}
rows = {}
db.frames[1] = {0,0,100,0,100}
for i, id in ipairs(ids) do
    db.quests[id] = {"Test", 10, {id}, {}}
    db.entities[id] = {"PNJ", ("1,0,0,%d"):format(xs[i])}
    rows[#rows+1] = quest(id)
    ready[id] = true
end
route = ns.JournalPlan({map=0,x=10,y=0},2)
assert(route[1].point.x == 0 and route[2].point.x == 12 and route[3].point.x == 50)

-- Darkshire, 03.12.2026, positions relative to the character (north, west):
-- ghouls 160 yards away (Totem, hand-in in town), a bronze tube 5000 yards
-- north whose recipient is also in town, and two ready deliveries to the west
-- and north. Over the whole tour, hunting the ghouls on the way back looks
-- shorter, but the player is next to them now.
db.frames[2] = {0,0,10000,0,10000}
local function npc(id, north, west)
    db.entities[id] = {"PNJ " .. id, ("2,0,%s,%s"):format(west / 100, north / 100)}
end
local totem, tube, juice, book = 700011, 700012, 700013, 700014
npc(800001, 151, -49); npc(800002, -22, -19); npc(800003, 5011, 529); npc(800004, -70, -130)
npc(800005, 229, 1269); npc(800006, 2165, 1576)
db.quests[totem] = {"Totem", 10, {800002}, {{1, 800001, 10}}}
db.quests[tube] = {"Tube", 10, {800004}, {{1, 800003, 1}}}
db.quests[juice] = {"Suc", 10, {800005}, {}}
db.quests[book] = {"Livre", 10, {800006}, {}}
objects[totem] = {{type="monster", objectID=800001, numFulfilled=0, numRequired=10}}
objects[tube] = {{type="monster", objectID=800003, numFulfilled=0, numRequired=1}}
objects[juice], objects[book] = {}, {}
ready[juice], ready[book] = true, true
rows = {quest(juice), quest(book), quest(tube), quest(totem)}
route = ns.JournalPlan({map=0,x=0,y=0},2)
assert(route[1].questID == totem and route[1].kind == "objective"
    and route[2].questID == totem and route[2].kind == "turnin",
    ("nearby hunt deferred behind a long trip: %s, %s"):format(route[1].title, route[2].title))
assert(#route == 6 and route[6].questID == tube and route[6].kind == "turnin")

-- Arnaud, 04.12.2026: unchecking quests in the tracker focuses the route on
-- the ones still tracked, hand-ins included. With none tracked, all count.
local watched = {[totem] = true, [juice] = true}
C_QuestLog.GetQuestWatchType = function(id) if watched[id] then return 0 end end
route = ns.JournalPlan({map=0,x=0,y=0},2)
assert(#route == 3 and countQuest(route, totem) == 2 and countQuest(route, juice) == 1,
    "untracked quests must leave the route")
-- Joey, 08.12.2026: the client caps the tracked quests, so an option counts
-- the untracked ones too.
assert(#ns.JournalPlan({map=0,x=0,y=0},2,nil,nil,true) == 6, "the option kept only the tracked quests")
watched = {[tube] = true}
route = ns.JournalPlan({map=0,x=0,y=0},2)
assert(#route == 2 and route[1].questID == tube and route[2].questID == tube, "only the tracked tube")
watched = {}
assert(#ns.JournalPlan({map=0,x=0,y=0},2) == 6, "no tracked quest: every held quest counts")
-- Reddit, 10.12.2026: a skipped quest leaves the route, objectives and
-- hand-in, unless it is the focused one; all skipped says so.
route = ns.JournalPlan({map=0,x=0,y=0},2,nil,nil,nil,{[totem] = true})
assert(#route == 4 and countQuest(route, totem) == 0, "a skipped quest must leave the route")
route = ns.JournalPlan({map=0,x=0,y=0},2,nil,totem,nil,{[totem] = true})
assert(#route == 2 and countQuest(route, totem) == 2, "the focused quest wins over skip")
route, why = ns.JournalPlan({map=0,x=0,y=0},2,nil,nil,nil,{[totem] = true, [juice] = true, [tube] = true, [book] = true})
assert(#route == 0 and why == ns.L.ALL_SKIPPED, "every quest skipped: " .. tostring(why))
-- Prefix name collision: "Loup" must not steal "Loup gris" (by ID or by name).
local wolfQ = 700020
npc(800020, 100, 0); npc(800021, 500, 0); npc(800022, 0, 0)
db.entities[800020][1] = "Loup"
db.entities[800021][1] = "Loup gris"
db.quests[wolfQ] = {"Loups", 10, {800022}, {{1, 800020, 5}, {1, 800021, 5}}}
objects[wolfQ] = {
    {type = "monster", objectID = 800021, text = "Loup gris tués : 0/5", numFulfilled = 0, numRequired = 5},
    {type = "monster", objectID = 800020, text = "Loup tués : 5/5", numFulfilled = 5, numRequired = 5, finished = true},
}
rows = {quest(wolfQ)}
route = ns.JournalPlan({map = 0, x = 0, y = 0}, 2)
assert(route[1].point and route[1].point.name == "Loup gris", "exact objectID must beat prefix substring")
objects[wolfQ][1].objectID, objects[wolfQ][2].objectID = nil, nil
route = ns.JournalPlan({map = 0, x = 0, y = 0}, 2)
assert(route[1].point and route[1].point.name == "Loup gris", "longest localized name must beat shorter prefix")
-- A hidden watched quest must not filter out active untracked quests.
watched = {[700099] = true}
rows = {{questID = 700099, isHidden = true}, quest(wolfQ)}
route = ns.JournalPlan({map = 0, x = 0, y = 0}, 2)
assert(#route > 0 and route[1].questID == wolfQ, "hidden watched quest hid active quests")
C_QuestLog.GetQuestWatchType = nil

-- /ezpex munitions: the nearest vendor of the side and the kind, on the continent.
local vendor, yards = ns.NearestAmmoVendor(darkshire, 1, "A")
assert(vendor and vendor.npc == 227 and vendor.uiMapID == 1431 and yards < 30, "Mabel Solaj sells arrows in Darkshire")
assert(vendor.name == ns.AmmoDB[227][1] and vendor ~= ns.NearestAmmoVendor(darkshire, 1, "A"), "a new point each time")
vendor = ns.NearestAmmoVendor(darkshire, 3, "H")
assert(vendor and ns.AmmoDB[vendor.npc][2] ~= "A", "the Horde is sent to a Horde or neutral vendor")
vendor = ns.NearestAmmoVendor({map = 1, x = 1630, y = -4420}, 1, "H")
assert(vendor and vendor.map == 1 and ns.AmmoDB[vendor.npc][3] % 2 == 1, "an arrow vendor on Kalimdor")
assert(ns.NearestAmmoVendor({map = 36, x = 0, y = 0}, 3, "A") == nil, "no vendor in an instance")
-- /ezpex classe: one trainer per town and class, the starting area's skipped once outgrown.
local goldshire, northshire = {map = 0, x = -9460, y = 62}, {map = 0, x = -8914, y = -133}
local trainer = ns.NearestClassTrainer(northshire, "MAGE", "A", 4)
assert(trainer and trainer.npc == 198 and trainer.z == 89.5, "Khelden Bremen at level 4, with his floor")
trainer = ns.NearestClassTrainer(northshire, "MAGE", "A", 12)
assert(trainer and trainer.npc ~= 198 and ns.ClassTrainerDB[trainer.npc][3] == "MAGE", "outgrown: another mage trainer")
trainer = ns.NearestClassTrainer(goldshire, "MAGE", "A", 12)
assert(trainer.npc == 328, "Zaldimar Wefhellt in Goldshire")
trainer = ns.NearestClassTrainer(goldshire, "WARRIOR", "H", 30)
assert(trainer and ns.ClassTrainerDB[trainer.npc][2] ~= "A", "a Horde warrior is sent to a Horde trainer")
assert(ns.NearestClassTrainer(goldshire, "SHAMAN", "H", 30) == nil, "no Horde shaman trainer in the Eastern Kingdoms")
assert(ns.NearestClassTrainer(goldshire, "MAGE", "A", 12).name == ns.ClassTrainerDB[328][1])
-- /ezpex familiers: the hunters' pet trainers, by side.
local pet, petYards = ns.NearestPetTrainer(goldshire, "A")
assert(pet and pet.npc == 258930 and pet.uiMapID == 1429 and petYards < 60, "Isaac Chan near Goldshire")
pet = ns.NearestPetTrainer({map = 1, x = -2250, y = -350}, "H")
assert(pet and pet.npc == 3688, "Reban Freerunner in Mulgore for the Horde")
pet = ns.NearestPetTrainer({map = 1, x = -2250, y = -350}, "A")
assert(pet and ns.PetTrainerDB[pet.npc][2] ~= "H", "an Alliance hunter is sent to an Alliance trainer")
for id, v in pairs(ns.PetTrainerDB) do
    assert(type(v[1]) == "string" and v[1] ~= "" and v[3] == "HUNTER" and v[4]:match("^%d+,1,"), "pet trainer " .. id)
end
for id, v in pairs(ns.ClassTrainerDB) do
    assert(type(v[1]) == "string" and v[1] ~= "" and v[3]:match("^%u+$"), "trainer " .. id)
end
for id, v in pairs(ns.AmmoDB) do
    assert(type(v[1]) == "string" and v[1] ~= "" and (v[3] == 1 or v[3] == 2 or v[3] == 3), "vendor " .. id)
end
-- Nameplate icons: creatures to defeat and creatures that drop a missing item.
level = 10
rows = {{questID = 7}, {questID = 33}, {questID = 83, isComplete = true}}
objects[7] = {{type = "monster", text = "Vermine kobold : 3/10", numFulfilled = 3, numRequired = 10, finished = false}}
objects[33] = {{type = "item", text = "Viande de loup coriace : 2/8", numFulfilled = 2, numRequired = 8, finished = false}}
local kobolds
for _, step in ipairs(ns.JournalPlan(darkshire, 2)) do if step.questID == 7 and step.kind == "objective" then kobolds = step end end
assert(kobolds and kobolds.have == 3 and kobolds.need == 10 and kobolds.level, "objective progress for the tracker colours")
local targets = ns.QuestTargets()
assert(targets[6] == "kill", "Kobold Vermin to defeat")
for _, wolf in ipairs({299, 69, 704, 705}) do assert(targets[wolf] == "loot", "wolf " .. wolf .. " drops the meat") end
for npc, kind in pairs(targets) do
    assert(kind == "kill" or kind == "loot")
    assert(npc ~= 6 or kind == "kill")
end
local linenSources = 0
for _, npc in ipairs(db.items[1019][2]) do if npc > 0 and targets[npc] then linenSources = linenSources + 1 end end
assert(linenSources == 0, "a quest ready to hand in shows no icon")
objects[33][1].finished, objects[33][1].numFulfilled = true, 8
targets = ns.QuestTargets()
assert(targets[6] == "kill" and targets[299] == nil, "a finished line drops its icons")
objects[7], objects[33] = nil, nil
targets = ns.QuestTargets()
assert(targets[6] == "kill" and targets[299] == "loot", "no lines yet: every goal of the record counts")
targets = ns.QuestTargets({[7] = true})
assert(targets[6] == nil and targets[299] == "loot", "icons hidden for one quest from the tracker menu")
-- The tracker's list: every quest under its log header, with progress, state and the map of its next stop.
rows = {{isHeader = true, title = "Elwynn"}, {questID = 7}, {questID = 33}, {isHeader = true, title = "Westfall"},
    {questID = 83, isComplete = true}}
objects[7] = {{type = "monster", text = "Vermine kobold : 3/10", numFulfilled = 3, numRequired = 10, finished = false}}
objects[33] = {{type = "item", text = "Viande de loup coriace : 8/8", numFulfilled = 8, numRequired = 8, finished = true}}
local list = ns.QuestLogList(goldshire)
local byId = {}
for _, q in ipairs(list) do byId[q.id] = q end
assert(#list == 3 and list[1].id == 7 and list[1].zone == "Elwynn" and byId[83].zone == "Westfall", "log order and headers")
assert(byId[7].title ~= "" and byId[7].level and byId[7].objectives[1].have == 3 and math.abs(byId[7].progress - .3) < .01, "kobolds")
assert(not byId[7].complete and byId[7].mapID and byId[7].distance, "open quest: map and distance of its nearest objective")
assert(byId[33].progress == 1, "every line done")
assert(byId[83].complete and byId[83].handIn and byId[83].progress == 1, "ready: complete, with its hand-in line")
objects[7], objects[33] = nil, nil
-- Wetlands, 11.12.2026: "Understanding Our Present" from Menethil Harbor. The
-- route chooses the Goaz Warder closest to Prospector Whelgar (36.7, 52.0),
-- on a slope no walk reaches; the step carries the other spawns, nearest first.
local function wetlands(u, v) return {map = 0, x = -2147.917 - 2756.25 * v / 100, y = -389.583 - 4135.417 * u / 100} end
level = 31
rows, objects[98216] = {quest(98216)}, {{type = "item", objectID = 279993, text = "Pierre-clé titanesque : 0/1", numFulfilled = 0, numRequired = 1, finished = false}}
route = ns.JournalPlan(wetlands(10.6, 56.1), 2)
local keystone = route[1]
assert(keystone and keystone.kind == "objective" and not keystone.npc, "the keystone is not the first stop")
local chosen = wetlands(36.7, 52.0)
assertNear(keystone.point.x, chosen.x)
assertNear(keystone.point.y, chosen.y)
local spares = keystone.alternates
assert(spares and #spares == 4, "no other Goaz Warders on the step")
-- Spots apart from the chosen one and from each other, nearest first.
local function apart(step, what)
    local kept, last = {step.point}, 0
    for _, s in ipairs(step.alternates) do
        assert(s.map == step.point.map, what .. ": an alternate on another continent")
        for _, k in ipairs(kept) do
            assert((s.x - k.x)^2 + (s.y - k.y)^2 > 25, what .. ": two alternates on one spot")
        end
        local d = (s.x - step.point.x)^2 + (s.y - step.point.y)^2
        assert(d >= last, what .. ": the alternates are not nearest first")
        kept[#kept + 1], last = s, d
    end
end
apart(keystone, "Goaz Warders")
assert(route[2] and route[2].npc and route[2].alternates == nil, "a turn-in carries other spawns")
objects[98216] = nil
-- Quest 1110: five sources of the Rocket Car Parts share each spot. The
-- alternates are other spots, not the chosen one again.
local function needles(u, v) return {map = 1, x = -3966.667 - 2933.333 * v / 100, y = -433.333 - 4400 * u / 100} end
rows, objects[1110] = {quest(1110)}, {{type = "item", objectID = 5798, text = "Pièces de voiture-fusée : 0/30", numFulfilled = 0, numRequired = 30, finished = false}}
route = ns.JournalPlan(needles(77.3, 90.0), 2)
assert(route[1] and route[1].kind == "objective" and route[1].alternates, "no rocket car parts")
apart(route[1], "Rocket Car Parts")
objects[1110] = nil
-- Quest 92679: "talk to" lines are NPCs (aimed inside a house), never another spawn.
level = 9
local function tithe(u, v) return {map = 2991, x = 4956.25 + (1247.917 - 4956.25) * v / 100, y = 4231.25 + (-1331.25 - 4231.25) * u / 100} end
rows, objects[92679] = {quest(92679)}, {
    {type = "monster", text = "Parler à Aamelia Champ-des-Vents", numFulfilled = 0, numRequired = 1, finished = false},
    {type = "monster", text = "Parler à Alvarion Champ-des-Vents", numFulfilled = 0, numRequired = 1, finished = false}}
route = ns.JournalPlan(tithe(50, 80), 2)
local talks = 0
for _, step in ipairs(route) do
    if step.questID == 92679 and step.kind == "objective" then
        talks = talks + 1
        assert(step.npc == true and step.alternates == nil, "someone to talk to walked to another spawn: " .. step.title)
    end
end
assert(talks == 2, "the two people to talk to: " .. talks)
objects[92679] = nil
-- Southshore, 15.12.2026: Polestar kept only the 8 best drop rates of Turtle
-- Meat (Tanaris, the Hinterlands...), not the Snapjaws of Hillsbrad (29 %),
-- so the route went first to Dalaran, 1 000 yd away, to hand in "An Alarming
-- Request". questie_sources.py adds QuestieDB's other droppers.
local hb = assert(db.liveFrames[1424], "no live frame for Hillsbrad")
local function hillsbrad(u, v)
    return {map = hb[1], x = hb[2] + (hb[3] - hb[2]) * v / 100, y = hb[4] + (hb[5] - hb[4]) * u / 100}
end
local hasSnapjaw = false
for _, ref in ipairs(db.items[3712][2]) do hasSnapjaw = hasSnapjaw or ref == 2408 end
assert(hasSnapjaw, "Turtle Meat lacks the Snapjaws of Hillsbrad: run questie_sources.py on the build")
level = 31
rows = {quest(555), quest(92432)}
objects[555] = {
    {type = "item", objectID = 3712, text = "Viande de tortue : 0/10", numFulfilled = 0, numRequired = 10, finished = false},
    {type = "item", objectID = 3713, text = "Epices apaisantes : 0/1", numFulfilled = 0, numRequired = 1, finished = false}}
objects[92432], ready[92432] = {}, true
local southshore = hillsbrad(45.9, 49.8)
route = ns.JournalPlan(southshore, 2)
local first = route[1]
assert(first and first.questID == 555 and first.kind == "objective" and first.point.uiMapID == 1424,
    "Southshore: the first stop is not the turtles of Hillsbrad: " .. tostring(first and first.title))
local yards = math.sqrt((first.point.x - southshore.x)^2 + (first.point.y - southshore.y)^2)
assert(yards < 400, ("the nearest Snapjaw is %.0f yd away"):format(yards))
local modera
for _, step in ipairs(route) do if step.questID == 92432 then modera = step end end
assert(modera and modera.title == "Rendre à Image de l'archimage Modera", "Modera's name in French: " .. tostring(modera and modera.title))
print(("Austrivage, niveau 31 : %s à %.0f yd, puis %s"):format(first.title, yards, modera.title))
-- The hand-in tour: only the ready quest, whatever the focus; a skipped one stays out.
local tourStops = ns.JournalPlan(southshore, 2, nil, 555, false, nil, true)
assert(#tourStops == 1 and tourStops[1].questID == 92432 and tourStops[1].kind == "turnin", "only the ready hand-ins")
local none, reason = ns.JournalPlan(southshore, 2, nil, nil, false, {[92432] = true}, true)
assert(#none == 0 and reason == ns.L.TURNINS_NONE, "a skipped quest stays out of the tour")
objects[555], objects[92432], ready[92432] = nil, nil, nil
rows = {}
level = 22
print("Journal vérifié : seuil, livraisons, progression, cibles, coordonnées, précédences et ordre de la tournée.")
