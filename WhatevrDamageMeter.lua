local addonName, core = ...

local defaults = {
  texture = "blizzard",
  titleSize = 12,
  barSpacing = 4,
}

local textureChoices = {
  blizzard = {
    label = "Blizzard",
    atlas = "UI-HUD-CoolDownManager-Bar",
  },
  flat = {
    label = "Flat",
    texture = "Interface\\Buttons\\WHITE8X8",
  },
  raid = {
    label = "Raid",
    texture = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill",
  },
  smooth = {
    label = "Smooth",
    texture = "Interface\\TargetingFrame\\UI-StatusBar",
  },
}

local textureOrder = {
  "blizzard",
  "flat",
  "raid",
  "smooth",
}

local hooksInstalled = false

local function ensureDB()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.damageMeter = type(WhatevrOCDDB.damageMeter) == "table" and WhatevrOCDDB.damageMeter or {}

  local db = WhatevrOCDDB.damageMeter
  if not textureChoices[db.texture] then
    db.texture = defaults.texture
  end
  if type(db.titleSize) ~= "number" then
    db.titleSize = defaults.titleSize
  end
  if type(db.barSpacing) ~= "number" then
    db.barSpacing = defaults.barSpacing
  end
end

local function getDB()
  ensureDB()
  return WhatevrOCDDB.damageMeter
end

local function applyEntryTexture(entry)
  if not entry or type(entry.GetStatusBar) ~= "function" then
    return
  end

  local db = getDB()
  if entry.whatevrOCDTexture == db.texture then
    return
  end

  local definition = textureChoices[db.texture] or textureChoices[defaults.texture]
  local statusBar = entry:GetStatusBar()
  if not statusBar then
    return
  end

  if definition.atlas then
    local texture = statusBar:GetStatusBarTexture()
    if texture and texture.SetAtlas then
      texture:SetAtlas(definition.atlas)
    end
  elseif definition.texture then
    statusBar:SetStatusBarTexture(definition.texture)
    local texture = statusBar:GetStatusBarTexture()
    if texture and texture.SetTexCoord then
      texture:SetTexCoord(0, 1, 0, 1)
    end
  end

  entry.whatevrOCDTexture = db.texture

  -- SetStatusBarTexture can replace the fill texture, so ask Blizzard to
  -- reapply the entry's class/source color to the new texture object.
  entry.statusBarColor = nil
  if type(entry.UpdateStatusBarColor) == "function" then
    entry:UpdateStatusBarColor()
  end
end

local function applyTitleSizeToFontString(fontString)
  if not fontString or type(fontString.GetFont) ~= "function" or type(fontString.SetFont) ~= "function" then
    return
  end

  local font, _, flags = fontString:GetFont()
  if font then
    fontString:SetFont(font, getDB().titleSize, flags)
  end
end

local function applyWindowStyle(sessionWindow)
  if not sessionWindow then
    return
  end

  if type(sessionWindow.GetSessionTimerFontString) == "function" then
    applyTitleSizeToFontString(sessionWindow:GetSessionTimerFontString())
  end
  if type(sessionWindow.GetDamageMeterTypeName) == "function" then
    applyTitleSizeToFontString(sessionWindow:GetDamageMeterTypeName())
  end
  if type(sessionWindow.GetSessionName) == "function" then
    applyTitleSizeToFontString(sessionWindow:GetSessionName())
  end

  local function applyToChildren(frame)
    if not frame or type(frame.GetChildren) ~= "function" then
      return
    end

    for _, child in ipairs({ frame:GetChildren() }) do
      applyEntryTexture(child)
      applyToChildren(child)
    end
  end

  applyToChildren(sessionWindow)
end

local function applyAllSettings()
  local damageMeter = _G.DamageMeter
  if not damageMeter then
    return
  end

  local db = getDB()
  if type(damageMeter.SetBarSpacing) == "function" then
    damageMeter:SetBarSpacing(db.barSpacing)
  end

  if type(damageMeter.ForEachSessionWindow) == "function" then
    damageMeter:ForEachSessionWindow(applyWindowStyle)
  end
end

local function installDamageMeterHooks()
  if hooksInstalled or not _G.DamageMeter then
    return
  end

  hooksInstalled = true

  if DamageMeterEntryMixin and type(DamageMeterEntryMixin.SetBarHeight) == "function" then
    hooksecurefunc(DamageMeterEntryMixin, "SetBarHeight", function(entry)
      applyEntryTexture(entry)
    end)
  end

  if DamageMeterMixin and type(DamageMeterMixin.SetupSessionWindow) == "function" then
    hooksecurefunc(DamageMeterMixin, "SetupSessionWindow", function(_, _, windowData)
      if windowData then
        applyWindowStyle(windowData.sessionWindow)
      end
    end)
  end

  applyAllSettings()
end

local function addHeader(category, text)
  if SettingsPanel and SettingsPanel.GetLayout and type(CreateSettingsListSectionHeaderInitializer) == "function" then
    local layout = SettingsPanel:GetLayout(category)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
  end
