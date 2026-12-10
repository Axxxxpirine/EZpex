-- The tracker's quest menu (right-click), with Questie's entries and order
-- (Questie/Modules/Tracker/LinePool/TrackerMenu.lua), and the click
-- shortcuts it shares with the quest lines. TomTom's entry becomes EZpex's
-- own: guide to this quest only.
local _, ns = ...
local L = ns.L

local function say(message) print("|cffffce75EZpex|r — " .. message) end

local function call(fn, ...)
    if not fn then return end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end

local function inCombat() return call(InCombatLockdown) and true or false end

-- Forever's quest log and map belong to Blizzard's code: the quest is
-- selected and the map opened through the client, never set from here.
local function openMap(mapID)
    if not mapID then mapID = call(C_Map and C_Map.GetBestMapForUnit, "player") end
    if not mapID then return end
    if C_Map and C_Map.OpenWorldMap then
        call(C_Map.OpenWorldMap, mapID)
    elseif WorldMapFrame then
        if not WorldMapFrame:IsShown() then call(ShowUIPanel, WorldMapFrame) end
        call(WorldMapFrame.SetMapID, WorldMapFrame, mapID)
    end
end

local function questMap(quest)
    local id = call(GetQuestUiMapID, quest.id)
    if (not id or id == 0) and C_QuestLog and C_QuestLog.GetNextWaypoint then id = call(C_QuestLog.GetNextWaypoint, quest.id) end
    if id == 0 then id = nil end
    return id or quest.mapID
end

local function selectQuest(id)
    if C_QuestLog and C_QuestLog.SetSelectedQuest then
        call(C_QuestLog.SetSelectedQuest, id)
    elseif SelectQuestLogEntry and GetQuestLogIndexByID then
        call(SelectQuestLogEntry, call(GetQuestLogIndexByID, id))
    end
end

local function gamepad()
    return InputUtil and InputUtil.IsGamepadUIEnabled and call(InputUtil.IsGamepadUIEnabled) and true or false
end

local actions = {}

function actions.ShowOnMap(quest)
    if inCombat() then return say(L.MSG_COMBAT_MAP) end
    openMap(quest.mapID or questMap(quest))
end

function actions.QuestLog(quest)
    if gamepad() then return say(L.MSG_GAMEPAD_LOG) end
    if inCombat() then return say(L.MSG_COMBAT_LOG) end
    selectQuest(quest.id)
    local frame = not (C_Map and C_Map.OpenWorldMap) and (QuestLogFrame or nil)
    if frame then
        call(ShowUIPanel, frame)
        if QuestLog_Update then call(QuestLog_Update) end
    else
        openMap(questMap(quest))
    end
end

function actions.CanShare(quest)
    if not (call(IsInGroup)) then return false end
    if C_QuestLog and C_QuestLog.IsPushableQuest then return call(C_QuestLog.IsPushableQuest, quest.id) == true end
    return false
end

function actions.Share(quest)
    if inCombat() then return say(L.MSG_COMBAT_SHARE) end
    if not actions.CanShare(quest) then return say(L.MSG_NO_SHARE) end
    local before = C_QuestLog and C_QuestLog.GetSelectedQuest and call(C_QuestLog.GetSelectedQuest)
    selectQuest(quest.id)
    call(QuestLogPushQuest)
    if before then selectQuest(before) end
end

function actions.Guide(quest)
    if ns.FocusQuest then ns.FocusQuest(quest.id) end
end

function actions.Untrack(quest)
    if C_QuestLog and C_QuestLog.RemoveQuestWatch then call(C_QuestLog.RemoveQuestWatch, quest.id)
    elseif RemoveQuestWatch then call(RemoveQuestWatch, quest.index) end
    if ns.RefreshQuestList then ns.RefreshQuestList() end
end

