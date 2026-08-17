local addonName, core = ...

-- AUTO POTION ITEM PRIORITY
--
-- These lists are ordered from highest priority to lowest priority. When new
-- potions are released, replace or reorder entries here; the macro code below
-- does not need to change.
local MACROS = {
  {
    name = "AutoHpot",
    sequenceGroups = { "healthstone", "healthPotion" },
    items = {
      { id = 224464, group = "healthstone", name = "Demonic Healthstone" },              -- Priority 1
      { id = 5512,   group = "healthstone", name = "Healthstone" },                      -- Priority 2
      { id = 241304, group = "healthPotion", name = "Silvermoon Health Potion (Rank 2)" }, -- Priority 3
      { id = 241305, group = "healthPotion", name = "Silvermoon Health Potion (Rank 1)" }, -- Priority 4
      { id = 258138, group = "healthPotion", name = "Potent Healing Potion" },             -- Priority 5
    },
  },
  {
    name = "AutoBpot",
    items = {
      { id = 245898, name = "Fleeting Light's Potential (Rank 2)" }, -- Priority 1
      { id = 245897, name = "Fleeting Light's Potential (Rank 1)" }, -- Priority 2
      { id = 241308, name = "Light's Potential (Rank 2)" },          -- Priority 3
      { id = 241309, name = "Light's Potential (Rank 1)" },          -- Priority 4
    },
  },
}

local updateFrame
local updatePending = false

local function ensureDB()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.autoPotion = type(WhatevrOCDDB.autoPotion) == "table" and WhatevrOCDDB.autoPotion or {}
  WhatevrOCDDB.autoPotion.disabledItems = type(WhatevrOCDDB.autoPotion.disabledItems) == "table"
    and WhatevrOCDDB.autoPotion.disabledItems
    or {}
  return WhatevrOCDDB.autoPotion
end

local function isItemEnabled(itemID)
  return ensureDB().disabledItems[itemID] ~= true
end

local function getItemCount(itemID)
  if C_Item and type(C_Item.GetItemCount) == "function" then
    return C_Item.GetItemCount(itemID, false, false, false) or 0
  end
  if type(GetItemCount) == "function" then
    return GetItemCount(itemID, false, false) or 0
  end
  return 0
end

local function getHighestPriorityItem(items, group)
  for _, item in ipairs(items) do
    if (not group or item.group == group)
      and isItemEnabled(item.id)
      and getItemCount(item.id) > 0 then
      return item
    end
  end
  return nil
end

local function getLowestPriorityEnabledItem(items)
  for itemIndex = #items, 1, -1 do
    local item = items[itemIndex]
    if isItemEnabled(item.id) then
      return item
    end
  end
  return nil
end

local function findGeneralMacro(macroName)
  local numGeneralMacros = GetNumMacros()
  for macroIndex = 1, numGeneralMacros do
    local name = GetMacroInfo(macroIndex)
    if name == macroName then
      return macroIndex
    end
  end
  return nil
end

