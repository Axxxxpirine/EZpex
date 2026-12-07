-- Quest icons above the heads of the creatures the held quests still need:
-- a red sword for a creature to defeat, a gold bag for one that drops a
-- quest item. They ride on the nameplates. The client shows a nameplate only
-- on the target and on creatures in combat unless "always show nameplates"
-- is set, so the second option turns that and the enemy nameplates on, at
-- each login and when checked, and gives the previous value back when off.
local _, ns = ...

local MEDIA = "Interface\\AddOns\\EZpex\\media\\"
local LOOKS = {
    kill = {texture = MEDIA .. "sword", r = 1, g = .34, b = .26},
    loot = {texture = MEDIA .. "bag", r = 1, g = .82, b = .24},
}
local SIZE = 24

local enabled, targets, options = false, {}, nil
local units, shown, spare = {}, {}, {}
local pendingCVar = false

local function public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function read(fn, ...)
    if not fn then return end
    local ok, a = pcall(fn, ...)
    if ok then return public(a) end
end

local function npcID(unit)
    local guid = read(UnitGUID, unit)
    if type(guid) ~= "string" then return end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind ~= "Creature" and kind ~= "Vehicle" then return end
    return tonumber(id)
end

local function release(unit)
    local icon = shown[unit]
    if not icon then return end
    shown[unit] = nil
    icon:Hide()
    icon:ClearAllPoints()
    spare[#spare + 1] = icon
end

local function newIcon()
    local icon = CreateFrame("Frame")
    icon:SetSize(SIZE, SIZE)
    icon:EnableMouse(false)
    icon.texture = icon:CreateTexture(nil, "OVERLAY")
    icon.texture:SetAllPoints(icon)
    return icon
end

local function place(unit)
    local id = enabled and npcID(unit)
    local kind = id and targets[id]
    if kind and read(UnitIsDead, unit) then kind = nil end
    local plate = kind and C_NamePlate and read(C_NamePlate.GetNamePlateForUnit, unit)
    if not plate then return release(unit) end
    local icon = shown[unit]
    if not icon then
        icon = table.remove(spare) or newIcon()
        shown[unit] = icon
    end
    -- Above the name when the plate has one (Blizzard's plates), else above
    -- the plate itself, as with replacement nameplate addons.
    local name = plate.UnitFrame and plate.UnitFrame.name
    icon:SetParent(plate)
    icon:SetFrameLevel(plate:GetFrameLevel() + 20)
    icon:ClearAllPoints()
    icon:SetPoint("BOTTOM", name or plate, "TOP", 0, name and 2 or 0)
    if icon.kind ~= kind then
        local look = LOOKS[kind]
        icon.texture:SetTexture(look.texture)
        icon.texture:SetVertexColor(look.r, look.g, look.b)
        icon.kind = kind
    end
    icon:Show()
end

local function refreshAll()
    for unit in pairs(units) do place(unit) end
end

local function cvar(name, value)
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    local set = C_CVar and C_CVar.SetCVar or SetCVar
    if not (get and set) then return end
    local current = read(get, name)
    if value ~= nil and current ~= value then pcall(set, name, value) end
    return current
end

-- options: the character's settings. mobIcons and alwaysPlates choose;
-- plateShowAllBefore keeps the player's own value while EZpex holds it on.
local function applyPlates()
    if not options then return end
    if read(InCombatLockdown) then
        pendingCVar = true
        return
    end
    pendingCVar = false
    if options.mobIcons and options.alwaysPlates then
        cvar("nameplateShowEnemies", "1")
        local before = cvar("nameplateShowAll", "1")
        if options.plateShowAllBefore == nil and before and before ~= "1" then options.plateShowAllBefore = before end
    elseif options.plateShowAllBefore ~= nil then
        cvar("nameplateShowAll", options.plateShowAllBefore)
        options.plateShowAllBefore = nil
    end
end

-- The event frame comes at login (EnableNameplateIcons), like the other UI.
local events
local function onEvent(_, event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" then
        if type(unit) ~= "string" then return end
        units[unit] = true
        place(unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if type(unit) ~= "string" then return end
        units[unit] = nil
        release(unit)
    elseif event == "UNIT_HEALTH" then
        -- A creature dies with its plate still up for a moment.
        if shown[unit] then place(unit) end
    elseif pendingCVar then
        applyPlates()
    end
end

local function listen()
    if events or not CreateFrame then return end
    events = CreateFrame("Frame")
    for _, event in ipairs({"NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "UNIT_HEALTH", "PLAYER_REGEN_ENABLED"}) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", onEvent)
    -- After a /reload, plates can already be up.
    local plates = C_NamePlate and read(C_NamePlate.GetNamePlates)
    for _, plate in ipairs(type(plates) == "table" and plates or {}) do
        local unit = public(plate.namePlateUnitToken)
        if type(unit) == "string" then units[unit] = true end
    end
end

-- targets: {[npcID] = "kill" | "loot"} from ns.QuestTargets.
function ns.SetQuestTargets(list)
    targets = list or {}
    refreshAll()
end

-- db: the character's settings (mobIcons, alwaysPlates), read again at each call.
function ns.EnableNameplateIcons(db)
    listen()
    options = db
    enabled = db and db.mobIcons and true or false
    applyPlates()
    refreshAll()
end

