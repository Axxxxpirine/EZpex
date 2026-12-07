-- Run with the optional path to a packaged tracker.lua to test the installed copy.
local source = arg[1] or "spike/nav/tracker.lua"
local function noop() end
local function session(db, width, height)
    local tracker, header
    local parent = {GetWidth=function() return width end, GetHeight=function() return height end}
    local minimap = {}
    local methods = setmetatable({}, {__index=function() return noop end})
    local function widget()
        return setmetatable({scripts={}}, {__index=methods})
    end
    for _,name in ipairs({"SetWidth","SetJustifyH","SetShadowOffset","SetShadowColor","SetText",
        "SetTextColor","SetSize","EnableMouse","RegisterForClicks","SetUserPlaced","SetShown"}) do methods[name]=noop end
    function methods:CreateFontString() return widget() end
    function methods:ClearAllPoints() self.anchor=nil end
    function methods:SetPoint(...) self.anchor={...} end
    function methods:SetScript(name, fn) self.scripts[name]=fn end
    function methods:SetMovable(v) self.movable=v end
    function methods:SetClampedToScreen(v) self.clamped=v end
    function methods:RegisterForDrag(button) self.dragButton=button end
    function methods:StartMoving() assert(self.movable); self.moving=true end
    function methods:StopMovingOrSizing() assert(self.moving); self.moving=false end
    function methods:GetLeft() return self.left end
    function methods:GetTop() return self.top end

    local env = setmetatable({UIParent=parent, Minimap=minimap, GameTooltip={Hide=noop}}, {__index=_G})
    env.CreateFrame=function(kind, name, owner)
        local frame=widget()
        if kind=="Frame" and owner==parent then tracker=frame end
        if kind=="Button" and not name and owner==tracker and not header then header=frame end -- quest lines come after
        return frame
    end
    local ns = {Options=function() return db end}
    env.GetLocale = function() return "frFR" end
    assert(loadfile("spike/nav/locale.lua", "t", env))("EZpex", ns)
    assert(loadfile(source, "t", env))("EZpex", ns)
    local clicks=0
    ns.ToggleOptions=function() clicks=clicks+1 end
    ns.UpdateTracker({title="Quête"})
    local function event(name)
        if header.scripts[name] then header.scripts[name](header,"LeftButton") end
    end
    return tracker, header, event, function() return clicks end, parent, minimap
end

local character = {}
local tracker, header, event, clicks, _, minimap = session(character, 1200, 800)
assert(tracker.anchor[2]==minimap, "the tracker should start under the minimap")
assert(header.dragButton=="LeftButton", "the tracker title must accept left-button drags")
assert(tracker.clamped, "the user must be able to reach the tracker after moving it")
local function click()
    event("OnMouseDown")
    event("OnMouseUp")
    event("OnClick")
end
click()
assert(clicks()==1, "a simple click must open settings")
event("OnMouseDown")
event("OnDragStart")
assert(tracker.moving, "dragging the title must move the tracker")
tracker.left,tracker.top=300,600
event("OnDragStop")
assert(not tracker.moving, "dropping the title must stop the drag")
event("OnMouseUp")
event("OnClick")
assert(clicks()==1, "releasing a drag must not open settings")
assert(character.trackerPosition, "character position was not saved")
click()
assert(clicks()==2, "a normal click immediately after a drag must still work")

local restored, _, _, _, parent = session(character, 1600, 1000)
local a=restored.anchor
assert(a[1]=="TOPLEFT" and a[2]==parent and a[3]=="BOTTOMLEFT", "reload lost the custom anchor")
assert(a[4]==400 and a[5]==750, "reload lost the relative screen position")
local other, _, _, _, _, otherMinimap = session({}, 1600, 1000)
assert(other.anchor[2]==otherMinimap, "another character inherited this position")
print("Tracker: title click, drag, drop, next click, per-character restore after UI resize")
