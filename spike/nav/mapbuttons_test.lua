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
GetLocale = function() return "frFR" end
assert(loadfile("spike/nav/locale.lua"))("EZpex", ns)
assert(loadfile("spike/nav/mapbuttons.lua"))("EZpex", ns)

ns.InitMapButtons()
ns.InitMapButtons() -- a second call creates nothing more
local holder, ammo, trainer = made.EZpexMapButtons, made.EZpexMapAmmoButton, made.EZpexMapTrainerButton
local pet = made.EZpexMapPetButton
assert(#WorldMapFrame.children == 5 and #holder.children == 3, "one holder only")
WorldMapFrame.shown = true
WorldMapFrame.scripts.OnShow(WorldMapFrame)
-- 52 px of corner buttons (800 - 748), then the inset, in the holder's 0.8 scale.
local a = holder.anchor
assert(a[1] == "TOPLEFT" and a[2] == container and a[4] == 4 and math.abs(a[5] + (52 / 0.8 + 4)) < 1e-9, a[5])
assert(holder.level > container.level, "above the map's pins")
assert(ammo.shown and ammo.Icon.path:find("Bullet"), "a hunter with a gun sees the bullet button")
assert(trainer.Icon.path:find("UI%-Classes%-Circles") and trainer.Icon.coords[2] == .25, "the hunter's class icon")
assert(trainer.anchor[2] == ammo, "the trainer button sits under the ammo button")
assert(pet.shown and pet.anchor[2] == trainer and pet.Icon.path:find("BeastTraining"), "a hunter's pet trainer button")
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
assert(not ammo.shown and trainer.anchor[2] == holder and trainer.Icon.coords[1] == .25)
assert(not pet.shown, "no pet trainer button for a mage")
-- Without the corner's buttons, the holder goes to the corner itself.
first.shown, second.shown = false, false
WorldMapFrame.scripts.OnShow(WorldMapFrame)
assert(math.abs(holder.anchor[5] + 4) < 1e-9)
print("Boutons de la carte : coin libre, icônes de classe, de munitions et des familiers, clics et bulles d'aide")
