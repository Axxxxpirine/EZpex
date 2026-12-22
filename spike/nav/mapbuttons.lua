-- Round buttons in the world map's top-left corner: the nearest ammunition
-- vendor, the nearest class trainer and, for hunters, the nearest pet trainer
-- become the GPS goal (ns.GoToAmmoVendor, ns.GoToClassTrainer,
-- ns.GoToPetTrainer in client.lua). The herb button toggles a separate loop.
-- The question mark, on top, toggles the tour of the quests to hand in.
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

local holder, turnin, ammo, trainer, pet, farm

-- Elwynn routes, in the 1002 x 668 coordinate grid of the original map.
-- Both leave Goldshire to the north and share the western and southern legs.
local west = {
    {424,442}, {429,408}, {412,382}, {407,358}, {372,380}, {350,388}, {321,380}, {305,394},
    {293,416}, {305,444}, {326,450}, {350,450}, {356,472}, {388,483}, {399,504}, {422,529},
    {432,562}, {467,566}, {504,562}, {516,540},
}
local returns = {
    short = {
        {508,497}, {474,495}, {444,477}, {424,442},
    },
    long = {
        {551,542}, {584,524}, {609,518}, {629,524}, {662,533}, {696,532}, {731,520}, {747,486},
        {774,506}, {809,527}, {852,542}, {885,530}, {876,481}, {867,437}, {859,408}, {830,379},
        {808,375}, {786,401}, {773,441}, {745,441}, {721,438}, {705,420}, {674,411}, {645,424},
        {622,407}, {616,367}, {590,380}, {575,405}, {596,436}, {588,458}, {543,472}, {508,467},
        {475,465}, {450,459}, {424,442},
    },
}

-- Possible spawns within 19 grid units of either route, grouped by return leg.
-- Source: https://playfulls.com/professions/zones/elwynn-forest
local resources = {
    {key = "ROOT", color = "cd9cff",
        both = {
            {284,432}, {291,389}, {309,371}, {502,567}, {507,573}, {509,563}, {515,542},
        },
        short = {
            {507,494},
        },
        long = {
            {558,546}, {575,526}, {588,377}, {589,527}, {796,502}, {822,361}, {830,533}, {845,542},
            {852,391}, {860,537},
        },
    },
    {key = "BLOOM", color = "fffdea",
        both = {
            {352,388}, {358,464}, {400,510}, {410,359}, {429,408}, {439,474}, {463,577}, {491,556},
        },
        short = {
            {469,497},
        },
        long = {
            {555,537}, {602,502}, {622,417}, {625,388}, {630,520}, {640,426}, {642,437}, {659,522},
            {665,422}, {685,544}, {707,410}, {772,510}, {790,390}, {790,536}, {861,407}, {862,436},
            {873,475}, {886,515}, {886,542},
        },
    },
    {key = "LEAF", color = "87fd8c",
        both = {
            {303,445}, {308,383}, {315,446}, {329,363}, {342,387}, {350,448}, {352,473}, {370,387},
            {392,486}, {399,356}, {402,499}, {412,383}, {414,347}, {415,369}, {424,530}, {429,561},
            {472,564}, {499,540}, {529,534},
        },
        long = {
            {509,462}, {539,471}, {563,446}, {577,402}, {605,437}, {607,408}, {618,528}, {629,361},
            {645,418}, {665,540}, {674,400}, {708,422}, {736,450}, {754,506}, {774,422}, {791,519},
            {806,363}, {813,537}, {842,379}, {859,554}, {874,488}, {875,433}, {876,525}, {895,532},
        },
    },
    {key = "COPPER", color = "ff893c",
        both = {
            {282,399}, {301,402}, {315,377}, {344,484}, {383,475}, {390,522}, {401,531}, {402,525},
            {404,521}, {407,534}, {407,538}, {408,548}, {409,516}, {410,350}, {412,553}, {415,530},
            {417,514}, {418,520}, {418,536}, {420,525}, {502,566}, {513,539}, {515,559},
        },
        short = {
            {438,494}, {455,484}, {475,492}, {505,494}, {521,510},
        },
        long = {
            {514,452}, {541,549}, {559,542}, {564,529}, {574,380}, {575,526}, {595,526}, {598,518},
            {602,436}, {604,426}, {608,353}, {615,362}, {623,350}, {624,424}, {725,435}, {741,517},
            {746,422}, {789,504}, {805,534}, {827,367}, {836,538}, {855,544}, {859,529}, {871,403},
            {615,350}, {621,359},
        },
    },
}

