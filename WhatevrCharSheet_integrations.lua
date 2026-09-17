local _, core = ...

local CharacterSheet = core.CharacterSheet
local Integrations = {}
CharacterSheet.Integrations = Integrations

local BAG_ICON_SIZE = 12
local BAGANATOR_WIDGET_ID = "whatevr_char_sheet_upgrade_icons"
local initialized = {}
local SafeCall = assert(core.SafeCall, "WhatevrOCD safe call helper must load first")
local function RunIntegration(id, callback)
    return core:RunProtected("characterSheet.integration." .. id, "Character Sheet integration '" .. id .. "'", callback)
end

local function InstallScriptHook(id, target, event, callback)
    if initialized[id] then return true end
    if not target or type(target.HookScript) ~= "function" then return false end
    local succeeded = pcall(target.HookScript, target, event, callback)
    if succeeded then initialized[id] = true end
    return succeeded
end

local function InstallSecureHook(id, target, method, callback)
    if initialized[id] then return true end
    local succeeded
    if method then succeeded = pcall(hooksecurefunc, target, method, callback)
    else succeeded = pcall(hooksecurefunc, target, callback) end
    if succeeded then initialized[id] = true end
    return succeeded
end

local function IsActive()
    return CharacterSheet.Controller and CharacterSheet.Controller.active == true
end

local function GetButtonLocation(button)
    if not button then
        return nil
    end
    if button.GetItemLocation then
        local location = button:GetItemLocation()
        if location then
            return location
        end
    end
    if button.GetBagID and button.GetID then
        local bagID, slotID = button:GetBagID(), button:GetID()
        if bagID ~= nil and slotID ~= nil then
            return CharacterSheet.Model:CreateBagLocation(bagID, slotID)
        end
    end
    return nil
end

local function RefreshContainerFrame(frame)
    if not frame or not frame.EnumerateValidItems then
        return
    end
    for _, button in frame:EnumerateValidItems() do
        CharacterSheet.UI:ApplyUpgradeIcon(button, IsActive() and GetButtonLocation(button) or nil, BAG_ICON_SIZE)
    end
end

function Integrations:RefreshVisibleBags()
    local visited = {}
    local combined = _G.ContainerFrameCombinedBags
    if combined and combined:IsShown() then
        visited[combined] = true
        RefreshContainerFrame(combined)
    end
    local container = _G.ContainerFrameContainer or UIParent
    if container and type(container.ContainerFrames) == "table" then
        for _, frame in ipairs(container.ContainerFrames) do
            if frame:IsShown() and not visited[frame] then
                visited[frame] = true
                RefreshContainerFrame(frame)
            end
        end
    end
    if type(ContainerFrameUtil_EnumerateContainerFrames) == "function" then
        for _, frame in ContainerFrameUtil_EnumerateContainerFrames() do
            if frame:IsShown() and not visited[frame] then
                visited[frame] = true
                RefreshContainerFrame(frame)
            end
        end
    end
end

local function RefreshBankButton(button)
    if not IsActive() then
        CharacterSheet.UI:ApplyUpgradeIcon(button, nil, BAG_ICON_SIZE)
        return
    end
    local source = GetButtonLocation(button)
    if not source and button.GetBankTabID and button.GetContainerSlotID then
        source = CharacterSheet.Model:CreateBagLocation(button:GetBankTabID(), button:GetContainerSlotID())
    end
    CharacterSheet.UI:ApplyUpgradeIcon(button, source, BAG_ICON_SIZE)
end

local function SafeRefreshBankButton(button)
    RunIntegration("bank", function() RefreshBankButton(button) end)
end

function Integrations:RefreshLoot()
    if not (LootFrame and LootFrame:IsShown() and LootFrame.ScrollBox) then
        return
    end
    for slotID = 1, GetNumLootItems() do
        local element = LootFrame.ScrollBox:FindFrameByPredicate(function(frame)
            return frame.GetSlotIndex and frame:GetSlotIndex() == slotID
        end)
        if element and element.Item then
            CharacterSheet.UI:ApplyUpgradeIcon(element.Item, IsActive() and GetLootSlotLink(slotID) or nil, BAG_ICON_SIZE)
        end
    end
end

local function ResolveFlyoutLocation(encodedLocation)
    if type(encodedLocation) == "table" then
        return encodedLocation
    end
    if type(encodedLocation) ~= "number" or not EquipmentManager_GetLocationData then
        return nil
    end

    local data = EquipmentManager_GetLocationData(encodedLocation)
    if not data then
        return nil
    end
    if data.isBags and data.bag ~= nil and data.slot ~= nil then
        return CharacterSheet.Model:CreateBagLocation(data.bag, data.slot)
    end
    if data.isPlayer and data.slot then
        return CharacterSheet.Model:CreateEquipmentLocation(data.slot)
    end
    if data.isBank and data.bag ~= nil and data.slot ~= nil then
        return CharacterSheet.Model:CreateBagLocation(data.bag, data.slot)
    end

    -- Guarded compatibility path for Blizzard's encoded direct-bank slots.
    if data.isBank and data.slot and Enum and Enum.BagIndex and Enum.BagIndex.Bank then
        local bankSlot = data.slot > 63 and data.slot - 63 or data.slot
        return CharacterSheet.Model:CreateBagLocation(Enum.BagIndex.Bank, bankSlot)
    end
    return nil
