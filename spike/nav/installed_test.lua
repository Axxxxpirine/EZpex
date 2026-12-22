-- Test the shipped addon against its real quest, travel and terrain packs.
-- The simulated character is standing in Darkshire, with no native quest waypoint.
local root=assert(arg[1],"expected installed AddOns directory")
local ns,env=dofile("spike/nav/runtime.lua")(root)
local pending
ns.Path.after=function(fn) pending=fn end
local find, endpoint = ns.Path.Find, nil
ns.Path.Find=function(map,from,target,done,options)
    endpoint=nil
    return find(map,from,target,function(points,cost)
        if points then endpoint=points[#points] end
        done(points,cost)
    end,options)
end
local db=assert(ns.JournalDB)
local bounds=assert(db.frames[1431])
local function vector(x,y) return {GetXY=function() return x,y end} end
local function world(x,y) return bounds[2]+(bounds[3]-bounds[2])*y,bounds[4]+(bounds[5]-bounds[4])*x end
env.CreateVector2D=vector
local px,py=world(.763,.452)
env.UnitPosition=function() return px,py,nil,0 end
env.UnitLevel=function() return 22 end
env.UnitRace=function() return "Nain","Dwarf",3 end
env.UnitClass=function() return "Chasseur","HUNTER",3 end
env.UnitFactionGroup=function() return "Alliance" end
env.GetLocale=function() return "frFR" end
env.C_Map={
    GetBestMapForUnit=function() return 1431 end,
    GetMapInfo=function(id) return {mapID=id,name="Bois de la Pénombre"} end,
    GetWorldPosFromMapPos=function(id,pos)
        if id==1431 then return 0,vector(world(pos:GetXY())) end
    end,
}
local row={questID=66,title="La légende de Stalvan",level=28,isComplete=true}
env.C_QuestLog={
    GetNumQuestLogEntries=function() return 1,1 end,
    GetInfo=function(i) if i==1 then return row end end,
    IsComplete=function(id) return id==66 end,
    IsOnQuest=function(id) return id==66 end,
    GetQuestObjectives=function() return {} end,
    GetLogIndexForQuestID=function(id) return id==66 and 1 end,
    IsQuestFlaggedCompleted=function() return false end,
}
env.SlashCmdList={}
local function no() return false end
env.IsShiftKeyDown=function() return true end
env.IsControlKeyDown=no
env.IsAltKeyDown=no
env.UISpecialFrames={}
local map,driver,track,strings,frames=nil,nil,nil,{},{}
local object
local methods={}
function methods:SetText(s) self.text=s end
function methods:GetText() return self.text end
function methods:RegisterEvent(e) self.events[e]=true end
function methods:RegisterForDrag(button) self.dragButton=button end
function methods:RegisterForClicks() end
function methods:GetParent() return self.parent end
function methods:HookScript(e,fn) self.scripts[e]=fn end
function methods:SetScript(e,fn) self.scripts[e]=fn end
function methods:AddCanvasClickHandler(fn) self.click=fn end
function methods:CreateFontString() local s=object();strings[#strings+1]=s;return s end
function methods:CreateTexture() return object() end
function methods:CreateLine() return object() end
function methods:IsShown() return self.shown end
function methods:Show() self.shown=true end
function methods:Hide() self.shown=false end
function methods:SetShown(s) self.shown=s end
function methods:GetWidth() return 640 end
function methods:GetHeight() return 480 end
function methods:GetFrameLevel() return 2 end
function methods:GetMapID() return 1431 end
function methods:GetCanvas() return self end
function methods:GetNormalizedCursorPosition() return .75,.46 end
local mt={__index=function(_,k)
    if methods[k] then return methods[k] end
    if k:match("^Set") or k:match("Highlight$") or k=="EnableMouse" or k=="EnableMouseWheel" or k=="ClearAllPoints" then
        return function() end
    end
end}
function object() return setmetatable({shown=true,scripts={},events={}},mt) end
env.CreateFrame=function(_,name,parent,template)
    local f=object()
    f.parent=parent
    if template=="BasicFrameTemplateWithInset" then f.TitleText=object() end
    if name then env[name]=f end
    frames[#frames+1]=f
    if not driver then driver=f end
    return f
end
map=object()
env.WorldMapFrame=map
env.UIParent=object()
env.Minimap=object()
local function flush()
    local i=0
    while pending do local fn=pending;pending=nil;fn();i=i+1;assert(i<20000) end
end
local function contains(pattern)
    for _,s in ipairs(strings) do if (s.text or ""):find(pattern,1,true) then return true end end
end
assert(loadfile(root.."/EZpex/client.lua","t",env))("EZpex",ns)
driver.scripts.OnEvent(driver,"PLAYER_ENTERING_WORLD")
flush()
assert(not contains("EZpex · GPS") and contains("Daltry"),"quest 66 did not acquire a database destination")
local launcher=assert(env.EZpexMinimapButton,"minimap launcher missing after login")
launcher.scripts.OnClick(launcher,"LeftButton")
assert(env.EZpexOptionsFrame:IsShown(),"minimap launcher must open the EZpex settings")
launcher.scripts.OnClick(launcher,"LeftButton")
assert(not env.EZpexOptionsFrame:IsShown(),"second click should close settings")
local dragHandle
for _,frame in ipairs(frames) do
    if frame~=launcher and frame.dragButton=="LeftButton" and frame.scripts.OnDragStart and frame.scripts.OnDragStop then dragHandle=frame end
end
assert(dragHandle and dragHandle.scripts.OnClick,"tracker needs a draggable, clickable title")
local function atDaltry()
    return endpoint and endpoint.map==0 and math.abs(endpoint.x+10559.1)<1
        and math.abs(endpoint.y+1124.2)<1
end
assert(atDaltry(),"the walking route did not reach Daltry")
env.SlashCmdList.EZPEX("farm court")
local loop = assert(ns.gatheringLoop)
assert(loop.zone == 1429 and #loop.points == 24 and loop.points[1].map == 0)
assert(math.abs(loop.points[1].x + 9471) < 2 and math.abs(loop.points[1].y - 67) < 2,
    "Elwynn's actual map frame must place the start at Goldshire")
assert(atDaltry(), "displaying a circuit must leave the quest route intact")
local resume=env.EZpexResumeButton
assert(not resume or not resume:IsShown(),"resume button visible without a detour")
assert(map.click(map,"LeftButton"))
flush()
assert(contains("EZpex · GPS"))
assert(ns.gatheringLoop == loop, "a GPS detour must preserve the circuit")
env.SlashCmdList.EZPEX("farm off")
assert(not ns.gatheringLoop)
local pinX,pinY=world(.75,.46)
assert(endpoint and math.abs(endpoint.x-pinX)<1 and math.abs(endpoint.y-pinY)<1,"manual route missed pin")
resume=env.EZpexResumeButton
assert(resume and resume:IsShown() and resume:GetText()=="Reprendre les quêtes","GPS needs a visible resume button")
assert(resume.scripts.OnClick,"resume button has no click action")(resume,"LeftButton")
flush()
assert(not contains("EZpex · GPS") and contains("Daltry"))
assert(atDaltry(),"clicking resume did not restore the route to Daltry")
assert(not resume:IsShown(),"resume button stayed visible after clicking it")
assert(not env.EZpexOptionsFrame or not env.EZpexOptionsFrame:IsShown(),"resuming also opened the settings")
assert(map.click(map,"LeftButton"))
flush()
assert(resume:IsShown(),"a second detour must offer the resume action again")
px,py=pinX,pinY
driver.scripts.OnUpdate(driver,1)
flush()
assert(not contains("EZpex · GPS") and not resume:IsShown(),"arrival must hide the resume action automatically")
env.SlashCmdList.EZPEX("")
assert(env.EZpexOptionsFrame:IsShown(),"settings did not open")
ns.ChangeGap(1)
ns.SetHearth(true)
assert(env.EZpexCharacter.gap==3 and env.EZpexCharacter.hearth)
assert(contains("Écart au-dessus     +3") and contains("Écart en dessous     aucun"),"level gaps shown")
assert(env.EZpexCharacter.gapBelow==false,"no lower gap by default")
ns.ChangeGapBelow(1)
assert(env.EZpexCharacter.gapBelow==false,"raising an unset lower gap keeps it off")
ns.ChangeGapBelow(-1)
assert(env.EZpexCharacter.gapBelow==ns.GAP_BELOW_MAX and contains("Écart en dessous     -"..ns.GAP_BELOW_MAX))
for _=1,ns.GAP_BELOW_MAX+3 do ns.ChangeGapBelow(-1) end
assert(env.EZpexCharacter.gapBelow==0 and contains("Écart en dessous     -0"))
ns.ChangeGapBelow(2)
assert(env.EZpexCharacter.gapBelow==2 and env.EZpexCharacter.gap==3,"the two gaps are independent")
for _=1,ns.GAP_BELOW_MAX do ns.ChangeGapBelow(1) end
assert(env.EZpexCharacter.gapBelow==false and contains("Écart en dessous     aucun"),"past the maximum the lower gap turns off")
assert(env.EZpexCharacter.theme=="lisere" and contains("Style du tracé     Liseré"),"default route theme")
ns.ChangeRouteTheme(-1)
assert(env.EZpexCharacter.theme=="fondu" and contains("Style du tracé     Fondu"),"route theme cycles backwards")
for _=1,6 do ns.ChangeRouteTheme(1); driver.scripts.OnUpdate(driver,1/60) end
ns.ChangeRouteTheme(1)
assert(env.EZpexCharacter.theme=="lisere","route theme cycles back to Liseré")
assert(not env.EZpexCharacter.arrow and not env.EZpexArrowFrame,"the direction arrow is off by default")
env.SlashCmdList.EZPEX("flèche")
driver.scripts.OnUpdate(driver,1/60)
assert(env.EZpexCharacter.arrow and env.EZpexArrowFrame and env.EZpexArrowFrame:IsShown()
    and (function()
        for _,str in ipairs(strings) do if (str.text or ""):match("^%d[%d ]* m$") then return true end end
    end)(),"the arrow shows the walking distance once switched on")
ns.SetArrow(false)
driver.scripts.OnUpdate(driver,1/60)
assert(not env.EZpexArrowFrame:IsShown(),"switching the arrow off hides it")
env.SlashCmdList.EZPEX("diag")
local diag=env.EZpexCharacter.diag
assert(diag and #diag.quests>0 and diag.route and diag.player,
    "the diagnostic keeps the quest log, its conclusions and the route")
for _,q in ipairs(diag.quests) do assert(q.id and q.ready~=nil and q.lines,"diagnostic quest fields") end
assert(diag.shown and diag.shown.title and type(diag.planAge)=="number" and #diag.events>0,
    "the diagnostic keeps the step on screen, the plan's age and the recent events")
-- Follow both hand-ins on real terrain before starting the hunt outside town.
local held = {{questID=56},{questID=96139},{questID=93,isComplete=true},row}
env.C_QuestLog.GetNumQuestLogEntries=function() return #held,#held end
env.C_QuestLog.GetInfo=function(i) return held[i] end
px,py=world(.75,.45)
driver.scripts.OnEvent(driver,"QUEST_LOG_UPDATE")
driver.scripts.OnUpdate(driver,1)
flush()
local grualX,grualY=world(.737,.436)
assert(endpoint and math.abs(endpoint.x-grualX)<1 and math.abs(endpoint.y-grualY)<1,
    "the first locally ready quest must route to Grual")
px,py=grualX,grualY
table.remove(held,3)
driver.scripts.OnEvent(driver,"QUEST_TURNED_IN",93)
driver.scripts.OnUpdate(driver,1)
flush()
assert(atDaltry(),"after handing in to Grual, route to Daltry before leaving Darkshire")

-- Alterac 39.1,93.8: the walk to Modera used to end at the lake (699,-0.9),
-- 1,173 yd away, even though the terrain joins the player to the NPC directly.
held = {{questID=92432,title="Une requête alarmante",level=33,isComplete=true}}
env.C_QuestLog.IsComplete=function(id) return id==92432 end
env.C_QuestLog.IsOnQuest=env.C_QuestLog.IsComplete
env.C_QuestLog.GetLogIndexForQuestID=function(id) return id==92432 and 1 end
env.C_Map.GetBestMapForUnit=function() return 1416 end
env.UnitLevel=function() return 33 end
bounds=db.frames[1416]
px,py=world(.391,.938)
ns.FocusQuest(92432)
flush()
local function atModera()
    return endpoint and math.abs(endpoint.x-401.1)<4 and math.abs(endpoint.y-568.8)<4
end
assert(atModera(),"Alterac: the walk must reach Modera instead of the lake")
assert(not contains("Suivre le passage"),"stale passage caption on the direct walk")
driver.scripts.OnUpdate(driver,4)
flush()
assert(atModera(),"travel refresh lost the walk to Modera")
-- Hillsbrad: beyond 1,500 yd in a straight line, the walk used to end at the
-- lake or at the Silverpine pass (Southshore 50.3,56.7, then north and east).
env.C_Map.GetBestMapForUnit=function() return 1424 end
for _,start in ipairs({{-809.6,-542.9},{-750,-543},{-825,-700},{-900,-300},{0,-700}}) do
    px,py=start[1],start[2]
    ns.TravelEvent("PLAYER_BIND_CHANGED",nil,env.EZpexCharacter.travel)
    ns.FocusQuest(nil)
    ns.FocusQuest(92432)
    flush()
    driver.scripts.OnUpdate(driver,4)
    flush()
    assert(atModera() and not contains("Suivre le passage"),
        ("Hillsbrad %.0f,%.0f: the walk must reach Modera"):format(px,py))
end
ns.FocusQuest(nil)
env.C_Map.GetBestMapForUnit=function() return 1416 end
px,py=world(.391,.938)
-- When the terrain rules out the shortcut, use the original crossing once.
local realFind=ns.Path.Find
for _,failure in ipairs({"offmesh","long"}) do
    local attempts=0
    ns.Path.Find=function(mapID,from,to,done,options)
        if math.abs(to.x-401.1)<4 then
            attempts=attempts+1
            assert(attempts==1,"loop while falling back to the crossing")
            if failure=="offmesh" then return done(nil,"offmesh") end
            return done({from,{map=0,x=3000,y=0},to},6000)
        end
        return realFind(mapID,from,to,done,options)
    end
    ns.TravelEvent("PLAYER_BIND_CHANGED",nil,env.EZpexCharacter.travel)
    ns.FocusQuest(92432)
    flush()
    driver.scripts.OnUpdate(driver,4)
    flush()
    assert(attempts==1 and endpoint and math.abs(endpoint.x-699)<1 and math.abs(endpoint.y+.9)<1
        and contains("Suivre le passage"),"lost the crossing after a "..failure.." shortcut")
end
ns.Path.Find=realFind

-- The hand-in tour on real terrain, from Southshore:
-- the ready quests only, one numbered stop each, walks between them.
local mapID=1416 -- Alterac's map shows Modera, past the edge of Hillsbrad's
env.C_Map.GetWorldPosFromMapPos=function(id,pos)
    local f=db.frames[id]
    local u,v=pos:GetXY()
    return f[1],vector(f[2]+(f[3]-f[2])*v,f[4]+(f[5]-f[4])*u)
end
env.C_Map.GetBestMapForUnit=function() return 1424 end
methods.GetMapID=function() return mapID end
local done={[92432]=true,[93]=true,[56]=true}
held={{questID=92432,title="Une requête alarmante",level=33,isComplete=true},{questID=555,title="Bisque",level=31},
    {questID=93,title="Gâteaux",level=20,isComplete=true}}
env.C_QuestLog.GetNumQuestLogEntries=function() return #held,#held end
env.C_QuestLog.GetInfo=function(i) return held[i] end
env.C_QuestLog.IsComplete=function(id) return done[id]==true end
env.C_QuestLog.IsOnQuest=function() return true end
env.C_QuestLog.GetLogIndexForQuestID=function(id) for i,q in ipairs(held) do if q.questID==id then return i end end end
px,py=-809.6,-542.9
map.shown=true
local segments,places=0,{}
local newLabel,newPainter=ns.NewStopLabel,ns.NewRoutePainter
ns.NewStopLabel=function(parent)
    local label=newLabel(parent)
    local place=label.place
    function label:place(x,y,caption,scale) places[#places+1]=caption place(self,x,y,caption,scale) end
    return label
end
local tours={}
local newTour=ns.NewTour
ns.NewTour=function(...) local t=newTour(...) tours[#tours+1]=t return t end
ns.FocusQuest(nil)
env.EZpexCharacter.focusQuest=nil
local first -- the live walk: the tour's own legs are searched meanwhile
ns.Path.Find=function(mapID,from,to,done,options)
    return realFind(mapID,from,to,function(points,cost)
        if points and from.x==px and from.y==py then first=first or points[#points] end
        done(points,cost)
    end,options)
end
env.SlashCmdList.EZPEX("rendus")
flush()
driver.scripts.OnUpdate(driver,1)
flush()
driver.scripts.OnUpdate(driver,1)
ns.Path.Find=realFind
endpoint=first
assert(atModera() and contains("EZpex · Rendus"),"the tour starts with Modera")
local t=assert(tours[1])
assert(#t.stops==2 and #t.legs==1 and #t.legs[1].pieces>=1,"one leg to Darkshire")
assert(places[1]=="1","the first stop is numbered on the map")
env.EZpexResumeButton.scripts.OnClick(env.EZpexResumeButton,"LeftButton")
flush()
assert(not contains("EZpex · Rendus") and #t.stops==0,"the button leaves the tour")
-- Darkshire: Grual then Daltry, joined by a real walk.
held={{questID=93,title="Gâteaux",level=20,isComplete=true},{questID=66,title="La légende de Stalvan",level=28,isComplete=true}}
done={[93]=true,[66]=true}
mapID=1431
bounds=db.frames[1431]
env.C_Map.GetBestMapForUnit=function() return 1431 end
px,py=world(.76,.45)
places={}
env.SlashCmdList.EZPEX("rendus")
flush()
driver.scripts.OnUpdate(driver,1)
flush()
driver.scripts.OnUpdate(driver,1)
assert(#t.stops==2 and #t.legs==1 and #t.legs[1].pieces==1 and #t.legs[1].pieces[1].points>2,"the walk between the two hand-ins")
assert(#places>=1,"Darkshire's stops are numbered")
-- Silverpine to Ironforge by Southshore's flight master: the walk to him used
-- to go round by the lake too. A failed direct walk falls back to it once.
env.C_Map.GetBestMapForUnit=function() return 1421 end
bounds=db.frames[1421]
px,py=world(.684,.451)
env.EZpexCharacter.travel.taxi={[6]=true,[2]=true,[14]=true,[7]=true}
env.EZpexCharacter.focusQuest=nil
local letters
for id,q in pairs(db.quests) do if q[3][1]==1356 then letters=id break end end
held={{questID=letters,title="Le maître des lettres",level=34,isComplete=true}}
env.C_QuestLog.GetNumQuestLogEntries=function() return #held,#held end
env.C_QuestLog.GetInfo=function(i) return held[i] end
env.C_QuestLog.IsComplete=function(id) return id==letters end
env.C_QuestLog.IsOnQuest=env.C_QuestLog.IsComplete
env.C_QuestLog.GetLogIndexForQuestID=function(id) return id==letters and 1 end
ns.TravelEvent("PLAYER_BIND_CHANGED",nil,env.EZpexCharacter.travel)
ns.RefreshQuestList()
flush()
driver.scripts.OnUpdate(driver,4)
flush()
local function at(x,y) return endpoint and math.abs(endpoint.x-x)<4 and math.abs(endpoint.y-y)<4 end
assert(letters and at(-712,-516) and not contains("Suivre le passage"),"straight to Southshore's flight master")
ns.Path.Find=function(mapID,from,to,done,options)
    if math.abs(to.x+712)<4 then return done(nil,"offmesh") end
    return realFind(mapID,from,to,done,options)
end
ns.TravelEvent("PLAYER_BIND_CHANGED",nil,env.EZpexCharacter.travel)
px=px+1
ns.ToggleTurnIns()
flush()
driver.scripts.OnUpdate(driver,4)
flush()
assert(at(648.9,53) and contains("Suivre le passage"),"no direct walk: the crossing, as before")
ns.ToggleTurnIns()
ns.Path.Find=realFind
flush()
-- Ironforge, 23.12.2026 (57.5, 50.9), IsIndoors false: the walk to Prospector
-- Stormpike stays on the streets (z 502), not on the mountain (z 760). Then
-- the tour goes on to Milton Sheaf (Stormwind) by the flight master.
env.IsIndoors=function() return false end
env.C_Map.GetBestMapForUnit=function() return 1455 end
bounds=db.liveFrames[1455] or db.frames[1455]
held[2]={questID=0,title="Milton",level=30,isComplete=true}
for id,q in pairs(db.quests) do if q[3][1]==1440 then held[2].questID=id break end end
env.C_QuestLog.IsComplete=function(id) return id==letters or id==held[2].questID end
env.C_QuestLog.IsOnQuest=env.C_QuestLog.IsComplete
env.C_QuestLog.GetLogIndexForQuestID=function(id) return id==letters and 1 or id==held[2].questID and 2 end
local walked
if ns.TurnInsActive() then ns.ToggleTurnIns() end
ns.Path.Find=function(mapID,from,to,done,options)
    return realFind(mapID,from,to,function(points,cost)
        if points and from.x==px and from.y==py then walked=walked or points end
        done(points,cost)
    end,options)
end
for _,spot in ipairs({{.575,.509},{.609,.539},{.665,.485}}) do -- a street, then holes in the data
    px,py=world(.30,.60)
    driver.scripts.OnUpdate(driver,1)
    flush()
    px,py=world(spot[1],spot[2])
    walked=nil
    ns.TravelEvent("PLAYER_BIND_CHANGED",nil,env.EZpexCharacter.travel)
    for _=1,3 do driver.scripts.OnUpdate(driver,1) flush() end
    walked=nil
    ns.ToggleTurnIns()
    assert(ns.TurnInsActive() and #t.stops==2,"two hand-ins from Ironforge")
    flush()
    assert(walked,"no walk in Ironforge")
    for _,p in ipairs(walked) do assert(not p.z or p.z<560,("over Ironforge's mountain at %.0f"):format(p.z or 0)) end
    local pieces=t.legs[1].pieces
    assert(#t.legs==1 and #pieces>=3 and pieces[1].points and not pieces[2].walk and pieces[#pieces].points,"walk, flight, walk to Milton")
    for _,p in ipairs(pieces[1].points) do assert(not p.z or p.z<560,"the tour runs over the mountain") end
    ns.ToggleTurnIns()
    flush()
end
ns.Path.Find=realFind
ns.CloseRuntime()
print("OK: installé, rendu hors seuil de la quête 66, détour sur la carte, reprise, réglages")