end

local function createSettingsPanel()
  if not Settings
    or not Settings.RegisterVerticalLayoutSubcategory
    or not Settings.RegisterProxySetting
    or not Settings.CreateDropdown
    or not Settings.CreateSlider
    or not Settings.CreateSliderOptions then
    return
  end

  local rootCategory = core and core.GetRootCategory and core:GetRootCategory() or nil
  if not rootCategory then
    return
  end

  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Damage Meter")

  WhatevrOCDDB.features = type(WhatevrOCDDB.features) == "table" and WhatevrOCDDB.features or {}
  if WhatevrOCDDB.features.hideDmgMeterWhenNotInInstance == nil then
    WhatevrOCDDB.features.hideDmgMeterWhenNotInInstance = false
  end
  local hideOutsideInstanceSetting = Settings.RegisterProxySetting(
    category,
    "WHATEVROCD_FEATURE_HIDEDMGMETERWHENNOTININSTANCE",
    Settings.VarType.Boolean,
    "Hide Damage Meter when not in an Instance.",
    Settings.Default.False,
    function()
      return WhatevrOCDDB.features.hideDmgMeterWhenNotInInstance == true
    end,
    function(value)
      WhatevrOCDDB.features.hideDmgMeterWhenNotInInstance = value == true
      if StaticPopup_Show then
        StaticPopup_Show("CONFIG_RL")
      end
    end
  )
  Settings.CreateCheckbox(
    category,
    hideOutsideInstanceSetting,
    "Hides the Damage Meter when not inside an Instance. Requires Reload to Apply."
  )

  addHeader(category, "Appearance")

  local textureSetting = Settings.RegisterProxySetting(
    category,
    "WHATEVROCD_DAMAGE_METER_TEXTURE",
    Settings.VarType.String,
    "Bar Texture",
    defaults.texture,
    function()
      return getDB().texture
    end,
    function(value)
      if textureChoices[value] then
        getDB().texture = value
        if _G.DamageMeter and type(_G.DamageMeter.ForEachSessionWindow) == "function" then
          _G.DamageMeter:ForEachSessionWindow(function(sessionWindow)
            local function clearTextureMarker(frame)
              if not frame or type(frame.GetChildren) ~= "function" then
                return
              end
              for _, child in ipairs({ frame:GetChildren() }) do
                child.whatevrOCDTexture = nil
                clearTextureMarker(child)
              end
            end
            clearTextureMarker(sessionWindow)
          end)
        end
        applyAllSettings()
      end
    end
  )

  local function getTextureOptions()
    local options = {}
    for _, key in ipairs(textureOrder) do
      local label = textureChoices[key].label
      options[#options + 1] = {
        controlType = Settings.ControlType.Radio,
        label = label,
        text = label,
        value = key,
      }
    end
    return options
  end

  Settings.CreateDropdown(category, textureSetting, getTextureOptions, "Texture used by all Blizzard damage-meter bars.")

  local function createNumberSlider(settingID, variable, label, defaultValue, minimum, maximum, step, tooltip)
    local setting = Settings.RegisterProxySetting(
      category,
      settingID,
      Settings.VarType.Number,
      label,
      defaultValue,
      function()
        return getDB()[variable]
      end,
      function(value)
        getDB()[variable] = value
        applyAllSettings()
      end
    )
    local options = Settings.CreateSliderOptions(minimum, maximum, step)
    if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
      options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
    end
    Settings.CreateSlider(category, setting, options, tooltip)
  end

  createNumberSlider(
    "WHATEVROCD_DAMAGE_METER_TITLE_SIZE",
    "titleSize",
    "Title Size",
    defaults.titleSize,
    8,
    20,
    1,
    "Font size for the meter type, session, and timer in every damage-meter window."
  )
  createNumberSlider(
    "WHATEVROCD_DAMAGE_METER_BAR_SPACING",
    "barSpacing",
    "Bar Spacing",
    defaults.barSpacing,
    0,
    10,
    1,
    "Vertical space between damage-meter bars."
  )

  Settings.RegisterAddOnCategory(category)
end

local module = {
  id = "damageMeter",
  name = "Damage Meter",
  defaultEnabled = true,
}

function module:OnEnable()
  ensureDB()
  createSettingsPanel()

  local eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("ADDON_LOADED")
  eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  eventFrame:SetScript("OnEvent", function(_, event, loadedAddon)
    if event == "ADDON_LOADED" and loadedAddon ~= "Blizzard_DamageMeter" then
      return
    end

    installDamageMeterHooks()
    applyAllSettings()
  end)

  installDamageMeterHooks()
end

if core and type(core.RegisterModule) == "function" then
  core:RegisterModule(module.id, module)
else
  local startup = CreateFrame("Frame")
  startup:RegisterEvent("ADDON_LOADED")
  startup:SetScript("OnEvent", function(_, _, loadedAddon)
    if loadedAddon ~= addonName then
      return
    end
    module:OnEnable()
  end)
end
