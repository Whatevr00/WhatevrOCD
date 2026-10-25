local _, Addon = ...
local GUI, Reagents, Util = Addon.GUI, Addon.Reagents, Addon.Util
if GUI.objectiveTrackerIntegrationEnabled ~= false then return end

-- Own frames, rows, events, and timers only. Never attach to or dirty Blizzard's
-- objective tracker, including its shared block pools and layout callbacks.
local Self = { rows = {}, missingNames = {} }
GUI.StandaloneTracker = Self

local function Restricted()
    return Addon.instanceSuspended or InCombatLockdown() or UnitAffectingCombat("player") or Util:IsRestricted()
end

local function CanSearch()
    return not Restricted() and AuctionHouseFrame and AuctionHouseFrame:IsShown()
        and Auctionator and Auctionator.API and Auctionator.API.v1
        and type(Auctionator.API.v1.MultiSearchAdvanced) == "function"
        and GUI.Auctionator and type(GUI.Auctionator.StartSearch) == "function"
        and not (TSM_API and TSM_API.IsUIVisible("AUCTION"))
end

function Self:Search(itemID, quantity)
    if not CanSearch() then return end
    if not itemID then
        GUI.Auctionator:StartSearch()
        return
    end
    local name = C_Item.GetItemInfo(itemID)
    if not name then
        C_Item.RequestLoadItemDataByID(itemID)
        return
    end
    GUI.Auctionator:StartSearch({ {
        searchString = name,
        tier = C_TradeSkillUI.GetItemReagentQualityByItemInfo(itemID),
        isExact = true,
        quantity = quantity,
    } })
end

function Self:HookWindows()
    self.windowHooks = self.windowHooks or {}
    for _, name in ipairs({ "AuctionHouseFrame", "ProfessionsFrame", "ProfessionsCustomerOrdersFrame" }) do
        local window = _G[name]
        if window and not self.windowHooks[window] then
            self.windowHooks[window] = true
            window:HookScript("OnShow", function() self:QueueRefresh() end)
            window:HookScript("OnHide", function() self:QueueRefresh() end)
        end
    end
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local results = page and page.CraftingOutputLog
    if results and not self.windowHooks[results] then
        self.windowHooks[results] = true
        results:HookScript("OnShow", function() self:QueueRefresh() end)
        results:HookScript("OnHide", function() self:QueueRefresh() end)
        results:HookScript("OnSizeChanged", function() self:QueueRefresh() end)
    end
end

function Self:UpdateWidth()
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local results = page and page.CraftingOutputLog
    -- Before the first craft the native log is only 76 units wide; panelWidth
    -- is its intended width. Once resized, include its scrollbar allowance.
    local width = results and math.max(results.panelWidth or 220, results:GetWidth()) or 220
    if results then width = width * results:GetEffectiveScale() / self.frame:GetEffectiveScale() end
    self.frame:SetWidth(width)
    self.rowWidth = width - 40
    self.content:SetWidth(self.rowWidth)
end

function Self:UpdateAnchor()
    local anchor
    for _, name in ipairs({ "AuctionHouseFrame", "ProfessionsFrame", "ProfessionsCustomerOrdersFrame" }) do
        local window = _G[name]
        if window and window:IsShown() then anchor = window; break end
    end
    if self.anchorInitialized and self.anchor == anchor then return end
    self.anchorInitialized, self.anchor = true, anchor
    local frame = self.frame
    frame:ClearAllPoints()
    if anchor then
        frame:StopMovingOrSizing()
        if anchor == ProfessionsFrame or anchor == ProfessionsCustomerOrdersFrame then
            -- Fix the bottom edge beside the main window so result-log and
            -- reagent-content height changes cannot move this docking point.
            frame:SetPoint("BOTTOMLEFT", anchor, "BOTTOMRIGHT", 20, 0)
        else
            frame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 20, 0)
        end
        return
    end
    local position = Addon.DB.Char.trackerPosition
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
        and math.abs(position.x) < 10000 and math.abs(position.y) < 10000 then
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", position.x, position.y)
    else
        frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -320, -220)
    end
end

