local _, core = ...

-- Temporary scale experiment; remove this file and its TOC entry when finished.
core:RegisterDatabaseRootKey("account", "tempUIScale")
local Scale = { enabled=false }
core.TempUIScale = Scale
local PRESETS = {
  { id="1080", label="1080p / 4K large - 2x (0.711111)", value=768 / 1080 },
  { id="1440", label="1440p (0.533333)", value=768 / 1440 },
  { id="2160", label="4K - 2160p (0.355556)", value=768 / 2160 },
}
local events = CreateFrame("Frame")
local applying, hooked, previousScale, pending
local panel, dropdown, status

local function FindPreset(id)
  for _, preset in ipairs(PRESETS) do if preset.id == id then return preset end end
end

local function Database()
  local db = WhatevrOCDDB.tempUIScale
  if type(db) ~= "table" then db = {}; WhatevrOCDDB.tempUIScale = db end
  if not FindPreset(db.preset) then db.preset = nil end
  core:PruneDatabaseTable(db, { preset=true })
  return db
end

local function InCombat()
  return InCombatLockdown and InCombatLockdown()
end

local function RefreshPanel()
  if not panel then return end
  local preset = FindPreset(Database().preset)
  dropdown:SetDefaultText(preset and preset.label or "Off - restore previous scale")
  local _, height = GetPhysicalScreenSize()
  status:SetText(("Current scale: %.6f\nScreen height: %d pixels\n%s"):format(
    UIParent:GetScale(), height, pending and "Waiting for combat to end."
      or (preset and "Enforcing selection. Saved across reloads." or "Scale enforcement is off.")))
end

function Scale:Apply()
  local preset = self.enabled and FindPreset(Database().preset)
  local target = preset and preset.value or previousScale
  if target and InCombat() then pending = true; RefreshPanel(); return end
  pending = nil
  if target and math.abs(UIParent:GetScale() - target) > 0.000001 then
    -- Apply directly: the game's scale CVar can clamp the smaller presets.
    applying = true
    UIParent:SetScale(target)
    applying = nil
  end
  if not preset then previousScale = nil end
  if not self.enabled then events:UnregisterAllEvents() end
  RefreshPanel()
end

local function QueueApply()
  core:Defer("tempUIScale.apply", 0, function() Scale:Apply() end, "tempUIScale")
end

function Scale:Select(id)
  if not self.enabled or (id ~= nil and not FindPreset(id)) then return false end
  local db = Database()
  if id and not db.preset then previousScale = UIParent:GetScale() end
  db.preset = id
  self:Apply()
  return true
end

function Scale:Show()
  if not self.enabled then return end
  if not panel then
    panel = CreateFrame("Frame", "WhatevrOCDTempUIScalePanel", UIParent, "ButtonFrameTemplate")
    panel:SetSize(410, 245)
    panel:SetPoint("CENTER")
    panel:SetClampedToScreen(true)
    panel:SetFrameStrata("DIALOG")
    ButtonFrameTemplate_HidePortrait(panel)
    ButtonFrameTemplate_HideButtonBar(panel)
    panel:SetTitle("Temporary UI Scale")
    UISpecialFrames[#UISpecialFrames + 1] = "WhatevrOCDTempUIScalePanel"

    local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("TOPLEFT", 20, -42)
    label:SetText("Choose a scale to apply and enforce:")
    dropdown = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
    dropdown:SetPoint("TOPLEFT", 20, -65)
    dropdown:SetWidth(365)
    dropdown:SetupMenu(function(_, root)
      root:CreateRadio("Off - restore previous scale", function() return Database().preset == nil end,
        function() self:Select(nil) end)
      for _, preset in ipairs(PRESETS) do
        local id = preset.id
        root:CreateRadio(preset.label, function() return Database().preset == id end,
          function() self:Select(id) end)
      end
    end)
    status = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", 22, -108)
    status:SetWidth(362)
    status:SetJustifyH("LEFT")
    status:SetSpacing(5)
    local help = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    help:SetPoint("BOTTOMLEFT", 22, 22)
    help:SetWidth(362)
    help:SetJustifyH("LEFT")
    help:SetText("Scales affect the whole UI. Closing this panel keeps the selection active. Choose Off to stop enforcing.")
  end
  RefreshPanel()
  panel:Show()
end

local function OpenPanel() Scale:Show() end

events:SetScript("OnEvent", function()
  if Scale.enabled or pending then QueueApply() end
end)

local module = {
  name="Temporary UI Scale",
  description="Experimental scale selector. Open with /what scale.",
  defaultEnabled=true,
}

function module:OnEnable()
  Scale.enabled = true
  if FindPreset(Database().preset) and not previousScale then previousScale = UIParent:GetScale() end
  core:RegisterSlashSubcommand("scale", OpenPanel)
  for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "DISPLAY_SIZE_CHANGED",
    "UI_SCALE_CHANGED", "PLAYER_REGEN_ENABLED" }) do events:RegisterEvent(event) end
  if not hooked then
    hooksecurefunc(UIParent, "SetScale", function(_, value)
      if applying or not Scale.enabled or not FindPreset(Database().preset) then return end
      -- Remember the scale chosen by the game so Off can restore it.
      previousScale = value
      QueueApply()
    end)
    hooked = true
  end
  Scale:Apply()
end

function module:OnDisable()
  Scale.enabled = false
  core:UnregisterSlashSubcommand("scale", OpenPanel)
  core:CancelDeferredOwner("tempUIScale")
  events:UnregisterAllEvents()
  if panel then panel:Hide() end
  if previousScale and InCombat() then events:RegisterEvent("PLAYER_REGEN_ENABLED") end
  Scale:Apply()
end

core:RegisterModule("tempUIScale", module)
