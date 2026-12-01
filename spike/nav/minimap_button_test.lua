-- lua spike/nav/minimap_button_test.lua [installed EZpex directory]
local source=arg[1] or "spike/nav"
local function noop() end
local function session(saved)
    local mapSize=160
    local map={scripts={},GetWidth=function() return mapSize end, GetHeight=function() return mapSize end,
        GetCenter=function() return 300,200 end, GetEffectiveScale=function() return 2 end,
        GetFrameLevel=function() return 4 end}
    function map:HookScript(name,fn)
        assert(not self.scripts[name],"minimap event hooked twice")
        self.scripts[name]=fn
    end
    local cursorX,cursorY=600,400
    local env=setmetatable({Minimap=map, UIParent=map, SlashCmdList={}, C_Map={}, EZpexCharacter=saved,
        GameTooltip={Hide=noop}, GetCursorPosition=function() return cursorX,cursorY end,
        math=setmetatable({atan2=math.atan2 or math.atan},{__index=math})},{__index=_G})
    env._G=env
    local widgets,clicks={},0
    local methods={}
    local mt={__index=function(_,k)
        if methods[k] then return methods[k] end
        if k:match("^Set") or k:match("^Register") or k=="EnableMouse" or k=="ClearAllPoints" or k=="AddMaskTexture" then return noop end
    end}
    function methods:SetScript(name,fn) self.scripts[name]=fn end
    function methods:SetPoint(...) self.anchor={...} end
    function methods:RegisterForDrag(button) self.drag=button end
    function methods:CreateTexture() return setmetatable({},mt) end
    methods.CreateMaskTexture=methods.CreateTexture
    function methods:GetWidth() return 32 end
    function methods:GetHeight() return 32 end
    function methods:GetFrameLevel() return 1 end
    function methods:GetName() return self.name end
    function methods:GetParent() return self.parent end
    function env.CreateFrame(kind,name,parent)
        local widget=setmetatable({scripts={},kind=kind,name=name,parent=parent},mt)
        widgets[#widgets+1]=widget
        if name then
            assert(not env[name],"minimap button registered twice")
            env[name]=widget
        end
        return widget
    end
    local ns={JournalPlan=function() return {} end}
    env.GetLocale=function() return "frFR" end
    for _,file in ipairs({"locale.lua","navigation.lua","tracker.lua","minimap.lua","client.lua"}) do
        assert(loadfile(source.."/"..file,"t",env))("EZpex",ns)
    end
    ns.ToggleOptions=function() clicks=clicks+1 end
    ns.UpdateTracker=noop
    local function login()
        for _,w in ipairs(widgets) do
            if w.scripts.OnEvent then w.scripts.OnEvent(w,"PLAYER_ENTERING_WORLD") end
        end
    end
    login()
    local button=assert(env.EZpexMinimapButton,"no EZpex minimap button on player login")
    assert(button.kind=="Button" and button.parent==map and button.drag=="LeftButton")
    login()
    local function offset()
        local a=button.anchor
        assert(a and a[2]==map and a[3]=="CENTER","button should orbit the minimap centre")
        return a[4],a[5]
    end
    local function fire(name,arg)
        if button.scripts[name] then button.scripts[name](button,arg or "LeftButton") end
    end
    local function cursor(x,y) cursorX,cursorY=x,y end
    local function resize(size)
        mapSize=size
        if map.scripts.OnSizeChanged then map.scripts.OnSizeChanged(map,size,size) end
    end
    return offset,fire,cursor,function() return clicks end,resize,button
end

local saved={trackerPosition={x=.3,y=.7}}
local offset,fire,cursor,clicks,resize,button=session(saved)
local startX,startY=offset()
assert(startX>0 and startY<0,"the default position should be on the lower-right rim")
local function click()
    fire("OnMouseDown"); fire("OnMouseUp"); fire("OnClick")
end
click()
assert(clicks()==1,"left click should open settings")
fire("OnMouseDown")
fire("OnDragStart")
cursor(300*2,(200+80)*2)
fire("OnUpdate",1/60)
fire("OnDragStop"); fire("OnMouseUp"); fire("OnClick")
local x,y=offset()
assert(math.abs(x)<0.001 and y>=60 and y<=100,"drag should place the button on the northern edge at this UI scale")
assert(type(saved.minimapAngle)=="number" and saved.trackerPosition.x==.3 and saved.trackerPosition.y==.7)
assert(clicks()==1,"dropping the minimap button must not open settings")
click()
assert(clicks()==2,"the next ordinary click should open settings")
local restored=session(saved)
local restoredX,restoredY=restored()
assert(math.abs(restoredX-x)<.001 and math.abs(restoredY-y)<.001,"reload lost the button angle")
resize(220)
local resizedX,resizedY=offset()
assert(math.abs(resizedX-x)<.001 and math.abs(resizedY-y-30)<.001,
    "minimap resize should preserve the angle and keep the button at the rim")
local collector={}
button.parent=collector
button:SetPoint("LEFT",collector,"LEFT",3,0)
resize(240)
assert(button.anchor[2]==collector,"resizing the minimap moved a button owned by a collector")
local fresh=session({})
local freshX,freshY=fresh()
assert(freshX==startX and freshY==startY,"a different character inherited the custom position")
print("Minimap button: login, click, scaled drag, per-character restore and minimap resize")
