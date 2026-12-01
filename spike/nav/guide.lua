-- EZpex's read-only consumer of the offline Forever leveling guides.
local _, ns = ...
local empty, byID, activeGuide, rows, labels = {}, nil, nil, nil, nil
local journalSeen = false
local function public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function read(fn, ...)
    if not fn then return end
    local ok, a, b, c = pcall(fn, ...)
    if ok then
        return public(a), public(b), public(c)
    end
end

local function loadGuides()
    if byID then return true end
    if not EZpexGuideData then read(C_AddOns and C_AddOns.LoadAddOn or LoadAddOn, "EZpex_Guides") end
    if not EZpexGuideData then return end
    byID = {}
    for _, g in ipairs(EZpexGuideData) do byID[g.id] = g end
    return true
end

local function localText(text)
    if not text then return end
    return (text:gsub("{(%w+):(%d+)|([^}]*)}", function(kind, id, fallback)
        id = tonumber(id)
        if kind == "area" then return read(C_Map and C_Map.GetAreaInfo, id) or fallback end
        if kind == "spell" then return read(C_Spell and C_Spell.GetSpellName or GetSpellInfo, id) or fallback end
        local info = read(C_Map and C_Map.GetMapInfo, id)
        return info and info.name or fallback
    end))
end

local function includes(list, value)
    if not list then return true end
    for _, item in ipairs(list) do if item == value then return true end end
    return false
end

local function context(pos, saved)
    local _, race = read(UnitRace, "player")
    local _, class = read(UnitClass, "player")
    local faction = read(UnitFactionGroup, "player")
    if (faction ~= "Alliance" and faction ~= "Horde") or not race then return end
    local level = read(UnitLevel, "player")
    if not level or level < 1 then return end
    return {pos=pos, race=race, class=class, faction=faction, level=level, saved=saved,
        zone=read(C_Map and C_Map.GetBestMapForUnit, "player"), quests={},
        journalReady=journalSeen or (read(C_QuestLog and C_QuestLog.GetNumQuestLogEntries) or 0) > 0}
end

local function matches(only, c)
    return not only or (includes(only.races,c.race) and includes(only.classes,c.class)
        and includes(only.factions,c.faction))
end

local function supports(g, c)
    return g and (not g.faction or g.faction == c.faction) and includes(g.races,c.race)
end

local function levels(g, c)
    local f = g.factionLevels and g.factionLevels[c.faction]
    return f and f.min or g.minLevel, f and f.max or g.maxLevel
end

local function recommended(c)
    local best, score
    for _, g in ipairs(EZpexGuideData) do
        if supports(g,c) then
            local lo, hi = levels(g,c)
            -- An in-range chapter first, then the current zone and a recently started chapter.
            local distance = math.max(lo-c.level, c.level-hi, 0)
            local value = distance*1000 + (g.zone == c.zone and 0 or 100) + math.abs(c.level-lo)
            if not score or value < score then best,score = g,value end
        end
    end
    return best
end

function ns.GuideList(player, saved)
    local result, c = {}, context(player,saved)
    if not c or not loadGuides() then return result end
    local selected = byID[saved.guideId] or recommended(c)
    for _, g in ipairs(EZpexGuideData) do
        if supports(g,c) then
            local lo, hi = levels(g,c)
            result[#result+1] = { id=g.id, title=("%d–%d  %s%s"):format(lo, hi, localText(g.title), g == selected and " ✓" or ""), minLevel=lo, maxLevel=hi,
                selected=g == selected }
        end
    end
    table.sort(result, function(a,b)
        if a.minLevel ~= b.minLevel then return a.minLevel < b.minLevel end
        return a.id < b.id
    end)
    return result
end