local ELWYNN = 1429
local labels = {short = L.FARM_SHORT, long = L.FARM_LONG, off = L.FARM_OFF}
local db, redraw

-- Convert once on selection. The artwork uses the Classic frame, like frame 0
-- in journal.lua. The same world points work on OpenMap and the minimap.
local function rebuild()
    ns.gatheringLoop = nil
    local key = db.farm
    if not returns[key] then return end
    local frame = ns.JournalDB.frames[ELWYNN]
    if not frame then return end
    local loop = {zone = ELWYNN, points = {}, nodes = {}}
    local function append(list, raw, color)
        if not raw then return end
        for _, pair in ipairs(raw) do
            local u, v = pair[1] / 1002, pair[2] / 668
            list[#list + 1] = {map = frame[1], x = frame[2] + v * (frame[3] - frame[2]),
                y = frame[4] + u * (frame[5] - frame[4]), u = u, v = v, color = color}
        end
    end
    append(loop.points, west)
    append(loop.points, returns[key])
    local start = loop.points[1]
    loop.minX, loop.maxX, loop.minY, loop.maxY = start.x, start.x, start.y, start.y
    for _, p in ipairs(loop.points) do
        loop.minX, loop.maxX = math.min(loop.minX, p.x), math.max(loop.maxX, p.x)
        loop.minY, loop.maxY = math.min(loop.minY, p.y), math.max(loop.maxY, p.y)
    end
    for _, res in ipairs(resources) do
        if not db.farmHidden[res.key] then
            local rgb = {}
            for byte in res.color:gmatch("..") do rgb[#rgb + 1] = tonumber(byte, 16) / 255 end
            append(loop.nodes, res.both, rgb)
            append(loop.nodes, res[key], rgb)
        end
    end
    ns.gatheringLoop = loop
end

function ns.InitGathering(settings, draw)
    db, redraw = settings, draw
    if not returns[db.farm] then db.farm = nil end
    if type(db.farmHidden) ~= "table" then db.farmHidden = {} end
    rebuild()
end

-- OpenMap can already have Elwynn underneath the view while the circuit is
-- off screen. Fit the selected loop with room for the map controls.
local function showCircuit(loop)
    local map = WorldMapFrame
    if not (map and map:IsShown() and map.GetMapID) or (InCombatLockdown and InCombatLockdown()) then return end
    local api = OpenMapAPI
    if api and api.major == 1 and api.WorldFromMap and api.ShowWorld and api.IsStitched() then
        local frame = ns.JournalDB.frames[loop.zone]
        local width, height = frame[4] - frame[5], frame[2] - frame[3]
        local l, t = api.WorldFromMap(loop.zone, (frame[4] - loop.maxY) / width, (frame[2] - loop.maxX) / height)
        local r, b = api.WorldFromMap(loop.zone, (frame[4] - loop.minY) / width, (frame[2] - loop.minX) / height)
        if l and r and r > l and b > t then
            if api.ShowWorld((l+r)/2, (t+b)/2, .75 / math.max(r-l, b-t)) then return end
        end
    end
    if map:GetMapID() == loop.zone then return end
    if C_Map and C_Map.OpenWorldMap then pcall(C_Map.OpenWorldMap, loop.zone)
    elseif map.SetMapID then pcall(map.SetMapID, map, loop.zone) end
end

function ns.SelectGathering(key)
    if not db then return end
    if key == "" then key = db.farm == "short" and "long" or (db.farm == "long" and "off" or "short") end
    if not labels[key] then return end
    db.farm = returns[key] and key or nil
    rebuild()
    if ns.gatheringLoop then showCircuit(ns.gatheringLoop) end
    redraw()
    return labels[key]
end

local function farmTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.FARM_TITLE)
    GameTooltip:AddLine(labels[db and db.farm or "off"], .55, 1, .6)
    GameTooltip:AddLine(L.FARM_CLICK, .85, .77, .55)
    GameTooltip:Show()
