local _, core = ...
local potion = core.AutoPotion
if not potion then return end

local settingsRegistered = false
local statusFrame

local function setItemEnabled(itemID, enabled)
  if not potion:SetItemEnabled(itemID, enabled) then return end
  potion:ScheduleMacroUpdate()
end

local function statusText(definition, status)
  local prefix = definition.name .. ": "
  if not status then return "|cff888888" .. prefix .. "Waiting for player login.|r" end
  if status.state == "ready" then return "|cff80ff80" .. prefix .. "|r" .. status.message end
  if status.state == "waiting" then return "|cffffcc00" .. prefix .. status.message .. "|r" end
  return "|cffff6060" .. prefix .. status.message .. "|r"
end

local function refreshStatusFrame()
  if not statusFrame or not statusFrame.autoPotionStatusControls then return end
  local statuses = potion:GetMacroStatuses()
  local health, battle
  for _, definition in ipairs(potion.Catalog) do
    if definition.name == "AutoHpot" then health = statusText(definition, statuses[definition.name]) end
    if definition.name == "AutoBpot" then battle = statusText(definition, statuses[definition.name]) end
  end
  statusFrame.autoPotionStatusControls.health:SetText(health or "")
  statusFrame.autoPotionStatusControls.battle:SetText(battle or "")
end

local function initializeStatusFrame(frame)
  if not frame.cbrHandles then frame.cbrHandles = Settings.CreateCallbackHandleContainer() end
  local controls = frame.autoPotionStatusControls
  if not controls then
    controls = {}
    frame.autoPotionStatusControls = controls
    controls.health = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    controls.health:SetPoint("TOPLEFT", 16, -12)
    controls.health:SetPoint("RIGHT", -170, 0)
    controls.health:SetJustifyH("LEFT")
    controls.battle = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    controls.battle:SetPoint("TOPLEFT", controls.health, "BOTTOMLEFT", 0, -8)
    controls.battle:SetPoint("RIGHT", -170, 0)
    controls.battle:SetJustifyH("LEFT")
    controls.button = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
    controls.button:SetSize(138, 28)
    controls.button:SetPoint("RIGHT", -16, 0)
    controls.button:SetText("Rebuild Macros")
    controls.button:SetScript("OnClick", function() potion:ForceMacroRebuild() end)
  end
  statusFrame = frame
  controls.health:Show()
  controls.battle:Show()
  controls.button:Show()
  refreshStatusFrame()
end

local function addStatusRow(category)
  local initializer = Settings.CreateElementInitializer("WhatevrOCD_AutoPotionStatusRowTemplate", {})
  function initializer:GetExtent() return 68 end
  function initializer:InitFrame(frame) initializeStatusFrame(frame) end
  SettingsPanel:GetLayout(category):AddInitializer(initializer)
end

local function addHeader(category, text)
  if type(CreateSettingsListSectionHeaderInitializer) == "function" then
    SettingsPanel:GetLayout(category):AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
  end
end

function potion:RegisterSettings()
  if settingsRegistered then return end
  if not Settings
    or not Settings.RegisterVerticalLayoutSubcategory
    or not Settings.RegisterProxySetting
    or not Settings.CreateCheckbox
    or not Settings.CreateElementInitializer
    or not Settings.RegisterAddOnCategory
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return
  end
  local rootCategory = core.GetRootCategory and core:GetRootCategory()
  if not rootCategory then return end
  settingsRegistered = true
  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Auto Potion")

  addHeader(category, "Macro Status")
  addStatusRow(category)

  for catalogIndex = #self.Catalog, 1, -1 do
    local definition = self.Catalog[catalogIndex]
    addHeader(category, definition.label)
    for priority, item in ipairs(definition.items) do
      local currentDefinition, currentPriority, currentItem = definition, priority, item
      local setting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_AUTO_POTION_" .. currentDefinition.name:upper() .. "_" .. currentItem.id,
        Settings.VarType.Boolean,
        ("%d. %s"):format(currentPriority, currentItem.name),
        Settings.Default.True,
        function() return potion:IsItemEnabled(currentItem.id) end,
        function(value) setItemEnabled(currentItem.id, value == true) end
      )
      Settings.CreateCheckbox(
        category,
        setting,
        "Include this item in the generated " .. currentDefinition.name .. " macro."
      )
    end
  end
  Settings.RegisterAddOnCategory(category)
end

function potion:RefreshMacroStatus()
  refreshStatusFrame()
end