end

function Integrations:RefreshFlyout()
    local frame = EquipmentFlyoutFrame
    if not (frame and frame:IsShown() and type(frame.buttons) == "table") then
        return
    end
    for _, button in ipairs(frame.buttons) do
        if button then
            CharacterSheet.UI:ApplyUpgradeIcon(button, IsActive() and ResolveFlyoutLocation(button.location) or nil, BAG_ICON_SIZE)
        end
    end
end

local function IsBaganatorLoaded()
    local succeeded, loaded = SafeCall(C_AddOns and C_AddOns.IsAddOnLoaded, "Baganator")
    return succeeded and loaded == true
end

function Integrations:RefreshBaganator()
    if not initialized.baganator then
        return
    end
    if Baganator.API.IsCornerWidgetActive then
        local succeeded, active = SafeCall(Baganator.API.IsCornerWidgetActive, BAGANATOR_WIDGET_ID)
        if not succeeded or not active then return end
    end
    local reason = Baganator.Constants
        and Baganator.Constants.RefreshReason
        and Baganator.Constants.RefreshReason.ItemWidgets
    if core.RequestBaganatorRefresh then core:RequestBaganatorRefresh(reason) end
end

function Integrations:InitializeBaganator()
    if initialized.baganator or not IsBaganatorLoaded() then
        return
    end
    if not (Baganator and Baganator.API and Baganator.API.RegisterCornerWidget) then
        return
    end

    local succeeded = pcall(Baganator.API.RegisterCornerWidget, "Whatevr Upgrade Icons", BAGANATOR_WIDGET_ID, function(text, details)
        local ran, visible = pcall(function()
            text:SetText("")
            if not IsActive() then return false end
            local snapshot = details and details.itemLink
                and CharacterSheet.Model:GetSnapshot(details.itemLink)
                or nil
            if snapshot and snapshot.pending then return nil end
            local icon = CharacterSheet:GetInlineIcon(snapshot, BAG_ICON_SIZE)
            if icon then text:SetText(icon); return true end
            return false
        end)
        return ran and visible or false
    end, function(button)
        local ran, text = pcall(function()
            local value = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
            value:SetTextScale(1.35)
            value.padding = -2
            return value
        end)
        return ran and text or nil
    end, { corner = "top_left", priority = 1 })

    if succeeded then
        initialized.baganator = true
        self:RefreshBaganator()
    end
end

local processedItemLevelLines = setmetatable({}, { __mode = "k" })
local processedUpgradeLines = setmetatable({}, { __mode = "k" })

local function GetDisplayedSnapshot(tooltip)
    if not (TooltipUtil and TooltipUtil.GetDisplayedItem) then
        return nil
    end
    local _, itemLink = TooltipUtil.GetDisplayedItem(tooltip)
    return CharacterSheet.Model:GetCachedSnapshot(itemLink)
end

function Integrations:InitializeTooltips()
    if initialized.tooltips
        or not TooltipDataProcessor
        or not Enum
        or not Enum.TooltipDataLineType
        or type(TooltipDataProcessor.AddLinePreCall) ~= "function" then
        return
    end

    local itemLevelType = Enum.TooltipDataLineType.ItemLevel
    local upgradeType = Enum.TooltipDataLineType.ItemUpgradeLevel
    if itemLevelType and not initialized.tooltipItemLevel then
        local succeeded = pcall(TooltipDataProcessor.AddLinePreCall, itemLevelType, function(tooltip, lineData)
            RunIntegration("tooltipItemLevel", function()
            if not IsActive() then return end
            if type(lineData) ~= "table" or (issecretvalue and issecretvalue(lineData)) then return end
            if processedItemLevelLines[lineData] then
                return
            end
            processedItemLevelLines[lineData] = true
            local snapshot = GetDisplayedSnapshot(tooltip)
            if not snapshot or not snapshot.hasVisibleUpgrade
                or not snapshot.itemLevel
                or not snapshot.maxItemLevel
                or snapshot.maxItemLevel <= snapshot.itemLevel then
                return
            end
            if type(lineData.leftText) == "string" then
                lineData.leftText = lineData.leftText .. "/" .. snapshot.maxItemLevel
            end
            end)
        end)
        if succeeded then initialized.tooltipItemLevel = true end
    end

    if upgradeType and not initialized.tooltipUpgrade then
        local succeeded = pcall(TooltipDataProcessor.AddLinePreCall, upgradeType, function(tooltip, lineData)
            RunIntegration("tooltipUpgrade", function()
            if not IsActive() then return end
            if type(lineData) ~= "table" or (issecretvalue and issecretvalue(lineData)) then return end
            if processedUpgradeLines[lineData] then
                return
            end
            processedUpgradeLines[lineData] = true
            local snapshot = GetDisplayedSnapshot(tooltip)
            local icon = CharacterSheet:GetInlineIcon(snapshot, 20)
            if not icon then
                return
            end
            if type(lineData.leftText) == "string" then
                lineData.leftText = icon .. " " .. lineData.leftText
            elseif type(lineData.rightText) == "string" then
                lineData.rightText = icon .. " " .. lineData.rightText
            end
            end)
        end)
        if succeeded then initialized.tooltipUpgrade = true end
    end
    initialized.tooltips = (not itemLevelType or initialized.tooltipItemLevel)
        and (not upgradeType or initialized.tooltipUpgrade)
