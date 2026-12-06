-- Compact quest tracker and its settings.
local _, ns = ...
local L = ns.L
local tracker, subtitle, title, detail, following, currentNote
local header, resumeButton, minimapButton
local panel, gapText, belowText, hearth, arrowCheck, themeText
local lastMode, lastTitle, lastDetail, lastNextTitle, lastHasDetail
local trackerReady = false
local function label(parent, font, width)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetWidth(width)
    text:SetJustifyH("LEFT")
    text:SetShadowOffset(1, -1)
    text:SetShadowColor(0, 0, 0, 1)
    return text
end

local function button(parent, caption, width, x, y, click)
    local item = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    item:SetSize(width, 23)
    item:SetPoint("TOPLEFT", x, y)
    item:SetText(caption)
    item:SetScript("OnClick", click)
    return item
end

local function placeTracker(position)
    tracker:ClearAllPoints()
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
        and position.x >= 0 and position.x <= 1 and position.y >= 0 and position.y <= 1 then
        tracker:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT",
            position.x * UIParent:GetWidth(), position.y * UIParent:GetHeight())
    else
        tracker:SetPoint("TOPRIGHT", Minimap or UIParent, "BOTTOMRIGHT", 0, -20)
    end
end

function ns.UpdateTracker(model)
    if not tracker then
        tracker = CreateFrame("Frame", nil, UIParent)
        tracker:SetSize(210, 100)
        tracker:SetMovable(true)
        tracker:SetClampedToScreen(true)
        placeTracker(ns.Options().trackerPosition)
        header = CreateFrame("Button", nil, tracker)
        header:SetSize(130, 17)
        header:SetPoint("TOPLEFT")
        local dragged = false
        header:RegisterForDrag("LeftButton")
        header:SetScript("OnMouseDown", function() dragged = false end)
        header:SetScript("OnDragStart", function()
            dragged = true
            GameTooltip:Hide()
            tracker:StartMoving()
        end)
        header:SetScript("OnDragStop", function()
            tracker:StopMovingOrSizing()
            local left, top = tracker:GetLeft(), tracker:GetTop()
            local width, height = UIParent:GetWidth(), UIParent:GetHeight()
            if left and top and width > 0 and height > 0 then
                local position = {x = math.max(0, math.min(1, left / width)),
                                  y = math.max(0, math.min(1, top / height))}
                ns.Options().trackerPosition = position
                placeTracker(position)
            end
        end)
        header:SetScript("OnClick", function()
            if not dragged then ns.ToggleOptions() end
        end)
        header:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText("EZpex")
            if currentNote and currentNote~="" then GameTooltip:AddLine(currentNote,1,1,1,true) end
            GameTooltip:AddLine(L.TIP_OPEN,.85,.77,.55)
            GameTooltip:AddLine(L.TIP_DRAG_TRACKER,.85,.77,.55)
            GameTooltip:Show()
        end)
        header:SetScript("OnLeave", function() GameTooltip:Hide() end)
        subtitle = label(header, "GameFontNormalSmall", 130)
        subtitle:SetPoint("LEFT")
        resumeButton = CreateFrame("Button", "EZpexResumeButton", tracker, "UIPanelButtonTemplate")
        resumeButton:SetSize(126, 19)
        resumeButton:SetPoint("TOPRIGHT", tracker, "TOPRIGHT", 0, 1)
        resumeButton:SetText(L.RESUME)
        resumeButton:SetScript("OnClick", ns.ResumeQuests)
        title = label(tracker, "GameFontHighlight", 210)
        title:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -3)
        detail = label(tracker, "GameFontHighlightSmall", 205)
        detail:SetTextColor(0.95, 0.89, 0.74)
        detail:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 4, -2)
        following = label(tracker, "GameFontHighlightSmall", 205)
        following:SetTextColor(0.82, 0.80, 0.72)
    end
    currentNote = model.note
    local mode = model.mode
    if not trackerReady or mode ~= lastMode then
        lastMode = mode
        local showResume = mode == L.MODE_GPS
        header:SetWidth(showResume and 84 or 130)
        resumeButton:SetShown(showResume)
        subtitle:SetText(mode and "EZpex · " .. mode or "EZpex")
    end
    local titleText = model.title
    if not trackerReady or titleText ~= lastTitle then
        lastTitle = titleText
        title:SetText(titleText)
    end
    local detailText = model.detail or ""
    local hasDetail = detailText ~= ""
    if not trackerReady or detailText ~= lastDetail then
        lastDetail = detailText
        detail:SetText(detailText)
    end
    if not trackerReady or hasDetail ~= lastHasDetail then
        lastHasDetail = hasDetail
        following:ClearAllPoints()
        following:SetPoint("TOPLEFT", hasDetail and detail or title, "BOTTOMLEFT", 0, -4)
    end
    local nextTitle = model.nextTitle
    if not trackerReady or nextTitle ~= lastNextTitle then
        lastNextTitle = nextTitle
        following:SetText(nextTitle and L.THEN:format(nextTitle) or "")
    end
    trackerReady = true
end

function ns.RefreshOptions()
    if not panel or not panel:IsShown() then return end
    local db = ns.Options()
    gapText:SetText(L.GAP:format(db.gap))
    belowText:SetText(db.gapBelow and L.GAP_BELOW:format(db.gapBelow) or L.GAP_BELOW_OFF)
    hearth:SetChecked(db.hearth)
    arrowCheck:SetChecked(db.arrow)
    if ns.RouteStyle then themeText:SetText(L.THEME:format(L["THEME_" .. ns.RouteStyle.current.key])) end
