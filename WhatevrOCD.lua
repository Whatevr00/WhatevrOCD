local addonName, core = ...

core.modules = core.modules or {}
core.slashSubcommands = core.slashSubcommands or {}

function core:RegisterSlashSubcommand(command, handler)
  if type(command) ~= "string" or command == "" or type(handler) ~= "function" then
    return
  end
  self.slashSubcommands[command:lower()] = handler
end

SLASH_WHATEVROCD1 = "/what"
local legacyWhatHandlers = {}

local function dispatchWhatCommand(message)
  local command = type(message) == "string" and message:match("^%s*(%S+)") or nil
  command = command and command:lower() or ""
  local handler = core.slashSubcommands[command]
  if handler then
    handler(message)
    return
  end

  if command == "currency" then
    for _, legacyHandler in pairs(legacyWhatHandlers) do
      legacyHandler(message)
    end
    return
  end

  local commands = {}
  for registeredCommand in pairs(core.slashSubcommands) do
    commands[#commands + 1] = "/what " .. registeredCommand
  end
  table.sort(commands)
  print("|cff80c0ffWhatevrOCD|r: Available commands: " .. table.concat(commands, ", "))
end

local function shareWhatSlashCommand()
  local currencyHandler = SlashCmdList.WHATEVRCURRENCY
  if type(currencyHandler) == "function" and currencyHandler ~= dispatchWhatCommand then
    legacyWhatHandlers.WHATEVRCURRENCY = currencyHandler
  end

  SlashCmdList.WHATEVROCD = dispatchWhatCommand
  if legacyWhatHandlers.WHATEVRCURRENCY then
    SlashCmdList.WHATEVRCURRENCY = dispatchWhatCommand
  end
end

shareWhatSlashCommand()

local slashCompatibility = CreateFrame("Frame")
slashCompatibility:RegisterEvent("ADDON_LOADED")
slashCompatibility:SetScript("OnEvent", function(_, _, loadedAddon)
  if loadedAddon == "WhatevrCurrency" then
    shareWhatSlashCommand()
  end
end)

local function ensureCoreDB()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.core = WhatevrOCDDB.core or {}
  WhatevrOCDDB.core.modulesEnabled = WhatevrOCDDB.core.modulesEnabled or {}
end

function core:RegisterModule(moduleID, moduleDef)
  if type(moduleID) ~= "string" or moduleID == "" or type(moduleDef) ~= "table" then
    return
  end

  moduleDef.id = moduleID
  if moduleDef.defaultEnabled == nil then
    moduleDef.defaultEnabled = true
  end
  if moduleDef.showInModules == nil then
    moduleDef.showInModules = true
  end

  if WhatevrOCDDB and WhatevrOCDDB.core and WhatevrOCDDB.core.modulesEnabled and WhatevrOCDDB.core.modulesEnabled[moduleID] == nil then
    WhatevrOCDDB.core.modulesEnabled[moduleID] = moduleDef.defaultEnabled == true
  end

  self.modules[moduleID] = moduleDef
end

function core:GetRootCategory()
  return self.rootCategory
end

function core:IsModuleEnabled(moduleID)
  local db = WhatevrOCDDB
  if not (db and db.core and db.core.modulesEnabled) then
    return true
  end

  if db.core.modulesEnabled[moduleID] == nil then
    local moduleDef = self.modules[moduleID]
    return not moduleDef or moduleDef.defaultEnabled ~= false
  end

  return db.core.modulesEnabled[moduleID] == true
end

local function addHeader(category, text)
  if SettingsPanel and SettingsPanel.GetLayout and type(CreateSettingsListSectionHeaderInitializer) == "function" then
    local layout = SettingsPanel:GetLayout(category)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
  end
end

function core:AddSettingsSummary(category, text)
  if not category
    or type(text) ~= "string"
    or not Settings
    or not Settings.CreateElementInitializer
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return
  end

  -- Summary rows need their own frame pool. Reusing
  -- SettingsListSectionHeaderTemplate here and changing its font/anchors causes
  -- Blizzard to recycle those changes into ordinary section headers elsewhere.
  local initializer = Settings.CreateElementInitializer("WhatevrOCD_SettingsSummaryTemplate", { text = text })
  function initializer:GetExtent()
    return 90
  end
  function initializer:InitFrame(frame)
    local title = frame and frame.Title
    if not title then
      return
    end

    title:SetText(self:GetData().text or "")
    title:SetFontObject(GameFontHighlightSmall)
    title:SetTextColor(1, 0.82, 0)
    title:SetJustifyH("LEFT")
    title:SetJustifyV("TOP")
    title:SetWordWrap(true)
    if title.SetNonSpaceWrap then
      title:SetNonSpaceWrap(true)
    end
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 35, 0)
    title:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 0)
  end

  SettingsPanel:GetLayout(category):AddInitializer(initializer)