end

function Integrations:InitializeBlizzardBags()
    if initialized.bags then
        return
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        local succeeded = pcall(EventRegistry.RegisterCallback, EventRegistry, "ContainerFrame.OpenBag", function()
            RunIntegration("bags", function()
                if IsActive() then CharacterSheet.Controller:Request("bags") end
            end)
        end, self)
        if succeeded then initialized.bags = true end
    end
end

function Integrations:InitializeBank()
    if initialized.bank or not BankPanelItemButtonMixin then
        return
    end
    InstallSecureHook("bank", BankPanelItemButtonMixin, "Refresh", SafeRefreshBankButton)
end

function Integrations:InitializeFlyout()
    if not EquipmentFlyoutFrame then
        return
    end
    InstallScriptHook("flyoutShow", EquipmentFlyoutFrame, "OnShow", function()
        RunIntegration("flyoutShow", function()
            if IsActive() then CharacterSheet.Controller:Request("flyout") end
            core:Defer("characterSheet.flyoutStyle", 0, function()
                if IsActive() then CharacterSheet.UI:RefreshEquipmentFlyoutButtonStyle() end
            end, "characterSheet")
        end)
    end)
    InstallScriptHook("flyoutHide", EquipmentFlyoutFrame, "OnHide", function()
        RunIntegration("flyoutHide", function()
            core:Defer("characterSheet.flyoutStyle", 0, function()
                if IsActive() then CharacterSheet.UI:RefreshEquipmentFlyoutButtonStyle() end
            end, "characterSheet")
        end)
    end)
    if type(EquipmentFlyout_UpdateItems) == "function" and not initialized.flyoutUpdate then
        InstallSecureHook("flyoutUpdate", "EquipmentFlyout_UpdateItems", nil, function()
            RunIntegration("flyoutUpdate", function()
                if IsActive() then CharacterSheet.Controller:Request("flyout") end
            end)
        end)
    end
    initialized.flyout = initialized.flyoutShow and initialized.flyoutHide
        and (type(EquipmentFlyout_UpdateItems) ~= "function" or initialized.flyoutUpdate)
end

function Integrations:InitializeCharacterFrame()
    if not CharacterFrame then
        return
    end
    InstallScriptHook("characterShow", CharacterFrame, "OnShow", function()
        RunIntegration("characterShow", function()
            if not IsActive() then return end
            CharacterSheet.UI:HideBackground()
            CharacterSheet.UI:ShowEquipmentFlyoutButtons()
            if CharacterSheet.Controller then
                CharacterSheet.Controller:InvalidateDisplayCache()
                CharacterSheet.Controller:Request("character")
                CharacterSheet.Controller:Request("background")
            end
        end)
    end)
    if PaperDollSidebarTab1 and not initialized.paperDollClick then
        InstallScriptHook("paperDollClick", PaperDollSidebarTab1, "OnClick", function()
            RunIntegration("paperDollClick", function()
                if IsActive() then CharacterSheet.UI:ShowEquipmentFlyoutButtons() end
            end)
        end)
    end
    initialized.character = initialized.characterShow
        and (not PaperDollSidebarTab1 or initialized.paperDollClick)
end

function Integrations:InitializeAvailable(loadedAddon)
    self:InitializeTooltips()
    self:InitializeCharacterFrame()
    self:InitializeBlizzardBags()
    self:InitializeBank()
    self:InitializeFlyout()
    if loadedAddon == "Baganator" or IsBaganatorLoaded() then
        self:InitializeBaganator()
    end
end

function Integrations:RefreshAllVisible()
    CharacterSheet.UI:RefreshCharacterSlots()
    self:RefreshVisibleBags()
    self:RefreshLoot()
    self:RefreshFlyout()
    self:RefreshBaganator()
    CharacterSheet.UI:HideBackground()
end

function Integrations:Shutdown()
    if initialized.bags and EventRegistry and type(EventRegistry.UnregisterCallback) == "function" then
        EventRegistry:UnregisterCallback("ContainerFrame.OpenBag", self)
        initialized.bags = false
    end
    self:RefreshAllVisible()
    CharacterSheet.UI:RestoreEquipmentFlyoutButtonStyle()
end