function Self:Create()
    -- Same base frame, flat background, and title as Crafting Results, without
    -- its crafting-result data provider or animation lifecycle.
    local frame = CreateFrame("Frame", "TestFlightReagentsPanel", UIParent, "DefaultPanelFlatTemplate")
    self.frame = frame
    frame:SetSize(220, 120)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    -- Keep the panel above HUD elements such as the micro menu.
    frame:SetFrameStrata("DIALOG")
    frame:SetTitle("TestFlight Reagents")
    self:UpdateAnchor()

    local title = CreateFrame("Button", nil, frame)
    title:SetPoint("TOPLEFT", 8, -2)
    title:SetPoint("TOPRIGHT", -55, -4)
    title:SetHeight(26)
    title:RegisterForDrag("LeftButton")
    self.dragHandle = title
    title:SetScript("OnDragStart", function()
        if not self.anchor then frame:StartMoving() end
    end)
    title:SetScript("OnDragStop", function()
        if self.anchor then return end
        frame:StopMovingOrSizing()
        local left, top = frame:GetLeft(), frame:GetTop()
        if left and top then
            local y = top - UIParent:GetTop()
            Addon.DB.Char.trackerPosition = { x = left, y = y }
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left, y)
        end
    end)

    local collapse = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
    collapse:SetSize(18, 18)
    collapse:SetPoint("TOPRIGHT", -28, -2)
    collapse:SetScript("OnClick", function()
        Addon.DB.Char.trackerCollapsed = not Addon.DB.Char.trackerCollapsed
        self:Refresh()
    end)
    self.collapse = collapse
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButtonDefaultAnchors")
    frame.CloseButton = close
    close:SetScript("OnClick", function() Addon.DB.Account.reagents = false; self:Refresh() end)

    local scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", 10, -28)
    scroll:SetPoint("BOTTOMRIGHT", -28, 10)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(240, 1)
    scroll:SetScrollChild(content)
    local scrollBar = CreateFrame("EventFrame", nil, scroll, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 5, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 5, 0)
    ScrollUtil.InitScrollFrameWithScrollBar(scroll, scrollBar)
    self.scroll, self.content = scroll, content
    local search = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
    search:SetSize(150, 22)
    search:SetPoint("BOTTOMLEFT", 10, 8)
    search:SetText("Shop missing reagents")
    search:SetScript("OnClick", function() self:Search() end)
    search:Hide()
    self.searchButton = search
    return frame
end

function Self:QueueRefresh()
    if self.queued then return end
    self.queued = true
    C_Timer.After(0.1, function() self.queued = nil; self:Refresh() end)
end

