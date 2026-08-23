local _, core = ...
local junk = core.AutoJunkLoot
if not junk or not junk.Rules or not junk.Seller then return end

local eventFrame = CreateFrame("Frame")
local runtimeEnabled = false
local slashRegistered = false

local function onEvent(self, event, ...)
  if event == "ADDON_LOADED" then
    local loadedAddon = ...
    if loadedAddon == "Baganator" and junk:RegisterBaganatorPlugin() then
      self:UnregisterEvent("ADDON_LOADED")
      junk:RequestBaganatorRefresh()
    end
    return
  end

  if event == "MERCHANT_SHOW" then
    junk:UpdateMerchantButton()
    if not InCombatLockdown() then junk.Seller:ScheduleStart() end
  elseif event == "MERCHANT_CLOSED" or event == "PLAYER_REGEN_DISABLED" then
    junk.Seller:Cancel()
  elseif event == "BAG_UPDATE_DELAYED" or event == "ITEM_UNLOCKED" then
    junk.Seller:CheckPending()
    if event == "BAG_UPDATE_DELAYED" and not junk.Seller:IsActive() then
      junk.Rules:InvalidateEquipmentSets()
    end
  elseif event == "EQUIPMENT_SETS_CHANGED" then
    junk.Rules:InvalidateEquipmentSets()
    junk:RequestBaganatorRefresh()
  elseif event == "BAG_SLOT_FLAGS_UPDATED" then
    junk:RequestBaganatorRefresh()
  elseif event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
    local itemID = ...
    local relevant = junk.Rules:InvalidateItemData(itemID)
    junk:OnItemData(itemID)
    relevant = junk.Seller:OnItemData(itemID) or relevant
    if relevant then junk:RequestBaganatorRefresh() end
  end
end

local function enableRuntime()
  if runtimeEnabled then return end
  runtimeEnabled = true
  junk.enabled = true
  eventFrame:RegisterEvent("MERCHANT_SHOW")
  eventFrame:RegisterEvent("MERCHANT_CLOSED")
  eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
  eventFrame:RegisterEvent("ITEM_UNLOCKED")
  eventFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
  eventFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  eventFrame:RegisterEvent("EQUIPMENT_SETS_CHANGED")
  eventFrame:RegisterEvent("BAG_SLOT_FLAGS_UPDATED")
  eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
  if not junk:RegisterBaganatorPlugin() then eventFrame:RegisterEvent("ADDON_LOADED") end
  eventFrame:SetScript("OnEvent", onEvent)
end

local function disableRuntime()
  if not runtimeEnabled then return end
  runtimeEnabled = false
  junk.enabled = false
  junk.Seller:Cancel()
  eventFrame:UnregisterAllEvents()
  eventFrame:SetScript("OnEvent", nil)
  junk:RequestBaganatorRefresh()
end

local function slashHandler()
  junk:ToggleManager()
end

local module = {
  id = "autoJunkLoot",
  name = "Auto Junk Loot",
  description = "Identifies protected junk, optionally marks it in Baganator, and sells it with verification.",
  defaultEnabled = true,
}

function module:OnEnable()
  junk:InitializeStore()
  junk:SetUIEnabled(true)
  junk:RegisterSettings()
  enableRuntime()
  if not slashRegistered and type(core.RegisterSlashSubcommand) == "function" then
    core:RegisterSlashSubcommand("junk", slashHandler)
    slashRegistered = true
  end
end

function module:OnDisable()
  disableRuntime()
  junk:SetUIEnabled(false)
  if slashRegistered and core.slashSubcommands and core.slashSubcommands.junk == slashHandler then
    core.slashSubcommands.junk = nil
    slashRegistered = false
  end
end

core:RegisterModule(module.id, module)
