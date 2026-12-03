-- UI-scale presets, Corrosive Codex labels, bounded caches, and feature-domain lifecycle.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrTempUIScale.lua
local _, core = ...

-- Persist scale presets used by the /what scale panel.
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
    -- Set UIParent's scale directly so the smaller presets are not clamped by the scale CVar.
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
  -- Off can be selected while the old preset is still on screen during combat.
  if id and not db.preset and not previousScale then previousScale = UIParent:GetScale() end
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
      -- Capture the game-selected scale before applying a preset so Off can restore it.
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
-- END FEATURE: WhatevrTempUIScale.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrMidnight.lua
local _, core = ...
local Midnight = {
  name="Midnight",
  description="Midnight helpers: ST and AoE labels beside your four Corrosive Codex powers.",
  defaultEnabled=true,
}
core.Midnight = Midnight
local events = CreateFrame("Frame")
local hookedFrame
local labels = {}
local POWERS = {
  ["ophidian maw"] = "AoE",
  ["plague of corrosion"] = "AoE",
  ["insidious venom"] = "ST",
  ["ula'tek's gift"] = "ST",
}

local function Clean(text)
  if type(text) ~= "string" then return "" end
  return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|A.-|a", ""):gsub("|T.-|t", "")
    :gsub("’", "'"):gsub("‘", "'"):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function IsCodex(info)
  return type(info) == "table" and Clean(info.questionText):lower():find("corrosive codex", 1, true) ~= nil
end

local function HideLabels()
  for _, label in pairs(labels) do label:Hide() end
end

local function ShowLabel(button, container, name, text)
  local label = labels[button]
  if not label then
    label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetTextColor(0.75, 1, 0.15)
    labels[button] = label
  end
  -- Place labels using the response buttons' current columns rather than response order.
  local buttonX = button:GetCenter()
  local containerX = container:GetCenter()
  local leftColumn = name == "ophidian maw"
  if buttonX and containerX then leftColumn = buttonX < containerX end
  label:ClearAllPoints()
  if leftColumn then
    label:SetPoint("RIGHT", button, "LEFT", -8, 0)
  else
    label:SetPoint("LEFT", button, "RIGHT", 8, 0)
  end
  label:SetText(text)
  label:Show()
end

local function UpdateButtons(container, option)
  if not container or not container.buttonFramePool or not option then return end
  local names = {}
  for _, buttonInfo in ipairs(option.buttons or {}) do
    names[buttonInfo.id] = Clean(buttonInfo.text):lower()
  end
  for buttonFrame in container.buttonFramePool:EnumerateActive() do
    local button = buttonFrame.Button
    if button and button:IsShown() then
      local name = names[button.buttonID]
      if POWERS[name] then ShowLabel(button, container, name, POWERS[name]) end
    end
  end
end

function Midnight:Refresh()
  HideLabels()
  local frame = _G.PlayerChoiceFrame
  local info = C_PlayerChoice and C_PlayerChoice.GetCurrentPlayerChoiceInfo()
  if not self.enabled or not frame or not frame:IsShown() or not IsCodex(info) then return end
  if frame.OptionButtonsContainer then
    for _, option in ipairs(info.options or {}) do
      if option.selected then UpdateButtons(frame.OptionButtonsContainer, option) end
    end
  end
  if frame.optionPools and frame.optionFrameTemplate then
    for card in frame.optionPools:EnumerateActiveByTemplate(frame.optionFrameTemplate) do
      if card:IsShown() then UpdateButtons(card.OptionButtonsContainer, card.optionInfo) end
    end
  end
end

local function QueueRefresh()
  if not Midnight.enabled then return end
  core:Defer("midnight.codex.refresh", 0, function() Midnight:Refresh() end, "midnight")
end

local function InstallHooks()
  local frame = _G.PlayerChoiceFrame
  if not frame or frame == hookedFrame then return end
  hookedFrame = frame
  frame:HookScript("OnShow", QueueRefresh)
  frame:HookScript("OnHide", HideLabels)
  hooksecurefunc(frame, "SetupOptions", QueueRefresh)
  hooksecurefunc(frame, "OnPageChanged", QueueRefresh)
end

local function OpenCodex()
  Midnight:Refresh()
  local frame = _G.PlayerChoiceFrame
  local info = C_PlayerChoice and C_PlayerChoice.GetCurrentPlayerChoiceInfo()
  if not frame or not frame:IsShown() or not IsCodex(info) then
    print("WhatevrOCD: Open the Corrosive Codex at the altar to see ST and AoE labels beside your powers.")
  end