local function buildMacroBody(macroDefinition)
  if not macroDefinition.sequenceGroups then
    local item = getHighestPriorityItem(macroDefinition.items)
      or getLowestPriorityEnabledItem(macroDefinition.items)
    if not item then
      return "#showtooltip"
    end
    return ("#showtooltip item:%d\n/use item:%d"):format(item.id, item.id)
  end

  local sequenceItems = {}
  for _, group in ipairs(macroDefinition.sequenceGroups) do
    local item = getHighestPriorityItem(macroDefinition.items, group)
    if item then
      sequenceItems[#sequenceItems + 1] = item
    end
  end

  if #sequenceItems == 0 then
    local fallbackItem = getLowestPriorityEnabledItem(macroDefinition.items)
    if not fallbackItem then
      return "#showtooltip"
    end
    return ("#showtooltip item:%d\n/use item:%d"):format(fallbackItem.id, fallbackItem.id)
  end
  if #sequenceItems == 1 then
    local item = sequenceItems[1]
    return ("#showtooltip item:%d\n/use item:%d"):format(item.id, item.id)
  end

  local itemTokens = {}
  for _, item in ipairs(sequenceItems) do
    itemTokens[#itemTokens + 1] = "item:" .. item.id
  end
  return "#showtooltip\n/castsequence reset=combat " .. table.concat(itemTokens, ", ")
end

local function createOrUpdateMacro(macroDefinition)
  local macroIndex = findGeneralMacro(macroDefinition.name)
  local body = buildMacroBody(macroDefinition)

  if not macroIndex then
    CreateMacro(macroDefinition.name, "INV_MISC_QUESTIONMARK", body, false)
    return
  end

  local _, _, currentBody = GetMacroInfo(macroIndex)
  if currentBody ~= body then
    EditMacro(macroIndex, macroDefinition.name, nil, body)
  end
end

local function updateMacros()
  if InCombatLockdown and InCombatLockdown() then
    updatePending = true
    return
  end

  updatePending = false
  for _, macroDefinition in ipairs(MACROS) do
    createOrUpdateMacro(macroDefinition)
  end
end

local function initializeMacroUpdates()
  if updateFrame then
    return
  end

  updateFrame = CreateFrame("Frame")
  updateFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  updateFrame:RegisterEvent("BAG_UPDATE_DELAYED")
  updateFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  updateFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" and not updatePending then
      return
    end
    updateMacros()
  end)

  updateMacros()
end

local function addSettingsHeader(category, text)
  if SettingsPanel
    and SettingsPanel.GetLayout
    and type(CreateSettingsListSectionHeaderInitializer) == "function" then
    local layout = SettingsPanel:GetLayout(category)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
  end
end

local function getItemLink(item)
  if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
    C_Item.RequestLoadItemDataByID(item.id)
  end

  local itemLink
  if C_Item and type(C_Item.GetItemInfo) == "function" then
    itemLink = select(2, C_Item.GetItemInfo(item.id))
  elseif type(GetItemInfo) == "function" then
    itemLink = select(2, GetItemInfo(item.id))
  end

  return itemLink or ("|cffffffff|Hitem:%d|h[%s]|h|r"):format(item.id, item.name)
end

local function addItemTooltipToInitializer(initializer, itemID)
  if not initializer or type(initializer.InitFrame) ~= "function" then
    return
  end

  local originalInitFrame = initializer.InitFrame
  function initializer:InitFrame(frame)
    originalInitFrame(self, frame)
    if not frame or not frame.Tooltip then
      return
    end

    frame.Tooltip:SetScript("OnEnter", function(owner)
      GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink("item:" .. itemID)
      GameTooltip:Show()
    end)
    frame.Tooltip:SetScript("OnLeave", function(owner)
      if GameTooltip:IsOwned(owner) then
        GameTooltip:Hide()
      end
    end)
  end
end

local function addMacroItemSettings(category, macroName, settingGroup)
  if not Settings.RegisterProxySetting or not Settings.CreateCheckbox then
    return
  end

  local selectedMacro
  for _, macroDefinition in ipairs(MACROS) do
    if macroDefinition.name == macroName then
      selectedMacro = macroDefinition
      break
    end
  end
  if not selectedMacro then
    return
  end

  for priority, item in ipairs(selectedMacro.items) do
    local itemID = item.id
    local setting = Settings.RegisterProxySetting(
      category,
      "WHATEVROCD_AUTO_POTION_" .. settingGroup .. "_" .. itemID,
      Settings.VarType.Boolean,
      ("%d. %s"):format(priority, getItemLink(item)),
      Settings.Default.True,
      function()
        return isItemEnabled(itemID)
      end,
      function(value)
        ensureDB().disabledItems[itemID] = value == true and nil or true
        updateMacros()
      end
    )
    local initializer = Settings.CreateCheckbox(
      category,
      setting,
      ("Allow %s to use this item when it is selected by the priority rules."):format(macroName)
    )
    addItemTooltipToInitializer(initializer, itemID)
  end
end

local function createSettingsPanel()
  if not Settings
    or not Settings.RegisterVerticalLayoutSubcategory
    or not Settings.RegisterAddOnCategory
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return
  end

  local rootCategory = core and core.GetRootCategory and core:GetRootCategory() or nil
  if not rootCategory then
    return
  end

  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Auto Potion")
  addSettingsHeader(category, "Auto Battle Potion")
  addMacroItemSettings(category, "AutoBpot", "BATTLE")
  addSettingsHeader(category, "Auto Health Potion")
  addMacroItemSettings(category, "AutoHpot", "HEALTH")
  Settings.RegisterAddOnCategory(category)
end

local module = {
  id = "autopotion",
  name = "Auto Potion",
  description = "Automatically use configured potions.",
  defaultEnabled = true,
}

function module:OnEnable()
  createSettingsPanel()
  initializeMacroUpdates()
end

if core and type(core.RegisterModule) == "function" then
  core:RegisterModule(module.id, module)
else
  local startup = CreateFrame("Frame")
  startup:RegisterEvent("ADDON_LOADED")
  startup:SetScript("OnEvent", function(_, _, loadedAddon)
    if loadedAddon == addonName then
      module:OnEnable()
    end
  end)
end