function actions.Abandon(quest)
    local before = C_QuestLog and C_QuestLog.GetSelectedQuest and call(C_QuestLog.GetSelectedQuest)
    selectQuest(quest.id)
    if SetAbandonQuest then call(SetAbandonQuest) elseif C_QuestLog and C_QuestLog.SetAbandonQuest then call(C_QuestLog.SetAbandonQuest) end
    local items = call(GetAbandonQuestItems)
    local name = call(GetAbandonQuestName) or quest.title
    if items and items ~= "" then
        call(StaticPopup_Hide, "ABANDON_QUEST")
        call(StaticPopup_Show, "ABANDON_QUEST_WITH_ITEMS", name, items)
    else
        call(StaticPopup_Hide, "ABANDON_QUEST_WITH_ITEMS")
        call(StaticPopup_Show, "ABANDON_QUEST", name)
    end
    if before then selectQuest(before) end
end

-- "[[12] Title (id)]", as Questie writes it in the chat.
function ns.QuestChatText(quest, withLevel)
    local name = quest.title .. " (" .. quest.id .. ")]"
    if withLevel and type(quest.level) == "number" and quest.level > 0 then return "[[" .. quest.level .. "] " .. name end
    return "[" .. name
end

function actions.Link(quest)
    local text = ns.QuestChatText(quest, ns.TrackerStyle().level)
    if ChatEdit_GetActiveWindow and call(ChatEdit_GetActiveWindow) and ChatEdit_InsertLink then
        call(ChatEdit_InsertLink, text)
    elseif ChatFrame_OpenChat then
        call(ChatFrame_OpenChat, text)
    end
end

-- Wowhead's Forever pages, in the client's language.
function ns.WowheadURL(id, locale)
    local code = (locale or ns.Locale or "enUS"):sub(1, 2)
    local prefix = code == "en" and "" or code == "zh" and "cn/" or code .. "/"
    return "https://www.wowhead.com/forever/" .. prefix .. "quest=" .. id
end

local function wowheadDialog()
    if not StaticPopupDialogs or StaticPopupDialogs.EZPEX_WOWHEAD_URL then return end
    StaticPopupDialogs.EZPEX_WOWHEAD_URL = {
        text = "Wowhead%s", button2 = CLOSE or "OK", hasEditBox = true, editBoxWidth = 280,
        whileDead = true, hideOnEscape = true, timeout = 0,
        OnShow = function(dialog, data)
            local box = dialog.GetEditBox and dialog:GetEditBox() or dialog.editBox
            if box and data then
                box:SetText(data)
                box:SetFocus()
                box:HighlightText()
            end
        end,
        EditBoxOnEnterPressed = function(box) box:GetParent():Hide() end,
        EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
    }
end

function actions.Wowhead(quest)
    if inCombat() then return say(L.MSG_COMBAT_URL) end
    wowheadDialog()
    call(StaticPopup_Show, "EZPEX_WOWHEAD_URL", "\n\n|cffffd100" .. quest.title .. "|r", nil, ns.WowheadURL(quest.id))
end

function actions.Minimize(quest)
    local db = ns.Options()
    db.collapsedQuests = type(db.collapsedQuests) == "table" and db.collapsedQuests or {}
    db.collapsedQuests[quest.id] = not db.collapsedQuests[quest.id] or nil
    if ns.RefreshTracker then ns.RefreshTracker() end
end

function actions.Icons(quest)
    if ns.ToggleQuestIcons then ns.ToggleQuestIcons(quest.id) end
end

function actions.Lock()
    local s = ns.TrackerStyle()
    s.locked = not s.locked
    if ns.RefreshTracker then ns.RefreshTracker() end
end

-- The click shortcuts (QuestLog, Share, Guide, Untrack) and the menu entries.
function ns.QuestAction(name, quest)
    local action = actions[name]
    if action and quest then return action(quest) end
end
ns.QuestActions = actions

