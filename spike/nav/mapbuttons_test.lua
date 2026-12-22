-- World map buttons: placed under the corner's buttons, class icon, ammo kind, clicks.
-- lua spike/nav/mapbuttons_test.lua
local ns, made, tooltip = {}, {}, {}
local function frame(kind, name, parent)
    local f = {kind = kind, name = name, parent = parent, shown = true, scripts = {}, children = {}, level = 1,
        left = 0, top = 0, width = 31, height = 31, scale = 1}
    function f:SetSize(w, h) self.width, self.height = w, h end
    function f:SetScale(s) self.scale = s end
    function f:GetEffectiveScale() return self.scale * (self.parent and self.parent:GetEffectiveScale() or 1) end
    function f:SetPoint(...) self.anchor = {...} end
    function f:ClearAllPoints() self.anchor = nil end
    function f:SetFrameLevel(l) self.level = l end
    function f:GetFrameLevel() return self.level end
    function f:SetShown(v) self.shown = v and true or false end
    function f:IsShown() return self.shown end
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:HookScript(k, fn) self.scripts[k] = fn end
    function f:RegisterForClicks() end
    function f:SetHighlightTexture() end
    function f:GetLeft() return self.left end
    function f:GetTop() return self.top end
    function f:GetRight() return self.left + self.width end
    function f:GetBottom() return self.top - self.height end
    function f:GetChildren() return table.unpack(self.children) end
    function f:CreateTexture()
        local t = {}
        function t:SetSize() end
        function t:SetPoint() end
        function t:SetTexture(path) self.path = path end
        function t:SetTexCoord(...) self.coords = {...} end
        function t:SetBlendMode() end
        function t:SetShown(v) self.shown = v end
        return t
    end
    if parent then parent.children[#parent.children + 1] = f end
    if name then made[name] = f end
    return f
end
CreateFrame = frame
WorldMapFrame = frame("Frame", "WorldMapFrame")
WorldMapFrame.shown = false
local container = frame("Frame", nil, WorldMapFrame)
container.left, container.top, container.width, container.height = 100, 800, 1100, 660
WorldMapFrame.ScrollContainer = container
-- The corner already holds two small round buttons, 22 px each, one under the other.
local first = frame("Button", nil, WorldMapFrame)
first.left, first.top, first.width, first.height = 104, 796, 22, 22
local second = frame("Button", nil, WorldMapFrame)
second.left, second.top, second.width, second.height = 104, 770, 22, 22
local wide = frame("Frame", nil, WorldMapFrame) -- a bar across the map is no corner button
wide.left, wide.top, wide.width, wide.height = 100, 800, 900, 20
local class, ammoKind = "HUNTER", 2
UnitClass = function() return "Chasseur", class end
CLASS_ICON_TCOORDS = {HUNTER = {0, .25, .25, .5}, MAGE = {.25, .5, 0, .25}}
GameTooltip = {SetOwner = function() end, SetText = function(_, t) tooltip.title = t end,
    AddLine = function(_, t) tooltip.line = t end, Show = function() end, Hide = function() end}
local clicked = {}
ns.GoToAmmoVendor = function(word) clicked[#clicked + 1] = "ammo" assert(word == nil) end
ns.GoToClassTrainer = function() clicked[#clicked + 1] = "trainer" end
ns.GoToPetTrainer = function() clicked[#clicked + 1] = "pet" end
ns.WeaponAmmo = function() return ammoKind end
local touring, toHandIn = false, 2
ns.TurnInsActive = function() return touring end
ns.CountTurnIns = function() return toHandIn end
ns.ToggleTurnIns = function() touring = not touring and toHandIn > 0 ns.RefreshMapButtons() end
GetLocale = function() return "frFR" end
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
assert(loadfile("spike/nav/mapbuttons.lua"))("EZpex", ns)

ns.InitMapButtons()
ns.InitMapButtons() -- a second call creates nothing more
local holder, ammo, trainer = made.EZpexMapButtons, made.EZpexMapAmmoButton, made.EZpexMapTrainerButton
local pet, farm = made.EZpexMapPetButton, made.EZpexMapFarmButton
assert(#WorldMapFrame.children == 5 and #holder.children == 5, "one holder only")
local turnin = made.EZpexMapTurnInButton
WorldMapFrame.shown = true
WorldMapFrame.scripts.OnShow(WorldMapFrame)
-- 52 px of corner buttons (800 - 748), then the inset, in the holder's 0.8 scale.
local a = holder.anchor
assert(a[1] == "TOPLEFT" and a[2] == container and a[4] == 4 and math.abs(a[5] + (52 / 0.8 + 4)) < 1e-9, a[5])
assert(holder.level > container.level, "above the map's pins")
assert(ammo.shown and ammo.Icon.path:find("Bullet"), "a hunter with a gun sees the bullet button")
assert(trainer.Icon.path:find("UI%-Classes%-Circles") and trainer.Icon.coords[2] == .25, "the hunter's class icon")
assert(turnin.anchor[2] == holder and ammo.anchor[2] == turnin, "the hand-in button on top")
assert(turnin.Icon.path:find("ActiveQuestIcon") and turnin.Active.shown == false)
turnin.scripts.OnEnter(turnin)
assert(tooltip.title == "Rendre toutes les quêtes terminées" and tooltip.line == ns.L.TURNINS_TIP)
turnin.scripts.OnClick(turnin)
assert(touring and turnin.Active.shown and tooltip.line == ns.L.TURNINS_STOP, "lit while the tour is on")
turnin.scripts.OnClick(turnin)
assert(not touring and not turnin.Active.shown)
toHandIn = 0
turnin.scripts.OnEnter(turnin)
assert(tooltip.line == ns.L.TURNINS_NONE)
assert(trainer.anchor[2] == ammo, "the trainer button sits under the ammo button")
assert(pet.shown and pet.anchor[2] == trainer and pet.Icon.path:find("BeastTraining"), "a hunter's pet trainer button")
assert(farm.anchor[2] == pet and farm.Icon.path:find("Herbalism"))
ammo.scripts.OnClick(ammo)
trainer.scripts.OnClick(trainer)
pet.scripts.OnClick(pet)
assert(clicked[1] == "ammo" and clicked[2] == "trainer" and clicked[3] == "pet")
ammo.scripts.OnEnter(ammo)
assert(tooltip.title == "Marchand de munitions le plus proche" and tooltip.line == "Cliquer pour en faire la destination")
trainer.scripts.OnEnter(trainer)
assert(tooltip.title == "Maître de classe le plus proche")
pet.scripts.OnEnter(pet)
assert(tooltip.title == "Maître des familiers le plus proche")

-- A mage fires no ammunition: the trainer button takes the top place.
class, ammoKind = "MAGE", 3
WorldMapFrame.scripts.OnShow(WorldMapFrame)
assert(not ammo.shown and trainer.anchor[2] == turnin and trainer.Icon.coords[1] == .25)
assert(not pet.shown, "no pet trainer button for a mage")
assert(farm.anchor[2] == trainer, "gathering is available to every class")
-- Without the corner's buttons, the holder goes to the corner itself.
first.shown, second.shown = false, false
WorldMapFrame.scripts.OnShow(WorldMapFrame)
assert(math.abs(holder.anchor[5] + 4) < 1e-9)

local db, draws = {farm = "bad", farmHidden = "bad"}, 0
local function draw() draws = draws + 1 end
ns.JournalDB = {frames = {[1429] = {0, -7939.583, -10254.166, 1535.417, -1935.417}}}
ns.InitGathering(db, draw)
assert(not ns.gatheringLoop and not db.farm)
local id = 1431
function WorldMapFrame:GetMapID() return id end
function WorldMapFrame:SetMapID(value) id = value end
farm.scripts.OnClick(farm, "LeftButton")
local short = ns.gatheringLoop
assert(id == 1429 and db.farm == "short" and tooltip.line == ns.L.FARM_CLICK)
assert(#short.points == 24 and #short.nodes == 64 and draws == 1)
assert(short.points[1].x == short.points[24].x and short.points[1].y == short.points[24].y)
assert(math.abs(short.points[1].x + 9471) < 2 and math.abs(short.points[1].y - 67) < 2, "Goldshire")
local view
OpenMapAPI = {major = 1, IsStitched = function() return true end,
    WorldFromMap = function(zone, u, v) assert(zone == 1429) return .3 + .1*u, .4 + .1*v end,
    ShowWorld = function(u, v, zoom) view = {u, v, zoom} return true end}
farm.scripts.OnClick(farm, "LeftButton")
local long = ns.gatheringLoop
assert(db.farm == "long" and #long.points == 55 and #long.nodes == 136)
assert(view and math.abs(view[1] - (.3 + .1*589/1002)) < .00001 and view[3] > 10)
assert(long.points[28].u == 747/1002 and long.points[28].v == 486/668, "bridge on the way east")
assert(long.points[55].u == short.points[1].u and long.points[55].v == short.points[1].v)
farm.scripts.OnClick(farm, "LeftButton")
assert(not db.farm and not ns.gatheringLoop)

local radios, filters = {}, {}
MenuUtil = {CreateContextMenu = function(owner, generate)
    local root = {CreateTitle = function() end, CreateDivider = function() end}
    function root:CreateRadio(label, checked, click) radios[label] = {checked, click} end
    function root:CreateCheckbox(label, checked, click) filters[label:sub(11, -3)] = {checked, click} end
    generate(owner, root)
end}
farm.scripts.OnClick(farm, "RightButton")
assert(radios[ns.L.FARM_OFF][1]())
radios[ns.L.FARM_SHORT][2]()
assert(radios[ns.L.FARM_SHORT][1]())
filters.Cuivre[2]()
assert(not filters.Cuivre[1]() and filters.Pacifique[1]() and #ns.gatheringLoop.nodes == 36)
ns.InitGathering(db, draw)
assert(#ns.gatheringLoop.nodes == 36, "character preferences survive login")
for _, herb in ipairs({"Pacifique", "Terrestrine", "Feuillargent"}) do filters[herb][2]() end
assert(#ns.gatheringLoop.nodes == 0 and #ns.gatheringLoop.points == 24, "line alone")
filters.Cuivre[2]()
assert(#ns.gatheringLoop.nodes == 28)
print("World map buttons, Elwynn loops and per-character resource filters")
