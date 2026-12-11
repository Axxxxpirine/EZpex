-- lua spike/nav/spawn_test.lua <installed AddOns directory or build>
-- The whole addon (journal, travel, terrain, client, EZpexAPI) on a creature's
-- spawn no walk reaches. Wetlands, 11.12.2026: "Understanding Our Present"
-- from Menethil Harbor; the route chooses the Goaz Warder at 36.7, 52.0, on a
-- slope joined to nothing, and showed "no walk found".
local root=assert(arg[1],"expected installed AddOns directory")
local ns,env=dofile("spike/nav/runtime.lua")(root)
local pending
ns.Path.after=function(fn) pending=fn end
local find, endpoint, asked = ns.Path.Find, nil, {}
ns.Path.Find=function(map,from,target,done,options)
    asked[#asked+1]={from=from,to=target}
    return find(map,from,target,function(points,cost)
        endpoint=points and points[#points] or nil
        done(points,cost)
    end,options)
end
local db=assert(ns.JournalDB)
local bounds=assert(db.frames[1437])
local function vector(x,y) return {GetXY=function() return x,y end} end
local function world(u,v) return bounds[2]+(bounds[3]-bounds[2])*v/100,bounds[4]+(bounds[5]-bounds[4])*u/100 end
env.CreateVector2D=vector
local px,py=world(10.6,56.1)
env.UnitPosition=function() return px,py,nil,0 end
env.UnitLevel=function() return 31 end
env.UnitRace=function() return "Nain","Dwarf",3 end
env.UnitClass=function() return "Chasseur","HUNTER",3 end
env.UnitFactionGroup=function() return "Alliance" end
env.GetLocale=function() return "frFR" end
env.C_Map={
    GetBestMapForUnit=function() return 1437 end,
    GetMapInfo=function(id) return {mapID=id,name="Les Paluns"} end,
    GetWorldPosFromMapPos=function(id,pos)
        if id==1437 then local x,y=pos:GetXY(); return 0,vector(world(x*100,y*100)) end
    end,
}
local row={questID=98216,title="Comprendre notre présent",level=31}
local line={type="item",objectID=279993,text="Pierre-clé titanesque : 0/1",numFulfilled=0,numRequired=1,finished=false}
env.C_QuestLog={
    GetNumQuestLogEntries=function() return 1,1 end,
    GetInfo=function(i) if i==1 then return row end end,
    IsComplete=function() return false end,
    IsOnQuest=function(id) return id==98216 end,
    GetQuestObjectives=function(id) if id==98216 then return {line} end end,
    GetLogIndexForQuestID=function(id) return id==98216 and 1 end,
    IsQuestFlaggedCompleted=function() return false end,
}
env.SlashCmdList={}
local function no() return false end
env.IsShiftKeyDown=no
env.IsControlKeyDown=no
env.IsAltKeyDown=no
env.IsIndoors=no
env.UISpecialFrames={}
local driver,strings=nil,{}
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
function methods:GetMapID() return 1437 end
function methods:GetCanvas() return self end
function methods:GetNormalizedCursorPosition() return .5,.5 end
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
    if not driver then driver=f end
    return f
end
env.WorldMapFrame=object()
env.UIParent=object()
env.Minimap=object()
local function flush()
    local i=0
    while pending do local fn=pending;pending=nil;fn();i=i+1;assert(i<20000) end
end
local function contains(pattern)
    for _,s in ipairs(strings) do if (s.text or ""):find(pattern,1,true) then return true end end
end
local function yards(ax,ay,bx,by) return math.sqrt((ax-bx)^2+(ay-by)^2) end

assert(loadfile(root.."/EZpex/client.lua","t",env))("EZpex",ns)
driver.scripts.OnEvent(driver,"PLAYER_ENTERING_WORLD")
flush()
local chosenX,chosenY=world(36.7,52.0)
local spareX,spareY=world(35.1,51.5)
assert(asked[1] and yards(asked[1].to.x,asked[1].to.y,chosenX,chosenY)<1,"the route no longer chooses the Warder on the slope: the test lost its case")
assert(not contains("Aucun chemin"),"still no walk to the Goaz Warders")
assert(endpoint and yards(endpoint.x,endpoint.y,spareX,spareY)<5,"the walk does not end at the next Warder")
local g=assert(env.EZpexAPI.Guide())
assert(g.destX and yards(g.destX,g.destY,spareX,spareY)<1,"EZpexAPI still points at the spawn no walk reaches")
-- Standing still: no new search.
local searches=#asked
for _=1,12 do driver.scripts.OnUpdate(driver,.5); flush() end
assert(#asked==searches,"searched again standing still: "..(#asked-searches))
-- Off the path, then back on it: the Warder walked to is searched first.
px,py=px+30,py+30
for _=1,8 do driver.scripts.OnUpdate(driver,.25); flush() end
assert(#asked>searches,"leaving the path searched nothing")
local again=asked[searches+1].to
assert(yards(again.x,again.y,spareX,spareY)<1,"after leaving the path, the spawn no walk reaches is searched first again")
g=assert(env.EZpexAPI.Guide())
assert(yards(g.destX,g.destY,spareX,spareY)<1,"after leaving the path, EZpexAPI lost the Warder walked to")
ns.CloseRuntime()
print(("OK: Gardiens de Goaz depuis Menethil, trajet vers 35.1, 51.5 en %d recherches, destination de l'API suivie, %d recherche(s) après un écart"):format(searches,#asked-searches))
