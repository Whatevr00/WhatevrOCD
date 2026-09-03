local _, core = ...

local CharacterSheet = core.CharacterSheet
local Integrations = {}
CharacterSheet.Integrations = Integrations

local BAG_ICON_SIZE = 12
local BAGANATOR_WIDGET_ID = "whatevr_char_sheet_upgrade_icons"
local initialized = {}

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
    return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Baganator")
end

function Integrations:RefreshBaganator()
    if not initialized.baganator then
        return
    end
    if Baganator.API.IsCornerWidgetActive
        and not Baganator.API.IsCornerWidgetActive(BAGANATOR_WIDGET_ID) then
        return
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

    Baganator.API.RegisterCornerWidget("Whatevr Upgrade Icons", BAGANATOR_WIDGET_ID, function(text, details)
        text:SetText("")
        if not IsActive() then return false end
        local snapshot = details and details.itemLink
            and CharacterSheet.Model:GetSnapshot(details.itemLink)
            or nil
        if snapshot and snapshot.pending then
            return nil
        end
        local icon = CharacterSheet:GetInlineIcon(snapshot, BAG_ICON_SIZE)
        if icon then
            text:SetText(icon)
            return true
        end
        return false
    end, function(button)
        local text = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        text:SetTextScale(1.35)
        text.padding = -2
        return text
    end, { corner = "top_left", priority = 1 })

    initialized.baganator = true
    self:RefreshBaganator()
end

local processedItemLevelLines = setmetatable({}, { __mode = "k" })
local processedUpgradeLines = setmetatable({}, { __mode = "k" })

local function GetDisplayedSnapshot(tooltip)
    if not (TooltipUtil and TooltipUtil.GetDisplayedItem) then
        return nil
    end
    local _, itemLink = TooltipUtil.GetDisplayedItem(tooltip)
    return CharacterSheet.Model:GetSnapshot(itemLink)
end

function Integrations:InitializeTooltips()
    if initialized.tooltips
        or not TooltipDataProcessor
        or not Enum
        or not Enum.TooltipDataLineType then
        return
    end

    local itemLevelType = Enum.TooltipDataLineType.ItemLevel
    local upgradeType = Enum.TooltipDataLineType.ItemUpgradeLevel
    if itemLevelType then
        TooltipDataProcessor.AddLinePreCall(itemLevelType, function(tooltip, lineData)
            if not IsActive() then return end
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
    end

    if upgradeType then
        TooltipDataProcessor.AddLinePreCall(upgradeType, function(tooltip, lineData)
            if not IsActive() then return end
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
    end
    initialized.tooltips = true
end

function Integrations:InitializeBlizzardBags()
    if initialized.bags then
        return
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("ContainerFrame.OpenBag", function()
            if IsActive() then
                CharacterSheet.Controller:Request("bags")
            end
        end, self)
        initialized.bags = true
    end
end

function Integrations:InitializeBank()
    if initialized.bank or not BankPanelItemButtonMixin then
        return
    end
    hooksecurefunc(BankPanelItemButtonMixin, "Refresh", RefreshBankButton)
    initialized.bank = true
end

function Integrations:InitializeFlyout()
    if initialized.flyout or not EquipmentFlyoutFrame then
        return
    end
    EquipmentFlyoutFrame:HookScript("OnShow", function()
        if IsActive() then
            CharacterSheet.Controller:Request("flyout")
        end
        C_Timer.After(0, function()
            if IsActive() then CharacterSheet.UI:RefreshEquipmentFlyoutButtonStyle() end
        end)
    end)
    EquipmentFlyoutFrame:HookScript("OnHide", function()
        C_Timer.After(0, function()
            if IsActive() then CharacterSheet.UI:RefreshEquipmentFlyoutButtonStyle() end
        end)
    end)
    if type(EquipmentFlyout_UpdateItems) == "function" then
        hooksecurefunc("EquipmentFlyout_UpdateItems", function()
            if IsActive() then
                CharacterSheet.Controller:Request("flyout")
            end
        end)
    end
    initialized.flyout = true
end

function Integrations:InitializeCharacterFrame()
    if initialized.character or not CharacterFrame then
        return
    end
    CharacterFrame:HookScript("OnShow", function()
        if not IsActive() then return end
        CharacterSheet.UI:HideBackground()
        CharacterSheet.UI:ShowEquipmentFlyoutButtons()
        if CharacterSheet.Controller then
            CharacterSheet.Controller:Request("character")
            CharacterSheet.Controller:Request("background")
        end
    end)
    if PaperDollSidebarTab1 then
        PaperDollSidebarTab1:HookScript("OnClick", function()
            if IsActive() then CharacterSheet.UI:ShowEquipmentFlyoutButtons() end
        end)
    end
    initialized.character = true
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