end

local function makePanel()
    panel = CreateFrame("Frame", "EZpexOptionsFrame", UIParent, "BasicFrameTemplateWithInset")
    panel:SetSize(354, 208)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    if panel.TitleText then panel.TitleText:SetText("EZpex")
    else
        local heading=label(panel,"GameFontNormal",180)
        heading:SetPoint("TOPLEFT",15,-6)
        heading:SetText("EZpex")
    end
    if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = "EZpexOptionsFrame" end
    gapText=label(panel,"GameFontHighlight",224)
    gapText:SetPoint("TOPLEFT",24,-44)
    button(panel,"-",31,256,-38,function() ns.ChangeGap(-1) end)
    button(panel,"+",31,295,-38,function() ns.ChangeGap(1) end)
    belowText=label(panel,"GameFontHighlight",224)
    belowText:SetPoint("TOPLEFT",24,-70)
    button(panel,"-",31,256,-64,function() ns.ChangeGapBelow(-1) end)
    button(panel,"+",31,295,-64,function() ns.ChangeGapBelow(1) end)
    hearth=CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate")
    hearth:SetSize(24,24)
    hearth:SetPoint("TOPLEFT",21,-98)
    local hearthLabel=label(hearth,"GameFontHighlight",248)
    hearthLabel:SetPoint("LEFT",hearth,"RIGHT",4,0)
    hearthLabel:SetText(L.HEARTH)
    hearth:SetHitRectInsets(0,-212,0,0)
    hearth:SetScript("OnClick",function() ns.SetHearth(hearth:GetChecked() and true or false) end)
    arrowCheck=CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate")
    arrowCheck:SetSize(24,24)
    arrowCheck:SetPoint("TOPLEFT",21,-124)
    local arrowLabel=label(arrowCheck,"GameFontHighlight",248)
    arrowLabel:SetPoint("LEFT",arrowCheck,"RIGHT",4,0)
    arrowLabel:SetText(L.ARROW_OPTION)
    arrowCheck:SetHitRectInsets(0,-212,0,0)
    arrowCheck:SetScript("OnClick",function() ns.SetArrow(arrowCheck:GetChecked() and true or false) end)
    themeText=label(panel,"GameFontHighlight",224)
    themeText:SetPoint("TOPLEFT",24,-165)
    button(panel,"<",31,256,-159,function() ns.ChangeRouteTheme(-1) end)
    button(panel,">",31,295,-159,function() ns.ChangeRouteTheme(1) end)
    panel:Hide()
end
function ns.ToggleOptions()
    if not panel then makePanel() end
    panel:SetShown(not panel:IsShown())
    ns.RefreshOptions()
end

function ns.InitMinimapButton()
    if minimapButton or not Minimap then return end
    local item = CreateFrame("Button", "EZpexMinimapButton", Minimap)
    minimapButton = item
    item:SetSize(31, 31)
    item:SetFrameStrata("MEDIUM")
    item:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    item:RegisterForClicks("LeftButtonUp")
    item:RegisterForDrag("LeftButton")
    item:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local back = item:CreateTexture(nil, "BACKGROUND")
    back:SetSize(24, 24)
    back:SetPoint("CENTER")
    back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = item:CreateTexture("EZpexMinimapButtonIcon", "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
    item.Icon = icon
    local ring = item:CreateTexture(nil, "OVERLAY")
    ring:SetSize(50, 50)
    ring:SetPoint("TOPLEFT")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local angle = math.rad(tonumber(ns.Options().minimapAngle) or 315)
    local function place()
        if item:GetParent() ~= Minimap then return end
        item:ClearAllPoints()
        item:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * (Minimap:GetWidth()/2 + 3),
            math.sin(angle) * (Minimap:GetHeight()/2 + 3))
    end
    local function followCursor()
        local cx, cy = GetCursorPosition()
        local mx, my = Minimap:GetCenter()
        if not mx or not my then return end
        local scale = Minimap:GetEffectiveScale()
        local dx, dy = cx/scale - mx, cy/scale - my
        if dx == 0 and dy == 0 then return end
        angle = (math.atan2 or math.atan)(dy / (Minimap:GetHeight()/2 + 3), dx / (Minimap:GetWidth()/2 + 3))
        place()
    end
    local dragged = false
    item:SetScript("OnMouseDown", function() dragged = false end)
    item:SetScript("OnDragStart", function(self)
        dragged = true
        GameTooltip:Hide()
        if self:GetParent() == Minimap then self:SetScript("OnUpdate", followCursor) end
    end)
    item:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        if self:GetParent() ~= Minimap then return end
        followCursor()
        ns.Options().minimapAngle = math.deg(angle) % 360
    end)
    item:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    item:SetScript("OnClick", function()
        if not dragged then ns.ToggleOptions() end
    end)
    item:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("EZpex")
        GameTooltip:AddLine(L.TIP_BUTTON_CLICK, .85, .77, .55)
        if self:GetParent() == Minimap then GameTooltip:AddLine(L.TIP_BUTTON_DRAG, .85, .77, .55) end
        GameTooltip:Show()
    end)
    item:SetScript("OnLeave", function() GameTooltip:Hide() end)
    place()
    Minimap:HookScript("OnSizeChanged", place)
end