end

function core:CreateCanvasSettingsHeader(panel, titleText, descriptionText)
  if not panel then
    return nil
  end

  local header = CreateFrame("Frame", nil, panel)
  header:SetPoint("TOPLEFT")
  header:SetPoint("TOPRIGHT")
  header:SetHeight(50)

  local title = header:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
  title:SetPoint("TOPLEFT", 7, -22)
  title:SetJustifyH("LEFT")
  title:SetText(titleText)

  local divider = header:CreateTexture(nil, "ARTWORK")
  divider:SetPoint("TOP", 0, -50)
  divider:SetAtlas("Options_HorizontalDivider", true)

  local description = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  description:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 16, -12)
  description:SetPoint("RIGHT", panel, "RIGHT", -24, 0)
  description:SetJustifyH("LEFT")
  description:SetText(descriptionText)

  return description
end

local function createCoreSettingsPage()
  if not Settings
    or not Settings.RegisterVerticalLayoutCategory
    or not Settings.RegisterProxySetting
    or not Settings.CreateCheckbox then
    return
  end

  local category = Settings.RegisterVerticalLayoutCategory("WhatevrOCD")
  core.rootCategory = category

  addHeader(category, "Modules")

  local moduleIDs = {}
  for moduleID, moduleDef in pairs(core.modules) do
    if moduleDef.showInModules ~= false then
      moduleIDs[#moduleIDs + 1] = moduleID
    end
  end
  table.sort(moduleIDs, function(leftID, rightID)
    local leftName = (core.modules[leftID].name or leftID):lower()
    local rightName = (core.modules[rightID].name or rightID):lower()
    if leftName == rightName then
      return leftID < rightID
    end
    return leftName < rightName
  end)

  for _, moduleID in ipairs(moduleIDs) do
    local moduleDef = core.modules[moduleID]
    local setting = Settings.RegisterProxySetting(
      category,
      "WHATEVROCD_MODULE_" .. moduleID:upper(),
      Settings.VarType.Boolean,
      moduleDef.name or moduleID,
      moduleDef.defaultEnabled and Settings.Default.True or Settings.Default.False,
      function()
        return core:IsModuleEnabled(moduleID)
      end,
      function(value)
        WhatevrOCDDB.core.modulesEnabled[moduleID] = (value == true)
        if StaticPopup_Show then
          StaticPopup_Show("CONFIG_RL")
        end
      end
    )
    Settings.CreateCheckbox(category, setting, "Requires reload to apply module enable state.")
  end

  Settings.RegisterAddOnCategory(category)
  core:RegisterSlashSubcommand("settings", function()
    if Settings and Settings.OpenToCategory then
      Settings.OpenToCategory(category:GetID())
    end
  end)
end

local function enableModules()
  local moduleIDs = {}
  for moduleID in pairs(core.modules) do
    moduleIDs[#moduleIDs + 1] = moduleID
  end

  table.sort(moduleIDs, function(leftID, rightID)
    local left = core.modules[leftID]
    local right = core.modules[rightID]
    local leftIsGeneral = leftID == "general"
    local rightIsGeneral = rightID == "general"

    if leftIsGeneral ~= rightIsGeneral then
      return leftIsGeneral
    end

    local leftName = (left.settingsName or left.name or leftID):lower()
    local rightName = (right.settingsName or right.name or rightID):lower()
    if leftName == rightName then
      return leftID < rightID
    end
    return leftName < rightName
  end)

  for _, moduleID in ipairs(moduleIDs) do
    local moduleDef = core.modules[moduleID]
    if core:IsModuleEnabled(moduleID) and type(moduleDef.OnEnable) == "function" then
      moduleDef:OnEnable()
    end
  end
end

local startup = CreateFrame("Frame")
startup:RegisterEvent("ADDON_LOADED")
startup:SetScript("OnEvent", function(_, _, loadedAddon)
  if loadedAddon ~= addonName then
    return
  end

  ensureCoreDB()
  createCoreSettingsPage()
  enableModules()
end)