end

events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_CHOICE_CLOSE" then
    core:CancelDeferredOwner("midnight")
    HideLabels()
  else
    InstallHooks()
    QueueRefresh()
  end
end)

function Midnight:OnEnable()
  self.enabled = true
  for _, event in ipairs({ "ADDON_LOADED", "PLAYER_CHOICE_UPDATE", "PLAYER_CHOICE_CLOSE" }) do events:RegisterEvent(event) end
  core:RegisterSlashSubcommand("codex", OpenCodex)
  InstallHooks()
  QueueRefresh()
end
function Midnight:OnDisable()
  self.enabled = false
  events:UnregisterAllEvents()
  core:CancelDeferredOwner("midnight")
  core:UnregisterSlashSubcommand("codex", OpenCodex)
  HideLabels()
end
core:RegisterModule("midnight", Midnight)
-- END FEATURE: WhatevrMidnight.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrCache.lua
local _, core = ...
local Policies = { providers={} }
core.CachePolicies = Policies

-- Track cache access in constant time; sort eviction candidates only at capacity.
function Policies:Register(id, entries, limit, pending, removed)
  assert(not self.providers[id], "duplicate cache policy: " .. id)
  local policy = { count=0, peak=0, hits=0, misses=0, evictions=0, serial=0, access={} }
  for key in pairs(entries) do policy.count=policy.count+1; policy.access[key]=0 end
  policy.peak=policy.count
  function policy:Get(key)
    local value=entries[key]
    if value~=nil then
      self.hits=self.hits+1; self.serial=self.serial+1; self.access[key]=self.serial
    else self.misses=self.misses+1 end
    return value
  end
  function policy:Remove(key, evicted)
    local value=entries[key]
    if value==nil then return false end
    entries[key]=nil; self.access[key]=nil; self.count=self.count-1
    if evicted then self.evictions=self.evictions+1 end
    if removed then removed(key,value) end
    return true
  end
  function policy:Set(key,value)
    if value==nil then return self:Remove(key) end
    if entries[key]==nil and self.count>=limit then
      local candidates={}
      for candidate, cached in pairs(entries) do
        if not pending or not pending(cached) then candidates[#candidates+1]={key=candidate,age=self.access[candidate] or 0} end
      end
      table.sort(candidates,function(a,b) return a.age<b.age end)
      if #candidates==0 then return false end -- Skip eviction while every candidate is still pending.
      for index=1,math.min(#candidates,math.max(1,math.floor(limit/8))) do self:Remove(candidates[index].key,true) end
    end
    if entries[key]==nil then self.count=self.count+1; self.peak=math.max(self.peak,self.count) end
    self.serial=self.serial+1; self.access[key]=self.serial; entries[key]=value
    return true
  end
  function policy:Clear()
    local keys={}; for key in pairs(entries) do keys[#keys+1]=key end
    for _,key in ipairs(keys) do self:Remove(key) end
  end
  function policy:GetStats()
    local inFlight=0
    if pending then for _,value in pairs(entries) do if pending(value) then inFlight=inFlight+1 end end end
    return {id=id,entries=self.count,limit=limit,peak=self.peak,pending=inFlight,hits=self.hits,misses=self.misses,evictions=self.evictions}
  end
  self.providers[id]=function() return policy:GetStats() end
  return policy
end

function Policies:GetStats()
  local result={}
  for _,provider in pairs(self.providers) do result[#result+1]=provider() end
  table.sort(result,function(a,b) return a.id<b.id end)
  return result
end
-- END FEATURE: WhatevrCache.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrFeatureDomains.lua
local _, core = ...

local domains = core.FeatureDomains or {}
core.FeatureDomains = domains

domains.definitions = domains.definitions or {}
domains.controllers = domains.controllers or {}
domains.order = domains.order or {}
domains.active = false
local initializedControllers = {}

local function ReportError(message)
  local handler = geterrorhandler and geterrorhandler()
  if type(handler) == "function" then handler(message) end
end

function domains:RegisterDomain(id, databaseKey, defaults)
  if type(id) ~= "string" or id == "" or type(databaseKey) ~= "string" or databaseKey == "" or type(defaults) ~= "table" then
    ReportError(("WhatevrOCD invalid feature domain registration '%s'"):format(tostring(id)))
    return false
  end
  if self.definitions[id] then
    ReportError(("WhatevrOCD duplicate feature domain registration '%s'"):format(id))
    return false
  end
  for key, value in pairs(defaults) do
    local valueType = type(value)
    if type(key) ~= "string" or (valueType ~= "boolean" and valueType ~= "number" and valueType ~= "string" and valueType ~= "table") then
      ReportError(("WhatevrOCD invalid default in feature domain '%s'"):format(id))
      return false
    end
  end
  if core:RegisterDatabaseRootKey("account", databaseKey) ~= true then return false end
  self.definitions[id] = {
    databaseKey = databaseKey,
    defaults = defaults,
  }
  return true
end

function domains:RegisterController(id, controller)
  if type(id) ~= "string" or id == "" or type(controller) ~= "table" then
    ReportError(("WhatevrOCD invalid feature controller registration '%s'"):format(tostring(id)))
    return false
  end
  for _, method in ipairs({ "Initialize", "Apply", "Disable" }) do
    if controller[method] ~= nil and type(controller[method]) ~= "function" then
      ReportError(("WhatevrOCD invalid feature controller method '%s.%s'"):format(id, method))
      return false
    end
  end
  if self.controllers[id] then
    ReportError(("WhatevrOCD duplicate feature controller registration '%s'"):format(id))
    return false
  end
  self.order[#self.order + 1] = id
  self.controllers[id] = controller
  return true
end

local function StoreSparse(database, key, value, default)
  if type(value) ~= type(default) or value == default then database[key] = nil
  else database[key] = value end
end

function domains:InitializeDatabases()
  WhatevrOCDDB = type(WhatevrOCDDB) == "table" and WhatevrOCDDB or {}
  for id, definition in pairs(self.definitions) do
    local database = type(WhatevrOCDDB[definition.databaseKey]) == "table" and WhatevrOCDDB[definition.databaseKey] or {}
    WhatevrOCDDB[definition.databaseKey] = database
    for key, value in pairs(database) do
      local default = definition.defaults[key]
      if default == nil or type(value) ~= type(default) or value == default then database[key] = nil end
    end
    self[id] = database
  end
end

function domains:Get(domainID, key)
  local definition = self.definitions[domainID]
  local database = self[domainID]
  if not definition then return end
  local value = database and rawget(database, key)
  if value == nil then return definition.defaults[key] end
  return value
end

function domains:Set(domainID, key, value)
  local definition = self.definitions[domainID]
  local database = self[domainID]
  local default = definition and definition.defaults[key]
  if not definition or not database or default == nil or type(value) ~= type(default) then return end
  StoreSparse(database, key, value, default)
end

function domains:IsEnabled(domainID, key)
  return self.active and self:Get(domainID, key) == true
end

local function RunController(id, method, propagate)
  local controller = domains.controllers[id]
  local callback = controller and controller[method]
  if type(callback) ~= "function" then return true end
  local ok, message = xpcall(function() callback(controller) end, function(errorMessage)
    return ("WhatevrOCD feature controller '%s' failed during %s: %s"):format(id, method, tostring(errorMessage))
  end)
  if not ok then
    if propagate then return false, message end
    ReportError(message)
    return false, message
  end
  return true
end

function domains:Apply(domainID)
  if not self.active then return true end
  if domainID then return RunController(domainID, "Apply") end
  local succeeded = true
  for _, id in ipairs(self.order) do
    if not RunController(id, "Apply") then succeeded = false end
  end
  return succeeded
end

local module = {
  id = "featureDomains",
  name = "Feature Domains",
  defaultEnabled = true,
  showInModules = false,
}

function module:OnEnable()
  domains:InitializeDatabases()
  domains.active = true
  wipe(initializedControllers)
  for _, id in ipairs(domains.order) do
    local succeeded, message = RunController(id, "Initialize", true)
    if not succeeded then
      RunController(id, "Disable")
      error(message, 0)
    end
    initializedControllers[#initializedControllers + 1] = id
  end
  if domains.RegisterSettings then
    core:TryOptionalRegistration("settings.featureDomains", function() return domains:RegisterSettings() end, 10)
  end
end

function module:OnDisable()
  domains.active = false
  for index = #initializedControllers, 1, -1 do RunController(initializedControllers[index], "Disable") end
  wipe(initializedControllers)
end

core:RegisterModule(module.id, module)
-- END FEATURE: WhatevrFeatureDomains.lua
  end
  InitializeFeature(...)
end