-- Only the current chapter allocates its step tables. Store an ordinal for each
-- action, including restricted actions, so cursors survive race/class filtering.
local function chapter(g)
    if g == activeGuide then return end
    activeGuide, rows, labels = g, {}, {}
    for s, step in ipairs(g.steps()) do
        local start = #rows+1
        if step.label then labels[step.label] = start end
        for i, goal in ipairs(step.goals) do
            rows[#rows+1] = {step=step, goal=goal, s=s, i=i, start=start, after=start+#step.goals}
        end
    end
end

local function quest(q,c)
    if not c.quests[q] then
        local api = C_QuestLog or empty
        local active = read(api.IsOnQuest,q)
        if active == nil then active = (read(api.GetLogIndexForQuestID,q) or 0) > 0 end
        local raw = active and read(api.GetQuestObjectives,q) or empty
        local objects = {}
        for i, o in ipairs(raw) do
            objects[i] = { type=public(o.type), finished=public(o.finished),
                numRequired=public(o.numRequired), numFulfilled=public(o.numFulfilled) }
        end
        local ready = active and (read(api.ReadyForTurnIn,q) or read(api.IsComplete,q))
        for _, o in ipairs(objects) do
            if (o.type == "item" or o.type == "monster") and not o.finished
                and (o.numFulfilled or 0) < (o.numRequired or 0) then ready = false end
        end
        c.quests[q] = {on=active,done=(c.saved.guideTurnIns and c.saved.guideTurnIns[q])
            or read(api.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted,q),
            ready=ready, objects=objects}
    end
    return c.quests[q]
end

local function fractionLevel(c)
    local max = read(UnitXPMax, "player") or 0
    return c.level + (max > 0 and (read(UnitXP,"player") or 0)/max or 0)
end

local function itemCount(id)
    return read(C_Item and C_Item.GetItemCount or GetItemCount,id) or 0
end

local function skillRank(id)
    local info = id and read(C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID,id)
    return info and info.rank or 0
end

local function knows(id)
    return id and (read(IsPlayerSpell,id) or read(IsSpellKnown,id))
end

local function recordFlights(saved)
    local map = read(GetTaxiMapID)
    local nodes = map and read(C_TaxiMap and C_TaxiMap.GetAllTaxiNodes,map)
    if type(nodes) ~= "table" then return end
    local known = saved.guideFlights or {}
    local states = Enum and Enum.FlightPathState or empty
    for _, node in ipairs(nodes) do
        local id, state = public(node.nodeID),public(node.state)
        if id and (state == (states.Current or 0) or state == (states.Reachable or 1)) then
            known[id] = true
        end
    end
    saved.guideFlights = known
end

local function taxiKnown(id,c)
    return c.saved.guideFlights and c.saved.guideFlights[id]
end

local function comparison(value, op, required)
    return (op == "<" and value < required) or (op == ">" and value > required)
        or (op == "<=" and value <= required) or (op == ">=" and value >= required)
end

local function condition(p,c,index)
    local k, value = p.k, false
    if k == "onquest" then
        for _, id in ipairs(p.q) do if quest(id,c).on then value = true break end end
    elseif k == "turnedin" then value = quest(p.q,c).done
    elseif k == "complete" then value = quest(p.q,c).ready
    elseif k == "available" then
        local q = quest(p.q,c)
        value = not q.on and not q.done and c.level >= (p.minLevel or 0)
            and (not p.parent or quest(p.parent,c).on)
        for _, id in ipairs(p.pre or empty) do if not quest(id,c).done then value = false end end
        for _, id in ipairs(p.closedBy or empty) do
            if quest(id,c).done or quest(id,c).on then value = false end
        end
    elseif k == "level" then value = comparison(p.frac and fractionLevel(c) or c.level,p.op,p.n+(p.frac or 0))
    elseif k == "money" then value = comparison(read(GetMoney) or 0,p.op,p.n)
    elseif k == "has" then value = itemCount(p.item) >= (p.n or 1)
    elseif k == "skill" then value = skillRank(p.skillLine) >= p.n
    elseif k == "knows" then value = knows(p.spell)
    elseif k == "taxi" then value = taxiKnown(p.node,c)
    elseif k == "zone" or k == "subzone" then
        local name = read(k == "zone" and GetRealZoneText or GetSubZoneText)
        value = name and (name == p.name or name == read(C_Map and C_Map.GetAreaInfo,p.area))
    elseif k == "group" then value = read(IsInGroup) or quest(p.q,c).on
    elseif k == "dungeon" then value = c.pos and c.pos.map == p.map or read(IsInGroup)
    elseif k == "rep" then
        local data = read(C_Reputation and C_Reputation.GetFactionDataByID,p.faction)
        value = data and data.reaction and data.reaction >= p.standing
    elseif k == "done" then value = labels[p.label] and index > labels[p.label]
    end
    if p.neg then return not value end
    return value
end

local function allowed(row,c)
    return matches(row.step.only,c) and matches(row.goal.only,c)
end

local function nextAllowed(i,c,dir)
    while rows[i] and not allowed(rows[i],c) do i=i+dir end
    return i
end

local function world(point)
    if not point or point.map then return point end
    local v = read(CreateVector2D,point.x/100,point.y/100)
    if not v then return end
    local map, pos = read(C_Map and C_Map.GetWorldPosFromMapPos,point.uiMapID,v)
    if pos and map then
        local x,y = read(pos.GetXY,pos)
        if x and y then return {map=map,x=x,y=y,z=point.z,uiMapID=point.uiMapID} end
    end
end

local function distance(a,b)
    if not a or not b or a.map ~= b.map then return math.huge end
    return (a.x-b.x)^2+(a.y-b.y)^2
end

local function target(o,c)
    if not o.candidates then
        local p = world(o.point)
        if not p and o.quest and quest(o.quest,c).on then
            local api = C_QuestLog or empty
            local map, x, y = read(api.GetNextWaypoint,o.quest)
            if type(map) == "number" and map > 0 and type(x) == "number" and type(y) == "number"
                and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                p = world({uiMapID=map, x=x*100, y=y*100})
            end
        end
        return p,o.npcName
    end
    local result, name, shortest
    for _, v in ipairs(o.candidates) do
        if (not v.faction or v.faction:find(c.faction:sub(1,1),1,true)) and includes(v.classes,c.class) then
            local point = world(v.point)
            local d = distance(point,c.pos)
            if point and (not shortest or d < shortest) then result,name,shortest = point,v.name,d end
        end
    end
    return result,name
end

local function done(o,c)
    if o.quest then
        local q = quest(o.quest,c)
        if q.done then return true end
        if o.t == "accept" then return q.on end
        if o.t == "turnin" then return false end
        if o.t == "abandon" then return not q.on end
        if o.oi and q.objects[o.oi] then return q.objects[o.oi].finished end
        if q.ready then return true end
    end
    if o.t == "goto" or o.t == "enter" or o.t == "fly" then
        local p = world(o.point)
        local radius = o.t == "goto" and 12 or 35
        return distance(p,c.pos) <= radius^2 and (not p.z or not c.pos.z or math.abs(p.z-c.pos.z) <= radius)
    elseif o.t == "level" then return fractionLevel(c) >= o.level+(o.frac or 0)
    elseif o.t == "collect" or o.t == "buy" or o.t == "auction" then
        return o.item and itemCount(o.item) >= (o.count or 1)
    elseif o.t == "getfp" then return taxiKnown(o.node,c)
    elseif o.t == "train" then return knows(o.spell) or (o.skillLine and skillRank(o.skillLine) >= (o.rank or 1))
    elseif o.t == "sethome" then
        local name = read(GetBindLocation)
        return name and name == localText(o.subject)
    elseif o.t == "equip" then return read(IsEquippedItem,o.item)
    end
end

-- A character who joins halfway through a guide may never have picked up
-- earlier quests. Don't direct them to an impossible hand-in. During preview
-- the current pickup is treated as held so its own next goal stays visible.
local function missingQuest(o,c,pendingPickup)
    return c.journalReady and o.quest and o.t ~= "accept" and o.quest ~= pendingPickup
        and not quest(o.quest,c).on
end

local function seek(i,c,latched,pendingPickup)
    while rows[i] do
        local r = rows[i]
        local skip
        if r.s ~= latched then
            for _, jump in ipairs(r.step.skipto or empty) do
                local dest = labels[jump.to]
                if dest and dest > i and condition(jump.when,c,i) then skip = dest break end
            end
            for _, when in ipairs(r.step.when or empty) do
                if not condition(when,c,i) then skip = skip or r.after break end
            end
        end
        if skip then i = skip
        elseif allowed(r,c) and not missingQuest(r.goal,c,pendingPickup) and not done(r.goal,c) then return i
        else i = i+1 end
    end
    return i
end

local verbs = {accept="Accepter",turnin="Rendre",kill="Tuer",collect="Ramasser",use="Utiliser",
    complete="Terminer",talk="Parler à",interact="Interagir avec",abandon="Abandonner",
    enter="Entrer dans",fly="Prendre un vol vers",getfp="Découvrir le point de vol",sethome="Lier la pierre de foyer",
    train="S’entraîner",vendor="Voir le marchand",cast="Lancer",equip="Équiper",buy="Acheter",
    auction="Acheter à l’hôtel des ventes",die="Rejoindre le cimetière",["goto"]="Rejoindre"}
local function describe(g,i,c)
    local r = rows[i]
    local o = r.goal
    local p, npc = target(o,c)
    local title, detail, subject = nil, {}, o.subject
    if o.t == "accept" or o.t == "turnin" or o.t == "complete" or o.t == "abandon" then subject = o.questName end
    if o.t == "train" or o.t == "vendor" then subject = npc or subject end
    if o.t == "level" then
        title = "Atteindre le niveau "..o.level
        if o.frac then title = title .. (" + %d %%"):format(math.floor(100*o.frac+0.5)) end
    elseif o.t == "note" or o.t == "task" then title = r.step.title or subject
    else title = (verbs[o.t] or o.t) .. (subject and (" " .. subject) or "") end
    if npc and npc ~= subject then detail[#detail+1] = npc end
    local objective = o.quest and o.oi and quest(o.quest,c).objects[o.oi]
    if objective and (objective.numRequired or 0) > 0 then
        detail[#detail+1] = ("%s/%s"):format(objective.numFulfilled or 0,objective.numRequired)
    elseif o.count and o.count > 1 then detail[#detail+1] = "×"..o.count end
    if o.note then detail[#detail+1] = o.note end
    if #detail == 0 then
        detail[1] = o.t == "note" and subject or (o.questName ~= subject and o.questName or r.step.title)
        if detail[1] == title then detail[1] = nil end
    end
    if o.optional then detail[#detail+1] = "Facultatif" end
    return {key=g.id.."/"..r.s.."/"..r.i, title=localText(title), detail=localText(table.concat(detail," · ")),
        point=p, note=localText(r.step.note), questID=o.quest, kind=o.t}
end

local function successor(g,c)
    for _, id in ipairs(g.nextChoices or {g.next}) do
        if supports(byID[id],c) then return byID[id] end
    end
end

local function state(g,saved)
    local cursors = saved.guideCursors or {}
    saved.guideCursors = cursors
    cursors[g.id] = cursors[g.id] or {index=1}
    return cursors[g.id]
end

local function alignWithJournal(s,c)
    if not s.alignPending or not c.journalReady then return end
    s.alignPending = nil
    for i, row in ipairs(rows) do
        local o = row.goal
        if o.quest and allowed(row,c) and o.t ~= "accept" then
            local q = quest(o.quest,c)
            if q.on and ((o.t == "turnin" and q.ready)
                or (o.t ~= "turnin" and not done(o,c))) then
                if seek(i,c,nil) == i then
                    s.index, s.latched = i, nil
                    return
                end
            end
        end
    end
end

local function start(g,c,align)
    c.saved.guideId = g.id
    chapter(g)
    local prior = c.saved.guideCursors and c.saved.guideCursors[g.id]
    local s = state(g,c.saved)
    if align and not prior and c.level >= 4 then s.alignPending = true end
    return s
end

local function current(c)
    local g = byID[c.saved.guideId]
    if supports(g,c) then chapter(g) return g,state(g,c.saved) end
    g = recommended(c)
    if g then return g,start(g,c,true) end
end

function ns.GuideSelect(player,saved,id)
    local c = context(player,saved)
    if not c or not loadGuides() or not supports(byID[id],c) then return false end
    local s = start(byID[id],c,false)
    s.alignPending = nil
    if s.index > #rows then
        s.index, s.review = nextAllowed(#rows,c,-1), true
    end
    return true
end

function ns.GuidePlan(player,saved)
    local c = context(player,saved)
    if not c then return {}, "En attente du personnage." end
    if not loadGuides() then return {}, "Données des guides EZpex indisponibles." end
    local g,s = current(c)
    if not g then return {}, "Aucun guide pour ce personnage." end
    local visited = {}
    while g and not visited[g.id] do
        visited[g.id] = true
        alignWithJournal(s,c)
        if not s.review then s.index = seek(s.index,c,s.latched) end
        if rows[s.index] then
            s.latched = rows[s.index].s
            local plan = {describe(g,s.index,c)}
            local goal = rows[s.index].goal
            local n = seek(s.index+1,c,s.latched,goal.t == "accept" and goal.quest or nil)
            if rows[n] then plan[2] = describe(g,n,c)
            else
                local following = successor(g,c)
                if following then
                    chapter(following)
                    n = seek(1,c,nil)
                    if rows[n] then plan[2] = describe(following,n,c) end
                    chapter(g)
                end
            end
            return plan
        end
        local nextGuide = successor(g,c)
        if nextGuide then
            local old = g.id
            g = nextGuide
            s = start(g,c,false)
            s.previous = old
        else break end
    end
    return {}, "Guide de progression terminé."
end

function ns.GuideMove(player,saved,delta)
    if delta ~= -1 and delta ~= 1 then return false end
    local c = context(player,saved)
    if not c or not loadGuides() then return false end
    local g,s = current(c)
    if not g then return false end
    if delta > 0 and s.index > #rows then return false end
    local n = nextAllowed(s.index+delta,c,delta)
    if n < 1 then
        g = s.previous and byID[s.previous]
        if not supports(g,c) then return false end
        s = start(g,c,false)
        n = nextAllowed(#rows,c,-1)
    end
    s.review = rows[n] and (delta < 0 or s.review) and
        (done(rows[n].goal,c) or missingQuest(rows[n].goal,c)) or nil
    s.index, s.latched, s.alignPending = n, nil, nil
    return true
end

function ns.GuideEvent(event,saved,...)
    if type(saved) ~= "table" then return end
    if event == "QUEST_LOG_UPDATE" or event == "QUEST_ACCEPTED" then journalSeen = true
    elseif event == "QUEST_TURNED_IN" then
        journalSeen = true
        local q = public(...)
        if type(q) == "number" and q > 0 then
            saved.guideTurnIns = saved.guideTurnIns or {}
            saved.guideTurnIns[q] = true
        end
    elseif event == "TAXIMAP_OPENED" then
        recordFlights(saved)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" and activeGuide and saved.guideId == activeGuide.id then
        local unit, _, spell = ...
        local s = state(activeGuide,saved)
        local o = rows[s.index] and rows[s.index].goal
        if public(unit) == "player" and o and o.t == "cast" and o.spell == public(spell) and not s.review then
            s.index = s.index+1
        end
    end
end