end

local function farmClick(self, mouse)
    if not db then return end
    if mouse ~= "RightButton" then
        ns.SelectGathering("")
        farmTip(self)
        return
    end
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    GameTooltip:Hide()
    MenuUtil.CreateContextMenu(self, function(_, root)
        root:CreateTitle(L.FARM_TITLE)
        for _, key in ipairs({"short", "long", "off"}) do
            root:CreateRadio(labels[key], function() return (db.farm or "off") == key end,
                function() ns.SelectGathering(key) end)
        end
        root:CreateDivider()
        root:CreateTitle(L.FARM_NODES)
        for _, res in ipairs(resources) do
            local key = res.key
            root:CreateCheckbox("|cff" .. res.color .. L["FARM_" .. key] .. "|r",
                function() return not db.farmHidden[key] end, function()
                    db.farmHidden[key] = not db.farmHidden[key] or nil
                    rebuild()
                    redraw()
                end)
        end
    end)
end

-- The gold question mark lights up while the hand-in tour is on.
local function refreshTurnIn()
    if turnin then turnin.Active:SetShown(ns.TurnInsActive()) end
end
ns.RefreshMapButtons = refreshTurnIn
local function turnInTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.TURNINS_TITLE)
    if ns.TurnInsActive() then GameTooltip:AddLine(L.TURNINS_STOP, .55, 1, .6)
    else GameTooltip:AddLine(ns.CountTurnIns() == 0 and L.TURNINS_NONE or L.TURNINS_TIP, .85, .77, .55) end
    GameTooltip:Show()
end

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
    refreshTurnIn()
    trainer:ClearAllPoints()
    trainer:SetPoint("TOPLEFT", ammo:IsShown() and ammo or turnin, "BOTTOMLEFT", 0, -GAP)
    pet:ClearAllPoints()
    pet:SetPoint("TOPLEFT", trainer, "BOTTOMLEFT", 0, -GAP)
    farm:ClearAllPoints()
    farm:SetPoint("TOPLEFT", pet:IsShown() and pet or trainer, "BOTTOMLEFT", 0, -GAP)
end

function ns.InitMapButtons()
    local map = WorldMapFrame
    if holder or not (map and map.ScrollContainer and map.HookScript) then return end
    holder = CreateFrame("Frame", "EZpexMapButtons", map)
    holder:SetSize(SIZE, 5 * SIZE + 4 * GAP)
    holder:SetScale(SCALE)
    turnin = button("EZpexMapTurnInButton", L.TURNINS_TITLE, function(self)
        ns.ToggleTurnIns()
        turnInTip(self)
    end)
    turnin:SetPoint("TOPLEFT", holder, "TOPLEFT")
    turnin.Icon:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon")
    turnin:SetScript("OnEnter", turnInTip)
    local active = turnin:CreateTexture(nil, "OVERLAY")
    active:SetSize(SIZE, SIZE)
    active:SetPoint("CENTER")
    active:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    active:SetBlendMode("ADD")
    turnin.Active = active
    ammo = button("EZpexMapAmmoButton", L.MAP_AMMO, function() ns.GoToAmmoVendor() end)
    ammo:SetPoint("TOPLEFT", turnin, "BOTTOMLEFT", 0, -GAP)
    trainer = button("EZpexMapTrainerButton", L.MAP_TRAINER, function() ns.GoToClassTrainer() end)
    pet = button("EZpexMapPetButton", L.MAP_PET, function() ns.GoToPetTrainer() end)
    pet.Icon:SetTexture(PET_ICON)
    farm = button("EZpexMapFarmButton", L.FARM_TITLE, farmClick)
    farm:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    farm.Icon:SetTexture("Interface\\Icons\\Trade_Herbalism")
    farm:SetScript("OnEnter", farmTip)
    map:HookScript("OnShow", refresh)
    if map:IsShown() then refresh() end
end
