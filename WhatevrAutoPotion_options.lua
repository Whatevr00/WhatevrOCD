local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel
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

function potion:RegisterSettings()
  if settingsRegistered then return true end
  if not core.SettingsHelpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox",
      "CreateElementInitializer", "RegisterAddOnCategory"
    )
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return false
  end
  local rootCategory = core.GetRootCategory and core:GetRootCategory()
  if not rootCategory then return false end
  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Auto Potion")

  core.SettingsHelpers:AddHeader(category, "Macro Status")
  addStatusRow(category)

  for catalogIndex = #self.Catalog, 1, -1 do
    local definition = self.Catalog[catalogIndex]
    core.SettingsHelpers:AddHeader(category, definition.label)
    for priority, item in ipairs(definition.items) do
      local currentDefinition, currentPriority, currentItem = definition, priority, item
      core.SettingsHelpers:AddCheckbox(
        category, "WHATEVROCD_AUTO_POTION_" .. currentDefinition.name:upper() .. "_" .. currentItem.id,
        ("%d. %s"):format(currentPriority, currentItem.name), true,
        function() return potion:IsItemEnabled(currentItem.id) end,
        function(value) setItemEnabled(currentItem.id, value == true) end,
        "Include this item in the generated " .. currentDefinition.name .. " macro."
      )
    end
  end
  Settings.RegisterAddOnCategory(category)
  settingsRegistered = true
  return true
end

function potion:RefreshMacroStatus()
  refreshStatusFrame()
end
