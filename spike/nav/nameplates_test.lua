-- Quest icons above the creatures' nameplates: kind, placement, recycling,
-- deaths, the option and the enemy nameplates setting.
-- lua spike/nav/nameplates_test.lua
local ns, handler, created = {}, nil, 0
local function frame()
    local f = {shown = true, level = 1, scripts = {}}
    function f:SetSize(w, h) self.width, self.height = w, h end
    function f:EnableMouse() end
    function f:SetParent(p) self.parent = p end
    function f:SetFrameLevel(l) self.level = l end
    function f:GetFrameLevel() return self.level end
    function f:ClearAllPoints() self.anchor = nil end
    function f:SetPoint(...) self.anchor = {...} end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:RegisterEvent() end
    function f:SetScript(k, fn) self.scripts[k] = fn; if k == "OnEvent" then handler = fn end end
    function f:CreateTexture()
        local t = {}
        function t:SetAllPoints() end
        function t:SetTexture(path) self.path = path end
        function t:SetVertexColor(r, g, b) self.color = {r, g, b} end
        return t
    end
    return f
end
local seen, all = nil, {}
CreateFrame = function() created = created + 1 seen = frame() all[#all + 1] = seen return seen end
local function iconOn(p)
    for _, f in ipairs(all) do if f.parent == p and f.shown then return f end end
end
strsplit = function(sep, text)
    local out = {}
    for part in (text .. sep):gmatch("(.-)" .. sep:gsub("%-", "%%-")) do out[#out + 1] = part end
    return table.unpack(out)
end
local guids, dead, plates, combat, cvars = {}, {}, {}, false, {nameplateShowEnemies = "0", nameplateShowAll = "0"}
local db = {mobIcons = false, alwaysPlates = true}
UnitGUID = function(unit) return guids[unit] end
UnitIsDead = function(unit) return dead[unit] end
InCombatLockdown = function() return combat end
C_CVar = {GetCVar = function(k) return cvars[k] end, SetCVar = function(k, v) cvars[k] = v end}
C_NamePlate = {GetNamePlateForUnit = function(unit) return plates[unit] end}
local function plate(unit, guid, withName)
    local p = frame()
    p.level = 5
    if withName then p.UnitFrame = {name = {}} end
    plates[unit], guids[unit] = p, guid
    return p
end
assert(loadfile("spike/nav/nameplates.lua"))("EZpex", ns)
assert(handler == nil, "no frame before login")
-- A plate already up at login (after a /reload) is picked up.
local early = plate("nameplate9", "Creature-0-1-0-12-6-000099", true)
early.namePlateUnitToken = "nameplate9"
C_NamePlate.GetNamePlates = function() return {early} end
ns.EnableNameplateIcons(db) -- login with the option off
local base = created

-- Off: nothing shows and the setting is left alone.
local wolf = plate("nameplate1", "Creature-0-1-0-12-299-0000AB", true)
ns.SetQuestTargets({[299] = "loot", [6] = "kill"})
handler(nil, "NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(created == base and cvars.nameplateShowEnemies == "0" and cvars.nameplateShowAll == "0", "off: no icon, nameplates untouched")

-- On: enemy nameplates turn on, the wolf gets a gold bag above its name.
db.mobIcons = true
ns.EnableNameplateIcons(db)
assert(cvars.nameplateShowEnemies == "1", "enemy nameplates turned on")
assert(cvars.nameplateShowAll == "1" and db.plateShowAllBefore == "0", "every enemy gets a plate, not only the target")
assert(created == base + 2, "the plates already up get their icons")
assert(iconOn(early) and iconOn(early).texture.path:find("sword$"), "early kobold has its sword")
handler(nil, "NAME_PLATE_UNIT_REMOVED", "nameplate9")
assert(not iconOn(early), "removed plate loses its icon")
local bag = iconOn(wolf)
assert(bag.parent == wolf and bag.shown and bag.texture.path:find("bag$"), "gold bag on the wolf")
assert(bag.texture.color[1] == 1 and bag.texture.color[3] < .5, "gold tint")
assert(bag.anchor[1] == "BOTTOM" and bag.anchor[2] == wolf.UnitFrame.name and bag.anchor[3] == "TOP", "above the name")
local kobold = plate("nameplate2", "Creature-0-1-0-12-6-0000CD", false)
seen = nil
handler(nil, "NAME_PLATE_UNIT_ADDED", "nameplate2")
assert(seen == nil, "the spare icon is reused")
local sword = iconOn(kobold)
assert(sword.parent == kobold and sword.shown, "kobold icon on its plate")
assert(sword.anchor[1] == "BOTTOM" and sword.anchor[2] == kobold and sword.anchor[3] == "TOP", "above a plate without a name")
assert(sword.texture.path:find("sword$") and sword.texture.color[1] == 1, "red sword for a creature to defeat")
assert(sword.level > kobold.level, "drawn over the plate")

-- Players, pets and creatures that don't matter get nothing.
plate("nameplate3", "Player-1-0ABC", true)
plate("nameplate4", "Creature-0-1-0-12-500-0000EF", true)
seen = nil
handler(nil, "NAME_PLATE_UNIT_ADDED", "nameplate3")
handler(nil, "NAME_PLATE_UNIT_ADDED", "nameplate4")
assert(seen == nil, "no icon for a player or an unrelated creature")

-- A death hides the icon; a removed plate gives its icon back for reuse.
dead.nameplate2 = true
handler(nil, "UNIT_HEALTH", "nameplate2")
assert(not sword.shown, "dead creature: icon hidden")
dead.nameplate2 = nil
handler(nil, "NAME_PLATE_UNIT_REMOVED", "nameplate2")
plate("nameplate5", "Creature-0-1-0-12-6-0000FF", true)
handler(nil, "NAME_PLATE_UNIT_ADDED", "nameplate5")
assert(seen == nil and sword.shown and sword.parent == plates.nameplate5, "icon recycled")
assert(sword.anchor[2] == plates.nameplate5.UnitFrame.name, "above the name when the plate has one")

-- The quest log changes: a finished objective drops its icon.
ns.SetQuestTargets({[6] = "kill"})
assert(sword.shown, "kobold still needed")
ns.SetQuestTargets({})
assert(not sword.shown, "objective done: icon gone")
ns.SetQuestTargets({[6] = "loot"})
assert(sword.shown and sword.texture.path:find("bag$") and sword.texture.color[3] < .5, "kind change swaps the texture")

-- Unchecking hides everything; in combat the setting waits for the end of the fight.
-- "Always show" off: the player's own value comes back, icons stay.
db.alwaysPlates = false
ns.EnableNameplateIcons(db)
assert(cvars.nameplateShowAll == "0" and db.plateShowAllBefore == nil and sword.shown, "always-show handed back")
db.alwaysPlates = true
ns.EnableNameplateIcons(db)
assert(cvars.nameplateShowAll == "1")
cvars.nameplateShowAll = "1" -- a later login keeps the first saved value
ns.EnableNameplateIcons(db)
assert(db.plateShowAllBefore == "0")
db.mobIcons = false
ns.EnableNameplateIcons(db)
assert(not sword.shown and cvars.nameplateShowAll == "0", "option off: icons hidden, value handed back")
cvars.nameplateShowEnemies, combat = "0", true
db.mobIcons = true
ns.EnableNameplateIcons(db)
assert(cvars.nameplateShowEnemies == "0" and cvars.nameplateShowAll == "0", "no setting change in combat")
combat = false
handler(nil, "PLAYER_REGEN_ENABLED")
assert(cvars.nameplateShowEnemies == "1" and cvars.nameplateShowAll == "1", "nameplates turned on after the fight")

-- A secret GUID (instances) is ignored.
issecretvalue = function(v) return v == "secret" end
plate("nameplate6", "secret", true)
seen = nil
handler(nil, "NAME_PLATE_UNIT_ADDED", "nameplate6")
assert(seen == nil, "secret GUID ignored")
print("Icônes de quête : épée, sac, au-dessus du nom, recyclage, mort, option et barres de nom vérifiés")