-- The entries, in Questie's order: {text, action} or {title}, {divider},
-- {text, submenu}. Built apart from the menu so tests can read them.
function ns.QuestMenuEntries(quest)
    local db, s = ns.Options(), ns.TrackerStyle()
    local entries = {{title = quest.title}}
    local objectives = {}
    for i, objective in ipairs(quest.objectives or {}) do
        objectives[i] = {text = objective.text ~= "" and objective.text or L.QUEST_N:format(quest.id),
            run = function() actions.ShowOnMap(quest) end}
    end
    if #objectives > 0 then entries[#entries + 1] = {text = L.MENU_OBJECTIVES, submenu = objectives} end
    if actions.CanShare(quest) then entries[#entries + 1] = {text = L.MENU_SHARE, run = function() actions.Share(quest) end} end
    entries[#entries + 1] = {text = db.focusQuest == quest.id and L.MENU_UNFOCUS or L.MENU_FOCUS, run = function() actions.Guide(quest) end}
    if ns.IsQuestSkipped and ns.IsQuestSkipped(quest.id) then
        entries[#entries + 1] = {text = L.MENU_UNSKIP, run = function() ns.UnskipQuest(quest.id) end}
    elseif ns.SkipQuest then
        entries[#entries + 1] = {text = L.MENU_SKIP, run = function() ns.SkipQuest(quest.id) end}
    end
    entries[#entries + 1] = {text = L.MENU_MAP, run = function() actions.ShowOnMap(quest) end}
    if db.mobIcons then
        local hidden = type(db.hiddenIcons) == "table" and db.hiddenIcons[quest.id]
        entries[#entries + 1] = {text = hidden and L.MENU_SHOW_ICONS or L.MENU_HIDE_ICONS, run = function() actions.Icons(quest) end}
    end
    local small = type(db.collapsedQuests) == "table" and db.collapsedQuests[quest.id]
    entries[#entries + 1] = {text = small and L.MENU_MAXIMIZE or L.MENU_MINIMIZE, run = function() actions.Minimize(quest) end}
    entries[#entries + 1] = {text = L.MENU_LOG, run = function() actions.QuestLog(quest) end}
    entries[#entries + 1] = {text = L.MENU_LINK, run = function() actions.Link(quest) end}
    if quest.watched then entries[#entries + 1] = {text = L.MENU_UNTRACK, run = function() actions.Untrack(quest) end} end
    entries[#entries + 1] = {text = L.MENU_ABANDON, run = function() actions.Abandon(quest) end}
    entries[#entries + 1] = {text = L.MENU_WOWHEAD, run = function() actions.Wowhead(quest) end}
    entries[#entries + 1] = {divider = true}
    entries[#entries + 1] = {text = s.locked and L.MENU_UNLOCK or L.MENU_LOCK, run = actions.Lock}
    entries[#entries + 1] = {text = CANCEL or L.MENU_CANCEL, run = function() end}
    return entries
end

local function fill(parent, entries)
    for _, entry in ipairs(entries) do
        if entry.divider then parent:CreateDivider()
        elseif entry.title then parent:CreateTitle(entry.title)
        elseif entry.submenu then fill(parent:CreateButton(entry.text), entry.submenu)
        else
            local run = entry.run
            parent:CreateButton(entry.text, function() run() end)
        end
    end
end

-- Opens beside the quest line, like Questie's, or at the cursor.
function ns.ShowQuestMenu(quest, anchor)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local entries = ns.QuestMenuEntries(quest)
    local function generator(_, root) fill(root, entries) end
    if anchor and MenuUtil.CreateRootMenuDescription and MenuVariants and Menu and Menu.GetManager and CreateAnchor then
        local root = MenuUtil.CreateRootMenuDescription(MenuVariants.GetDefaultContextMenuMixin())
        Menu.PopulateDescription(generator, anchor, root)
        Menu.GetManager():OpenMenu(anchor, root, CreateAnchor("TOPLEFT", anchor, "TOPRIGHT"))
        return
    end
    MenuUtil.CreateContextMenu(UIParent, generator)
end
