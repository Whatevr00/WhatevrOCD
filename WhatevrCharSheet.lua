local _, core = ...
local Unpack = unpack or table.unpack

local CharacterSheet = core.CharacterSheet
local inventoryRefreshPending = false
local inventoryListenerRegistered = false
local Controller = {
    dirty = {},
    dirtyEquipmentSlots = {},
    active = false,
}
CharacterSheet.Controller = Controller

local function ResetDirtyState(controller)
    wipe(controller.dirty)
    wipe(controller.dirtyEquipmentSlots)
end

function Controller:InvalidateDisplayCache()
    CharacterSheet.Model:InvalidateAll()
    CharacterSheet.UI:ClearAllSignatures()
end

function Controller:Request(kind, value)
    if not self.active then
        return
    end

    if kind == "equipmentSlot" and value then
        self.dirty.character = true
        self.dirtyEquipmentSlots[value] = true
    elseif kind == "settings" then
        self.dirty.settings = true
        self.dirty.character = true
        self.dirty.bags = true
        self.dirty.loot = true
        self.dirty.flyout = true
        self.dirty.baganator = true
    else
        self.dirty[kind or "all"] = true
    end

    core:Defer("characterSheet.flush", 0, function()
        self:Flush()
    end, "characterSheet")
end

function Controller:Flush()
    if not self.active then
        ResetDirtyState(self)
        return
    end

    -- Detach this batch before refreshing: hooks can request another refresh.
    local dirty, equipmentSlots = self.dirty, self.dirtyEquipmentSlots
    self.dirty, self.dirtyEquipmentSlots = {}, {}
    if dirty.settings then CharacterSheet.UI:ClearAllSignatures() end
    if dirty.all or dirty.settings then
        CharacterSheet.Integrations:RefreshAllVisible()
        return
    end

    if dirty.character then
        local slots = next(equipmentSlots) and equipmentSlots or nil
        CharacterSheet.UI:RefreshCharacterSlots(slots)
    end
    if dirty.bags then
        CharacterSheet.Integrations:RefreshVisibleBags()
    end
    if dirty.loot then
        CharacterSheet.Integrations:RefreshLoot()
    end
    if dirty.flyout then
        CharacterSheet.Integrations:RefreshFlyout()
    end
    if dirty.baganator then
        CharacterSheet.Integrations:RefreshBaganator()
    end
    if dirty.background then
        CharacterSheet.UI:HideBackground()
    end

end

local eventFrame = CreateFrame("Frame")

local function RefreshAfterItemData(itemID, succeeded)
    if succeeded == false then return end
    if CharacterSheet.Model:InvalidatePendingItemID(itemID) then Controller:Request("all") end
end

local function RequestInventoryRefresh()
    if core.IsInventoryBatchActive and core:IsInventoryBatchActive() then
        inventoryRefreshPending = true
        return
    end
    Controller:Request("bags")
    Controller:Request("flyout")
end

local function HandleInventoryBatch(active)
    if not active and inventoryRefreshPending then
        inventoryRefreshPending = false
        RequestInventoryRefresh()
    end
end

local function DispatchEvent(_, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        Controller:InvalidateDisplayCache()
        CharacterSheet.Integrations:InitializeAvailable()
        Controller:Request("all")
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "SOCKET_INFO_UPDATE" or event == "PLAYER_LEVEL_UP"
        or (event == "UNIT_INVENTORY_CHANGED" and (...) == "player") then
        Controller:InvalidateDisplayCache()
        Controller:Request("character")
        Controller:Request("flyout")
    elseif event == "BAG_UPDATE_DELAYED" then
        RequestInventoryRefresh()
    elseif event == "LOOT_OPENED" or event == "LOOT_SLOT_CLEARED" then
        Controller:Request("loot")
    elseif event == "BANKFRAME_OPENED"
        or event == "PLAYERBANKSLOTS_CHANGED" then
        Controller:Request("flyout")
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        RefreshAfterItemData(...)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if CharacterSheet.UI.pendingFlyoutButtons then
            CharacterSheet.UI:ShowEquipmentFlyoutButtons()
        elseif CharacterSheet.UI.pendingFlyoutButtonStyle then
            CharacterSheet.UI:RefreshEquipmentFlyoutButtonStyle()
        end
    elseif event == "ADDON_LOADED" then
        local loadedAddon = ...
        CharacterSheet.Integrations:InitializeAvailable(loadedAddon)
        if loadedAddon == "Baganator" then
            Controller:Request("baganator")
        end
    end
end

eventFrame:SetScript("OnEvent",function(frame,event,...)
    local arguments={ n=select("#",...), ... }
    core:RunProtected("characterSheet.event." .. tostring(event),"Character Sheet event '" .. tostring(event) .. "'",function()
        DispatchEvent(frame,event,Unpack(arguments,1,arguments.n))
    end)
end)

local function RegisterEvents()
    if Controller.eventsRegistered then
        return
    end
    local events = {
        "PLAYER_ENTERING_WORLD",
        "PLAYER_EQUIPMENT_CHANGED",
        "SOCKET_INFO_UPDATE",
        "PLAYER_LEVEL_UP",
        "BAG_UPDATE_DELAYED",
        "LOOT_OPENED",
        "LOOT_SLOT_CLEARED",
        "BANKFRAME_OPENED",
        "PLAYERBANKSLOTS_CHANGED",
        "GET_ITEM_INFO_RECEIVED",
        "ITEM_DATA_LOAD_RESULT",
        "PLAYER_REGEN_ENABLED",
        "ADDON_LOADED",
    }
    for _, event in ipairs(events) do
        eventFrame:RegisterEvent(event)
    end
    eventFrame:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
    Controller.eventsRegistered = true
end

local module = {
    id = "characterSheet",
    name = "Character Sheet",
    defaultEnabled = true,
}

function module:OnEnable()
    if Controller.active then
        return
    end
    CharacterSheet.Model:InitializeDatabase()
    Controller.active = true
    if not inventoryListenerRegistered then
        inventoryListenerRegistered = core:RegisterInventoryBatchListener("characterSheet", HandleInventoryBatch) == true
    end
    RegisterEvents()
    CharacterSheet.Integrations:InitializeAvailable()
    core:TryOptionalRegistration("settings.characterSheet", function() return CharacterSheet.Options:Register() end, 20)
    CharacterSheet.UI:HideBackground()
    Controller:Request("all")
end

function module:OnDisable()
    core:CancelDeferredOwner("characterSheet")
    Controller.active = false
    inventoryRefreshPending = false
    if inventoryListenerRegistered then
        inventoryListenerRegistered = not core:UnregisterInventoryBatchListener("characterSheet", HandleInventoryBatch)
    end
    eventFrame:UnregisterAllEvents()
    Controller.eventsRegistered = false
    ResetDirtyState(Controller)
    CharacterSheet.Integrations:Shutdown()
    CharacterSheet.UI:ClearCharacterSlots()
    CharacterSheet.UI:RestoreBackground()
end

core:RegisterModule(module.id, module)
