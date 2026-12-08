-- Round buttons in the world map's top-left corner: the nearest ammunition
-- vendor, the nearest class trainer and, for hunters, the nearest pet trainer
-- become the GPS goal (ns.GoToAmmoVendor, ns.GoToClassTrainer,
-- ns.GoToPetTrainer in client.lua).
local _, ns = ...
local L = ns.L
local unpack = unpack or table.unpack

-- A little smaller than the minimap's buttons, like the map's own corner buttons.
local SIZE, GAP, INSET, SCALE = 31, 2, 4, 0.8
-- The classes that fire arrows or bullets; the others never see the ammo button.
local SHOOTERS = {HUNTER = true, WARRIOR = true, ROGUE = true}
local AMMO_ICONS = {"Interface\\Icons\\INV_Ammo_Arrow_02", "Interface\\Icons\\INV_Ammo_Bullet_02",
    "Interface\\Icons\\INV_Ammo_Arrow_02"}
local CLASS_CIRCLES = "Interface\\TargetingFrame\\UI-Classes-Circles"
local TRAINER_FALLBACK = "Interface\\Icons\\INV_Misc_Book_11"
local PET_ICON = "Interface\\Icons\\Ability_Hunter_BeastTraining"

local holder, ammo, trainer, pet

local function public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function button(name, title, onClick)
    local item = CreateFrame("Button", name, holder)
    item:SetSize(SIZE, SIZE)
    item:RegisterForClicks("LeftButtonUp")
    item:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local back = item:CreateTexture(nil, "BACKGROUND")
    back:SetSize(24, 24)
    back:SetPoint("CENTER")
    back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = item:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER")
    item.Icon = icon
    local ring = item:CreateTexture(nil, "OVERLAY")
    ring:SetSize(50, 50)
    ring:SetPoint("TOPLEFT")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    item:SetScript("OnClick", onClick)
    item:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title)
        GameTooltip:AddLine(L.MAP_CLICK, .85, .77, .55)
        GameTooltip:Show()
    end)
    item:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return item
end

-- Below the buttons Blizzard or another addon keeps in that corner, read
-- each time the map opens (they come and go with options and addons). In
-- screen pixels: those frames need not share the map's scale.
local function edges(frame)
    local scale = frame.GetEffectiveScale and frame:GetEffectiveScale() or 1
    local l, t, b, r = frame:GetLeft(), frame:GetTop(), frame:GetBottom(), frame:GetRight()
    if l and t and b and r then return l * scale, t * scale, b * scale, r * scale end
end
local function cornerBottom(map, container)
    local left, top = edges(container)
    if not left then return 0 end
    local lowest = 0
    local function consider(frame)
        if frame == holder or not (frame.IsShown and frame:IsShown()) or not frame.GetLeft then return end
        local fl, ft, fb, fr = edges(frame)
        -- A small button near the corner, not a frame across the map.
        if fl and fl - left < 50 and fl >= left - 10 and top - ft < 150 and ft <= top + 10
            and fr - fl < 70 and ft - fb < 70 and top - fb > lowest then
            lowest = top - fb
        end
    end
    for _, frame in ipairs(map.overlayFrames or {}) do consider(frame) end
    for _, frame in ipairs({map:GetChildren()}) do consider(frame) end
    for _, frame in ipairs({container:GetChildren()}) do consider(frame) end
    return lowest
end

local function refresh()
    local map = WorldMapFrame
    local container = map.ScrollContainer
    local _, class = UnitClass("player")
    class = public(class)
    ammo:SetShown(SHOOTERS[class] == true)
    pet:SetShown(class == "HUNTER")
    ammo.Icon:SetTexture(AMMO_ICONS[ns.WeaponAmmo and ns.WeaponAmmo() or 3])
    local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if coords then
        trainer.Icon:SetTexture(CLASS_CIRCLES)
        trainer.Icon:SetTexCoord(unpack(coords))
    else
        trainer.Icon:SetTexture(TRAINER_FALLBACK)
        trainer.Icon:SetTexCoord(0, 1, 0, 1)
    end
    holder:ClearAllPoints()
    -- Anchor offsets count in the holder's own scale.
    local pixels = holder.GetEffectiveScale and holder:GetEffectiveScale() or SCALE
    holder:SetPoint("TOPLEFT", container, "TOPLEFT", INSET, -(cornerBottom(map, container) / pixels + INSET))
    holder:SetFrameLevel(container:GetFrameLevel() + 30)
    trainer:ClearAllPoints()
    if ammo:IsShown() then
        trainer:SetPoint("TOPLEFT", ammo, "BOTTOMLEFT", 0, -GAP)
    else
        trainer:SetPoint("TOPLEFT", holder, "TOPLEFT")
    end
    pet:ClearAllPoints()
    pet:SetPoint("TOPLEFT", trainer, "BOTTOMLEFT", 0, -GAP)
end

function ns.InitMapButtons()
    local map = WorldMapFrame
    if holder or not (map and map.ScrollContainer and map.HookScript) then return end
    holder = CreateFrame("Frame", "EZpexMapButtons", map)
    holder:SetSize(SIZE, 3 * SIZE + 2 * GAP)
    holder:SetScale(SCALE)
    ammo = button("EZpexMapAmmoButton", L.MAP_AMMO, function() ns.GoToAmmoVendor() end)
    ammo:SetPoint("TOPLEFT", holder, "TOPLEFT")
    trainer = button("EZpexMapTrainerButton", L.MAP_TRAINER, function() ns.GoToClassTrainer() end)
    pet = button("EZpexMapPetButton", L.MAP_PET, function() ns.GoToPetTrainer() end)
    pet.Icon:SetTexture(PET_ICON)
    map:HookScript("OnShow", refresh)
    if map:IsShown() then refresh() end
end