function Self:Refresh()
    if not Addon.DB then return end
    self:HookWindows()
    if not Addon.DB.Account.reagents or Restricted() then
        if self.frame then self.frame:Hide() end
        return
    end
    -- Test actual recipe/order tracking rather than whether names or materials
    -- are loaded yet. This also applies while the panel is collapsed.
    local recipes = Addon.Recipes
    local tracked = next(recipes:GetTrackedIDs(false) or {}) ~= nil
        or next(recipes:GetTrackedIDs(true) or {}) ~= nil or Addon.Orders:HasTracked()
    if not tracked then
        self.missingNames = {}
        if self.frame then self.frame:Hide() end
        return
    end
    local frame = self.frame or self:Create()
    self:UpdateWidth()
    self:UpdateAnchor()
    frame:Show()
    self.collapse:SetText(Addon.DB.Char.trackerCollapsed and "+" or "-")
    if Addon.DB.Char.trackerCollapsed then
        self.searchButton:Hide()
        self.scroll:Hide()
        frame.Bg:Hide()
        frame:SetHeight(36)
        return
    end
    self.scroll:Show()
    frame.Bg:Show()
    local _, missing, owned, crafting, provided = Reagents:GetTrackedBySource()
    local canShop = false
    if CanSearch() then
        for _, amount in pairs(missing or {}) do
            if amount > 0 then canShop = true; break end
        end
    end
    if canShop then self.searchButton:Show() else self.searchButton:Hide() end
    self.scroll:ClearAllPoints()
    self.scroll:SetPoint("TOPLEFT", 10, -28)
    self.scroll:SetPoint("BOTTOMRIGHT", -28, canShop and 36 or 10)
    local index, y = 0, 0
    self.missingNames = {}
    local function Line(label, itemID, color, quantity, icon, isHeader)
        index = index + 1
        local row = self.rows[index]
        if not row then
            row = CreateFrame("Button", nil, self.content)
            local highlight = row:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints(row)
            highlight:SetColorTexture(1, 1, 1, 0.12)
            row:SetHighlightTexture(highlight)
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(18, 18)
            row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
            row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.text:SetPoint("TOPLEFT")
            row.text:SetWidth(238)
            row.text:SetJustifyH("LEFT")
            row.text:SetWordWrap(true)
            row.count = row:CreateFontString(nil, "ARTWORK", "Number14FontWhite")
            row.count:SetPoint("RIGHT", row, "RIGHT", -2, 0)
            row.count:SetJustifyH("RIGHT")
            row.count:SetTextColor(0.6, 0.6, 0.6)
            row.divider = row:CreateTexture(nil, "ARTWORK")
            row.divider:SetHeight(1)
            row:EnableMouse(true)
            row:RegisterForClicks("LeftButtonUp")
            row:SetScript("OnClick", function(button)
                if button.itemID then self:Search(button.itemID, button.quantity) end
            end)
            row:SetScript("OnEnter", function(button)
                if not button.itemID or Restricted() then return end
                GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                GameTooltip:SetItemByID(button.itemID)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", GameTooltip_Hide)
            self.rows[index] = row
        end
        row.itemID = itemID
        row:SetWidth(self.rowWidth)
        row.quantity = quantity
        row:EnableMouse(itemID ~= nil)
        row.text:SetFontObject(isHeader and "GameFontNormalLarge" or (itemID and "Number14FontWhite" or "GameFontHighlight"))
        row.text:ClearAllPoints()
        row.count:SetText(itemID and ("x%d"):format(quantity) or "")
        if itemID then
            row.text:SetPoint("LEFT", row, "LEFT", 24, 0)
            row.text:SetWidth(math.max(1, self.rowWidth - 26 - row.count:GetStringWidth() - 8))
            row.count:Show()
        else
            row.text:SetPoint("LEFT", row, "LEFT", 0, 0)
            row.text:SetWidth(self.rowWidth - 2)
            row.count:Hide()
        end
        if itemID then
            row.icon:SetTexture(icon or 134400)
            row.icon:Show()
        else
            row.icon:SetTexture(nil)
            row.icon:Hide()
        end
        row.text:SetText(label)
        row.text:SetTextColor(unpack(color))
        row.divider:Hide()
        if isHeader then
            local textWidth = row.text:GetStringWidth()
            if textWidth <= self.rowWidth - 24 then
                row.divider:ClearAllPoints()
                row.divider:SetPoint("LEFT", row, "LEFT", textWidth + 10, 0)
                row.divider:SetWidth(self.rowWidth - 12 - textWidth)
                row.divider:SetColorTexture(color[1], color[2], color[3], 0.3)
                row.divider:Show()
            end
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        local height = math.max(isHeader and 26 or (itemID and 23 or 18), row.text:GetStringHeight() + 5)
        row:SetHeight(height)
        row:Show()
        y = y + height
    end
    local function Group(title, items, color)
        local ids = {}
        for id, count in pairs(items or {}) do if count > 0 then ids[#ids + 1] = id end end
        table.sort(ids)
        if #ids == 0 then return end
        if index > 0 then y = y + 10 end
        Line(title, nil, color, nil, nil, true)
        for _, id in ipairs(ids) do
            local name, _, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(id)
            icon = icon or C_Item.GetItemIconByID(id)
            if not name or quality == nil or not icon then
                self.missingNames[id] = true
                C_Item.RequestLoadItemDataByID(id)
            end
            local itemColor = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
            local nameColor = itemColor and { itemColor.r, itemColor.g, itemColor.b } or { 0.92, 0.92, 0.92 }
            Line(name or ("Item " .. id), id, nameColor, items[id], icon)
        end
    end
    Group("Missing", missing, { 1, 0.45, 0.35 })
    Group("To craft", crafting, { 1, 0.82, 0.25 })
    Group("Owned", owned, { 0.35, 0.85, 0.5 })
    Group("Customer provided", provided, { 0.35, 0.75, 1 })
    if index == 0 then Line("No item reagents required for tracked recipes.", nil, { 0.65, 0.65, 0.65 }) end
    for i = index + 1, #self.rows do self.rows[i]:Hide(); self.rows[i].itemID = nil end
    self.content:SetHeight(math.max(1, y))
    frame:SetHeight(math.min(350, math.max(85, y + 40 + (canShop and 26 or 0))))
end

function Self:OnLoaded()
    if self.events then return end
    self:HookWindows()
    local events = CreateFrame("Frame")
    self.events = events
    for _, event in ipairs({ "BAG_UPDATE_DELAYED", "TRACKED_RECIPE_UPDATE", "CURRENCY_DISPLAY_UPDATE",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
        "GET_ITEM_INFO_RECEIVED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "ADDON_LOADED",
        "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE",
        "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" }) do events:RegisterEvent(event) end
    events:SetScript("OnEvent", function(_, event, itemID)
        if event == "PLAYER_REGEN_DISABLED" then
            if self.frame then self.frame:Hide() end
        elseif event ~= "GET_ITEM_INFO_RECEIVED" or self.missingNames[itemID] then
            self:QueueRefresh()
        end
    end)
    Reagents:RegisterCallback(Reagents.Event.TrackedUpdated, self.QueueRefresh, self)
    self:QueueRefresh()
end

Addon:RegisterCallback(Addon.Event.Loaded, Self.OnLoaded, Self)
Addon:RegisterCallback(Addon.Event.InstanceSuspended, Self.Refresh, Self)
Addon:RegisterCallback(Addon.Event.InstanceResumed, Self.QueueRefresh, Self)
GUI:RegisterCallback(GUI.Event.Refresh, Self.QueueRefresh, Self)
