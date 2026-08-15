-- WhatevrCurrency
-- Uses per-character SavedVariables for per-entry settings.
-- Fixed to the bag bar (tracker BOTTOMRIGHT to bag bar TOPRIGHT, +20 Y).
-- Transparent, Masque styling, gapAfter spacing, zero filtering, DB-order rendering.
-- Visibility rules:
--   - Show while resting by default
--   - /what currency opens the addon settings
-- Fade:
--   - Slow fade-out and fade-in of the whole frame on resting transitions (0.40s)

local addonName, core = ...
local TRACKER_NAME = "WhatevrOCDCurrencyAnchor"

-- =========================
-- Optional: Masque
-- =========================
local MSQ = _G.LibStub and _G.LibStub("Masque", true)
local MasqueGroup = MSQ and MSQ:Group("WhatevrOCD", "Currency") or nil
local MASQUE_ACTIVE = MasqueGroup ~= nil

-- =========================
-- Config
-- =========================
local GAP = -2
local SECTION_GAP = 14
local ICON_SIZE = 34
local SHOW_ZERO_ITEMS = false
local GROW_UP = true

-- In-session visibility toggle (not saved)
local SESSION_HIDDEN = false
local FORCE_SHOW_OUT_OF_REST = false

-- =========================
-- Database (hardcoded)
-- =========================
local LIST = {
  { type="currency", id=3442,   labelOverride="Adventurer",      color={1.000, 0.965, 0.620}, section="Crests" }, -- #FFF69E
  { type="currency", id=3443,   labelOverride="Veteran",         color={0.192, 1.000, 0.000}, section="Crests" }, -- #31FF00
  { type="currency", id=3444,   labelOverride="Champion",        color={0.000, 0.929, 1.000}, section="Crests" }, -- #00EDFF
  { type="currency", id=3445,   labelOverride="Hero",            color={0.808, 0.373, 1.000}, section="Crests" }, -- #CE5FFF
  { type="currency", id=3446,   labelOverride="Myth",            color={1.00, 0.576, 0.121}, section="Crests", gapAfter=14 }, -- #FF931F

  { type="item",     id=269862, labelOverride="Vault Token",            color={1.00, 0.890, 0.486}, section="Seasonal" }, -- #64e232
  { type="item",     id=274476, labelOverride="Spark",                  color={0.631, 0.949, 0.631}, section="Seasonal" }, -- #A1F2A1
  { type="item",     id=268552, labelOverride="Voidcore",  		color={1.00, 0.478, 0.698}, section="Seasonal" }, -- #FF7AB2
  { type="item",     id=268650, labelOverride="Voidshard",              color={0.678, 0.847, 0.902}, section="Seasonal" }, -- #ADD8E6
  { type="currency", id=3418,   labelOverride="Bonus Roll",             color={1.00, 0.396, 0.388}, section="Seasonal" }, -- #FF6563
  { type="currency", id=3465,   labelOverride="Catalyst",               color={0.949, 0.639, 0.357}, section="Seasonal", gapAfter=14 }, -- #F2A35B

  { type="currency", id=3316,   labelOverride="Voidlight",       color={0.196, 0.384, 0.886}, section="World" }, -- #3262E2
  { type="currency", id=3392,   labelOverride="Anguish",         color={0.914, 0.212, 0.212}, section="World" }, -- #E93636
  { type="currency", id=3400,   labelOverride="Void Sample",     color={0.686, 0.373, 0.949}, section="World" }, -- #AF5FF2
  { type="currency", id=3405,   labelOverride="Field Accolade",  color={0.898, 1.000, 0.784}, section="World" }, -- #E5FFC8
  { type="currency", id=3376,   labelOverride="DunDun",          color={0.729, 0.965, 0.298}, section="World" }, -- #BAF64C
  { type="currency", id=3377,   labelOverride="Abundance",       color={0.141, 0.749, 0.580}, section="World" }, -- #24BF94
  { type="item",     id=245345, labelOverride="Fused Vitality",  color={0.631, 0.949, 0.631}, section="World", gapAfter=14 }, -- #A1F2A1
  
  { type="currency", id=3310,   labelOverride="Coffer Keys",      color={0.898, 1.000, 0.784}, section="Delve" }, -- #E5FFC8
  { type="currency", id=3028,   labelOverride="Bountiful Keys",   color={1.00, 0.890, 0.486}, section="Delve" }, -- #FFE37C
  { type="currency", id=3356,   labelOverride="Untainted Mana",   color={0.812, 0.686, 0.980}, section="Delve", gapAfter=14 }, -- #CFAFFA

  { type="currency", id=3262, labelOverride="Jewelcrafting",  color={0.898, 0.357, 0.659}, section="Moxie", professionSkillLine=755 }, -- #E55BA8
  { type="currency", id=3266, labelOverride="Tailoring",      color={0.898, 0.357, 0.659}, section="Moxie", professionSkillLine=197 }, -- #E55BA8
  { type="currency", id=3258, labelOverride="Enchanting",     color={0.898, 0.357, 0.659}, section="Moxie", professionSkillLine=333 }, -- #E55BA8
  { type="currency", id=3256, labelOverride="Alchemy",        color={0.898, 0.357, 0.659}, section="Moxie", professionSkillLine=171 }, -- #E55BA8
  { type="currency", id=3261, labelOverride="Inscription",    color={0.898, 0.357, 0.659}, section="Moxie", professionSkillLine=773 }, -- #E55BA8
  { type="currency", id=3257, labelOverride="Blacksmithing",  color={0.898, 0.357, 0.659}, section="Moxie", professionSkillLine=164 }, -- #E55BA8
  { type="currency", id=3263, labelOverride="Leatherworking", color={0.898, 0.357, 0.659}, section="Moxie", professionSkillLine=165 }, -- #E55BA8
  { type="currency", id=3259, labelOverride="Engineering",    color={0.898, 0.357, 0.659}, section="Moxie", professionSkillLine=202 }, -- #E55BA8
  { type="currency", id=3264, labelOverride="Mining",         color={0.898, 0.357, 0.659}, section="Moxie", professionSkillLine=186 }, -- #E55BA8
  { type="currency", id=3260, labelOverride="Herbalism",      color={0.898, 0.357, 0.659}, section="Moxie", professionSkillLine=182 }, -- #E55BA8
  { type="currency", id=3265, labelOverride="Skinning",       color={0.898, 0.357, 0.659}, section="Moxie", professionSkillLine=393 }, -- #E55BA8

}

-- =========================
-- Helpers
-- =========================
local function keyFor(e)
  local t = type(e.type) == "string" and e.type:lower() or "currency"
  return t..":"..tostring(e.id)
end

local CREST_KEYS = {
  ["currency:3442"] = true, -- Adventurer
  ["currency:3443"] = true, -- Veteran
  ["currency:3444"] = true, -- Champion
  ["currency:3445"] = true, -- Hero
  ["currency:3446"] = true, -- Myth
}

local function isCrestEntry(e)
  return CREST_KEYS[keyFor(e)] == true
end

local function isMoxieEntry(e)
  return e.section == "Moxie"
end

local function isCofferKeysEntry(e)
  return keyFor(e) == "currency:3310"
end

local function getCharacterProfessionSkillLines()
  local known = {}
  local prof1, prof2, archaeology, fishing, cooking = GetProfessions()
  local slots = { prof1, prof2, archaeology, fishing, cooking }
  for _, slot in ipairs(slots) do
    if slot then
      local _, _, _, _, _, _, skillLine = GetProfessionInfo(slot)
      if skillLine then
        known[skillLine] = true
      end
    end
  end
  return known
end

local function getEntryIcon(e)
  if e.type == "item" then
    return (C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id)) or GetItemIcon(e.id) or 134400
  end
  local info = C_CurrencyInfo.GetCurrencyInfo(e.id)
  return (info and info.iconFileID) or 134400
end

local function entryDisplayName(e)
  if e.labelOverride and e.labelOverride ~= "" then
    return e.labelOverride
  end
  return (e.type == "item" and "Item " or "Currency ") .. tostring(e.id)
end

local function entrySettingLabel(e, suffix)
  local icon = getEntryIcon(e)
  local name = entryDisplayName(e)
  if suffix and suffix ~= "" then
    name = name .. " " .. suffix
  end
  return string.format("|T%d:14:14:0:0|t %s", icon, name)
end

local function copyTableDeep(value)
  if type(value) ~= "table" then
    return value
  end

  local out = {}
  for k, v in pairs(value) do
    out[copyTableDeep(k)] = copyTableDeep(v)
  end
  return out
end

local function ensureDB()
  WhatevrOCDCharDB = WhatevrOCDCharDB or {}

  if type(WhatevrOCDCharDB.currency) ~= "table" then
    local legacyDB = type(WhatevrCurrencyCharDB) == "table" and WhatevrCurrencyCharDB or WhatevrCurrencyDB
    WhatevrOCDCharDB.currency = type(legacyDB) == "table" and copyTableDeep(legacyDB) or {}
  end

  local db = WhatevrOCDCharDB.currency
  if type(db.entries) ~= "table" then
    db.entries = {}
  end
  if type(db.general) ~= "table" then
    db.general = {}
  end
  return db
end

local function getGeneralConfig()
  local db = ensureDB()
  local g = db.general
  if g.debugShowAll == nil then
    g.debugShowAll = false
  end
  if g.showTooltip == nil then
    g.showTooltip = true
  end
  if g.clickOpenCurrency == nil then
    g.clickOpenCurrency = true
  end
  return g
end

local function getEntryConfig(e)
  local db = ensureDB()
  local k = keyFor(e)
  local cfg = db.entries[k]
  if type(cfg) ~= "table" then
    cfg = { enabled = true }
    db.entries[k] = cfg
  end

  if cfg.enabled == nil then
    cfg.enabled = true
  end

  -- Crest minimum is slider-based (0-100).
  if isCrestEntry(e) then
    if cfg.crestMin == nil then
      cfg.crestMin = 0
    end
    cfg.crestMin = math.max(0, math.min(100, math.floor(tonumber(cfg.crestMin) or 0)))
  else
    cfg.crestMin = nil
  end
  if isMoxieEntry(e) then
    if cfg.moxieMin600 == nil then
      cfg.moxieMin600 = false
    end
  else
    cfg.moxieMin600 = nil
  end
  if isCofferKeysEntry(e) then
    if cfg.cofferMin100 == nil then
      cfg.cofferMin100 = false
    end
  else
    cfg.cofferMin100 = nil
  end
  cfg.crestMin45 = nil
  cfg.min = nil

  return cfg
end

local function defaultFontPath()
  return _G.STANDARD_TEXT_FONT or (select(1, GameFontHighlight:GetFont()))
end

local function makeFont(size)
  -- Deterministic name prevents creating extra font objects every load.
  local f = CreateFont("WhatevrCurrencyFont"..size)
  f:SetFont(defaultFontPath(), size, "OUTLINE")
  return f
end

local NAME_FONT  = makeFont(12)
local VALUE_FONT = makeFont(16)

local function rgb(t)
  if not t then return 1,1,1 end
  return t[1] or 1, t[2] or 1, t[3] or 1
end

local function resolveEntry(e, cache)
  cache = cache or {}
  local itemCache = cache.item
  local currencyCache = cache.currency

  if e.type == "item" then
    if itemCache and itemCache[e.id] then
      local c = itemCache[e.id]
      return c.name, c.icon, c.qty
    end

    local name = e.labelOverride or (C_Item.GetItemNameByID and C_Item.GetItemNameByID(e.id)) or GetItemInfo(e.id)
    local icon = (C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id)) or GetItemIcon(e.id) or 134400
    local qty  = GetItemCount(e.id, true) or 0
    name = name or "Unknown"
    if itemCache then itemCache[e.id] = { name = name, icon = icon, qty = qty } end
    return name, icon, qty
  else
    if currencyCache and currencyCache[e.id] then
      local c = currencyCache[e.id]
      return c.name, c.icon, c.qty
    end

    local info = C_CurrencyInfo.GetCurrencyInfo(e.id)
    local name = (e.labelOverride or (info and info.name)) or "Unknown"
    local icon = info and info.iconFileID or 134400
    local qty  = info and info.quantity or 0
    if currencyCache then currencyCache[e.id] = { name = name, icon = icon, qty = qty } end
    return name, icon, qty
  end
end

-- =========================
-- Main Frame (fixed to bag bar) + Fade
-- =========================
local f = CreateFrame("Frame", TRACKER_NAME, UIParent)
f:SetSize(300, 220)
f:EnableMouse(false)
f:Hide()

local function anchorToBagBar()
  f:ClearAllPoints()
  local backpack = _G.MainMenuBarBackpackButton
  local bagbar   = backpack and backpack:GetParent() or nil
  if bagbar then
    f:SetPoint("BOTTOMRIGHT", bagbar, "TOPRIGHT", 0, 20)
  end
end

local FADE_SECONDS = 0.40
local function ensureFadeGroups()
  if f._fadeOutGroup and f._fadeInGroup then return end

  local out = f:CreateAnimationGroup()
  local outA = out:CreateAnimation("Alpha")
  outA:SetFromAlpha(1)
  outA:SetToAlpha(0)
  outA:SetDuration(FADE_SECONDS)
  outA:SetSmoothing("IN_OUT")
  out:SetScript("OnFinished", function()
    f:SetAlpha(1)
    f:Hide()
  end)
  f._fadeOutGroup = out

  local inc = f:CreateAnimationGroup()
  local inA = inc:CreateAnimation("Alpha")
  inA:SetFromAlpha(0)
  inA:SetToAlpha(1)
  inA:SetDuration(FADE_SECONDS)
  inA:SetSmoothing("IN_OUT")
  inc:SetScript("OnPlay", function()
    f:SetAlpha(0)
    f:Show()
  end)
  inc:SetScript("OnFinished", function()
    f:SetAlpha(1)
  end)
  f._fadeInGroup = inc
end

local function fadeOutFrame()
  ensureFadeGroups()
  f._fadeInGroup:Stop()
  f._fadeOutGroup:Stop()
  f._fadeOutGroup:Play()
end

local function fadeInFrame()
  ensureFadeGroups()
  f._fadeOutGroup:Stop()
  f._fadeInGroup:Stop()
  f._fadeInGroup:Play()
end

local function showFrameInstant()
  ensureFadeGroups()
  f._fadeOutGroup:Stop()
  f._fadeInGroup:Stop()
  f:SetAlpha(1)
  f:Show()
end

-- =========================
-- UI rows (with per-row fade support)
-- =========================
local rows = {}
local prevVisibleKeys = {}
local updateAll -- forward-declare
local scheduleUpdate -- forward-declare
local openSettingsPage -- forward-declare

-- =========================
-- Modern settings page
-- =========================
local settingsCategory
local settingsCategoryID

local function trim(s)
  return (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local SETTINGS_SECTION_ORDER = { "Crests", "Seasonal", "World", "Delve", "Moxie" }

local function addHeader(category, text)
  local layout = SettingsPanel and SettingsPanel.GetLayout and SettingsPanel:GetLayout(category)
  if not layout then return end

  if type(CreateSettingsListSectionHeaderInitializer) == "function" then
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
    return
  end
  if type(CreateSettingsListHeaderInitializer) == "function" then
    layout:AddInitializer(CreateSettingsListHeaderInitializer(text))
    return
  end
end

local function makeSettingId(prefix, e)
  local t = (e.type == "item") and "ITEM" or "CURR"
  return string.format("WC_%s_%s_%d", prefix, t, e.id)
end

local function buildSettingsSections()
  local grouped = {}
  local encountered = {}
  local sawSection = {}

  for _, e in ipairs(LIST) do
    local sectionName = e.section or "Other"
    if not grouped[sectionName] then
      grouped[sectionName] = {}
    end
    grouped[sectionName][#grouped[sectionName] + 1] = e
    if not sawSection[sectionName] then
      sawSection[sectionName] = true
      encountered[#encountered + 1] = sectionName
    end
  end

  local sections = {}
  local added = {}

  for _, sectionName in ipairs(SETTINGS_SECTION_ORDER) do
    if grouped[sectionName] then
      sections[#sections + 1] = { name = sectionName, entries = grouped[sectionName] }
      added[sectionName] = true
    end
  end

  for _, sectionName in ipairs(encountered) do
    if sectionName ~= "Other" and not added[sectionName] and grouped[sectionName] then
      sections[#sections + 1] = { name = sectionName, entries = grouped[sectionName] }
      added[sectionName] = true
    end
  end

  if grouped["Other"] then
    sections[#sections + 1] = { name = "Other", entries = grouped["Other"] }
  end

  return sections
end

local function ensureSettingsPanel()
  if settingsCategory then return end
  if not Settings or not Settings.RegisterVerticalLayoutSubcategory or not SettingsPanel or not SettingsPanel.GetLayout then
    return
  end

  local rootCategory = core and core.GetRootCategory and core:GetRootCategory() or nil
  if not rootCategory then
    return
  end

  local okCategory, category = pcall(Settings.RegisterVerticalLayoutSubcategory, rootCategory, "Currency")
  if not okCategory or not category then
    return
  end
  settingsCategory = category
  settingsCategoryID = category.GetID and category:GetID() or nil

  local function addEntryControls(e)
    local okEnabled, enabled = pcall(
      Settings.RegisterProxySetting,
      category,
      makeSettingId("ENABLED", e),
      Settings.VarType.Boolean,
      entrySettingLabel(e),
      Settings.Default.True,
      function()
        local cfg = getEntryConfig(e)
        return cfg.enabled ~= false
      end,
      function(v)
        local cfg = getEntryConfig(e)
        cfg.enabled = (v == true)
        scheduleUpdate()
      end
    )
    if okEnabled and enabled then
      pcall(Settings.CreateCheckbox, category, enabled, "Enable or disable this entry.")
    end
    if isMoxieEntry(e) then
      local okMoxieMin, moxieMin = pcall(
        Settings.RegisterProxySetting,
        category,
        makeSettingId("MOXIE_MIN_600", e),
        Settings.VarType.Boolean,
        "        Only display if 600+",
        Settings.Default.False,
        function()
          local cfg = getEntryConfig(e)
          return cfg.moxieMin600 == true
        end,
        function(v)
          local cfg = getEntryConfig(e)
          cfg.moxieMin600 = (v == true)
          scheduleUpdate()
        end
      )
      if okMoxieMin and moxieMin then
        pcall(Settings.CreateCheckbox, category, moxieMin, "Only show this Moxie currency when it is 600 or higher.")
      end
    end
    if isCofferKeysEntry(e) then
      local okCofferMin, cofferMin = pcall(
        Settings.RegisterProxySetting,
        category,
        makeSettingId("COFFER_MIN_100", e),
        Settings.VarType.Boolean,
        "        Only display if 100+",
        Settings.Default.False,
        function()
          local cfg = getEntryConfig(e)
          return cfg.cofferMin100 == true
        end,
        function(v)
          local cfg = getEntryConfig(e)
          cfg.cofferMin100 = (v == true)
          scheduleUpdate()
        end
      )
      if okCofferMin and cofferMin then
        pcall(Settings.CreateCheckbox, category, cofferMin, "Only show Coffer Keys when the quantity is 100 or higher.")
      end
    end
    if isCrestEntry(e) and Settings and Settings.RegisterProxySetting and Settings.CreateSlider and Settings.CreateSliderOptions then
      local labelText = "        Minimum to Display:"
      local minSetting = Settings.RegisterProxySetting(
        category,
        makeSettingId("MIN", e),
        Settings.VarType.Number,
        labelText,
        0,
        function()
          local cfg = getEntryConfig(e)
          return cfg.crestMin or 0
        end,
        function(value)
          local cfg = getEntryConfig(e)
          cfg.crestMin = math.max(0, math.min(100, math.floor(tonumber(value) or 0)))
          scheduleUpdate()
        end
      )
      local options = Settings.CreateSliderOptions(0, 100, 1)
      if options and options.SetLabelFormatter and MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
          return tostring(math.floor((value or 0) + 0.5))
        end)
      end
      Settings.CreateSlider(category, minSetting, options, "0 disables minimum. Crest shows only when quantity is >= this value.")
    end
  end

  addHeader(category, "General")
  do
    local okDebug, settingDebug = pcall(
      Settings.RegisterProxySetting,
      category,
      "WC_GENERAL_DEBUG_SHOW_ALL",
      Settings.VarType.Boolean,
      "Debug show all",
      Settings.Default.False,
      function()
        local g = getGeneralConfig()
        return g.debugShowAll == true
      end,
      function(v)
        local g = getGeneralConfig()
        g.debugShowAll = (v == true)
        scheduleUpdate()
      end
    )
    if okDebug and settingDebug then
      pcall(Settings.CreateCheckbox, category, settingDebug, "Show all currencies even when they are 0.")
    end

    local okTooltip, settingTooltip = pcall(
      Settings.RegisterProxySetting,
      category,
      "WC_GENERAL_SHOW_TOOLTIP",
      Settings.VarType.Boolean,
      "Show icon tooltip on hover",
      Settings.Default.True,
      function()
        local g = getGeneralConfig()
        return g.showTooltip ~= false
      end,
      function(v)
        local g = getGeneralConfig()
        g.showTooltip = (v == true)
      end
    )
    if okTooltip and settingTooltip then
      pcall(Settings.CreateCheckbox, category, settingTooltip, "Show tooltip when hovering the icon.")
    end

    local okClick, settingClick = pcall(
      Settings.RegisterProxySetting,
      category,
      "WC_GENERAL_CLICK_OPEN_CURRENCY",
      Settings.VarType.Boolean,
      "Open currency tab when clicked",
      Settings.Default.True,
      function()
        local g = getGeneralConfig()
        return g.clickOpenCurrency ~= false
      end,
      function(v)
        local g = getGeneralConfig()
        g.clickOpenCurrency = (v == true)
      end
    )
    if okClick and settingClick then
      pcall(Settings.CreateCheckbox, category, settingClick, "Clicking a currency icon opens the currency pane.")
    end
  end

  for _, section in ipairs(buildSettingsSections()) do
    addHeader(category, section.name)
    for _, e in ipairs(section.entries) do
      addEntryControls(e)
    end
  end

  pcall(Settings.RegisterAddOnCategory, category)
end

function openSettingsPage()
  ensureSettingsPanel()
  if Settings and Settings.OpenToCategory and settingsCategoryID then
    Settings.OpenToCategory(settingsCategoryID)
    return
  end
  if Settings and Settings.OpenToCategory and settingsCategory and settingsCategory.GetID then
    Settings.OpenToCategory(settingsCategory:GetID())
  end
end

local function prepareRowFade(row)
  if row.fadeGroup then return end
  local ag = row:CreateAnimationGroup()
  local fade = ag:CreateAnimation("Alpha")
  fade:SetFromAlpha(1)
  fade:SetToAlpha(0)
  fade:SetDuration(0.40)
  fade:SetSmoothing("IN_OUT")
  ag:SetScript("OnFinished", function()
    row:SetAlpha(1)
    row:Hide()
    C_Timer.After(0, updateAll)
  end)
  row.fadeGroup = ag
end

local function fadeOutRow(row)
  if not row or not row:IsShown() then return end
  prepareRowFade(row)
  row.fadeGroup:Stop()
  row.fadeGroup:Play()
end

local function createRow(parent, index)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(260, ICON_SIZE + 8)

  local btn = CreateFrame("Button", nil, row)
  btn:SetSize(ICON_SIZE, ICON_SIZE)
  btn:SetPoint("RIGHT")
  btn:EnableMouse(true)
  btn:RegisterForClicks("LeftButtonUp")
  row.btn = btn

  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints(btn)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

  local normal = btn:CreateTexture(nil, "BACKGROUND")
  normal:SetAllPoints(btn)
  normal:SetColorTexture(0,0,0,0)
  btn:SetNormalTexture(normal)

  if MASQUE_ACTIVE then
    MasqueGroup:AddButton(btn, { Icon = icon, Normal = normal }, "Action")
  end

  local name = row:CreateFontString(nil, "OVERLAY")
  name:SetFontObject(NAME_FONT)
  name:SetJustifyH("RIGHT")
  name:SetPoint("RIGHT", btn, "LEFT", -10, 8)
  name:SetWidth(220)
  name:SetShadowColor(0,0,0,1)
  name:SetShadowOffset(1,-1)

  local value = row:CreateFontString(nil, "OVERLAY")
  value:SetFontObject(VALUE_FONT)
  value:SetJustifyH("RIGHT")
  value:SetPoint("RIGHT", btn, "LEFT", -10, -8)
  value:SetWidth(220)
  value:SetShadowColor(0,0,0,1)
  value:SetShadowOffset(1,-1)

  row.icon, row.name, row.value = icon, name, value

  btn:SetScript("OnEnter", function(self)
    local entry = row.entry
    if not entry then return end

    local g = getGeneralConfig()
    if g.showTooltip == false then
      return
    end

    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if entry.type == "item" then
      if GameTooltip.SetItemByID then
        GameTooltip:SetItemByID(entry.id)
      else
        GameTooltip:SetText(entryDisplayName(entry))
      end
    else
      local ok = false
      if GameTooltip.SetCurrencyByID then
        ok = pcall(GameTooltip.SetCurrencyByID, GameTooltip, entry.id)
      end
      if not ok then
        local info = C_CurrencyInfo.GetCurrencyInfo(entry.id)
        GameTooltip:SetText((info and info.name) or entryDisplayName(entry))
      end
    end
    GameTooltip:Show()
  end)

  btn:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  btn:SetScript("OnClick", function()
    local entry = row.entry
    if not entry or entry.type ~= "currency" then
      return
    end

    local g = getGeneralConfig()
    if g.clickOpenCurrency == false then
      return
    end

    if type(ToggleCharacter) == "function" then
      pcall(ToggleCharacter, "TokenFrame")
    end
  end)

  rows[index] = row
  return row
end

local function ensureRows(parent, count)
  for i = 1, count do
    if not rows[i] then rows[i] = createRow(parent, i) end
  end
end

-- =========================
-- Update & Render
-- =========================
local function buildVisibleList()
  local list, keys = {}, {}
  local cache = { item = {}, currency = {} }
  local professionSkills = getCharacterProfessionSkillLines()
  local general = getGeneralConfig()
  local debugShowAll = general.debugShowAll == true

  for _, e in ipairs(LIST) do
    local name, icon, qty = resolveEntry(e, cache)
    local cfg = getEntryConfig(e)
    local show = cfg.enabled ~= false

    if debugShowAll and e.type == "currency" then
      show = true
    end

    if show and not (debugShowAll and e.type == "currency") and not SHOW_ZERO_ITEMS then
      show = (qty > 0)
    end

    if show and not (debugShowAll and e.type == "currency") and isCrestEntry(e) then
      local crestMin = cfg.crestMin or 0
      if crestMin > 0 then
        show = (qty >= crestMin)
      end
    end
    
    if show and not (debugShowAll and e.type == "currency") and e.professionSkillLine then
      show = professionSkills[e.professionSkillLine] == true
    end
    if show and not (debugShowAll and e.type == "currency") and cfg.moxieMin600 == true then
      show = (qty >= 600)
    end
    if show and not (debugShowAll and e.type == "currency") and cfg.cofferMin100 == true then
      show = (qty >= 100)
    end

    if show then
      list[#list + 1] = { entry = e, name = name, icon = icon, qty = qty }
      keys[#list] = keyFor(e)
    end
  end

  return list, keys
end

local lastShouldShow = nil
local lastRowCount = 0

function updateAll()
  if not f then return end

  local shouldShow = (not SESSION_HIDDEN) and (IsResting() or FORCE_SHOW_OUT_OF_REST)

  -- Handle resting transition fades
  if lastShouldShow == nil then
    lastShouldShow = shouldShow
    if shouldShow then showFrameInstant() else f:Hide() end
  elseif shouldShow ~= lastShouldShow then
    lastShouldShow = shouldShow
    if shouldShow then
      fadeInFrame()
    else
      fadeOutFrame()
      return
    end
  end

  if not shouldShow then
    return
  end

  local list, keys = buildVisibleList()

  -- Fade out rows that disappeared
  local hasFades = false
  if prevVisibleKeys and next(prevVisibleKeys) then
    local newMap = {}
    for i = 1, #keys do newMap[keys[i]] = i end

    for k, prevIndex in pairs(prevVisibleKeys) do
      if not newMap[k] then
        local row = rows[prevIndex]
        if row and row:IsShown() then
          fadeOutRow(row)
          hasFades = true
        end
      end
    end
  end
  if hasFades then return end

  ensureRows(f, #list)

  -- Position rows
  for i, item in ipairs(list) do
    local row = rows[i]
    row:ClearAllPoints()
    if i == 1 then
      local p = GROW_UP and "BOTTOMRIGHT" or "TOPRIGHT"
      row:SetPoint(p, f, p, 0, 0)
    else
      local prevRow   = rows[i-1]
      local prevEntry = list[i-1].entry
      local extraGap  = (prevEntry and prevEntry.gapAfter) or 0
      local currEntry = item.entry
      if prevEntry and currEntry and prevEntry.section and currEntry.section and prevEntry.section ~= currEntry.section then
        extraGap = math.max(extraGap, SECTION_GAP)
      end
      if GROW_UP then
        row:SetPoint("BOTTOMRIGHT", prevRow, "TOPRIGHT", 0, (GAP + extraGap))
      else
        row:SetPoint("TOPRIGHT", prevRow, "BOTTOMRIGHT", 0, -(GAP + extraGap))
      end
    end
  end

  -- Render
  local skinDirty = false
  for i, item in ipairs(list) do
    local row = rows[i]
    local entry = item.entry
    local icon = item.icon or 134400
    row.entry = entry
    row.btn:SetSize(ICON_SIZE, ICON_SIZE)
    row.icon:SetTexture(icon)
    row.name:SetText(item.name or "Unknown")
    row.value:SetText(item.qty or 0)
    row.value:SetTextColor(rgb(entry.color))
    row:SetAlpha(1)
    row:Show()

    if MASQUE_ACTIVE and row._lastIcon ~= icon then
      row._lastIcon = icon
      skinDirty = true
    end
  end

  -- Fade out extras
  for j = #list + 1, #rows do
    local row = rows[j]
    if row and row:IsShown() then
      fadeOutRow(row)
    end
  end

  if MASQUE_ACTIVE then
    if lastRowCount ~= #list then skinDirty = true end
    if skinDirty then MasqueGroup:ReSkin(true) end
    lastRowCount = #list
  end

  prevVisibleKeys = {}
  for i = 1, #keys do
    prevVisibleKeys[keys[i]] = i
  end
end

local updateQueued = false
local UPDATE_DEBOUNCE = 0.05
function scheduleUpdate()
  if updateQueued then return end
  updateQueued = true
  C_Timer.After(UPDATE_DEBOUNCE, function()
    updateQueued = false
    updateAll()
  end)
end

-- =========================
-- Init + Events
-- =========================
local function printStatus()
  local mode = FORCE_SHOW_OUT_OF_REST and "Override ON" or "Override OFF"
  local hidden = SESSION_HIDDEN and "Hidden" or "Visible"
  print(string.format("|cff33ff99WhatevrOCD Currency|r: %s, %s", mode, hidden))
end

local function handleSlashCommand(msg)
  local namespace, cmd = trim((msg or ""):lower()):match("^(%S+)%s*(.-)$")

  if namespace ~= "currency" then
    return
  end

  if cmd == "" then
    openSettingsPage()
    return
  elseif cmd == "settings" then
    openSettingsPage()
    return
  elseif cmd == "show" then
    SESSION_HIDDEN = false
    FORCE_SHOW_OUT_OF_REST = true
  else
    return
  end

  updateAll()
  printStatus()
end

local module = {
  id = "currency",
  name = "Currency",
  description = "Shows selected currencies and items beside the bag bar while resting.",
  defaultEnabled = true,
}

function module:OnEnable()
  ensureDB()
  ensureSettingsPanel()

  local eventer = CreateFrame("Frame")
  eventer:RegisterEvent("ADDON_LOADED")
  eventer:RegisterEvent("PLAYER_ENTERING_WORLD")
  eventer:RegisterEvent("PLAYER_UPDATE_RESTING")
  eventer:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
  eventer:RegisterEvent("BAG_UPDATE_DELAYED")
  eventer:RegisterEvent("SKILL_LINES_CHANGED")
  eventer:SetScript("OnEvent", function(_, event, loadedAddon)
    if event == "ADDON_LOADED" and loadedAddon == "Blizzard_Settings" then
      ensureSettingsPanel()
    end
    scheduleUpdate()
  end)

  if core and type(core.RegisterSlashSubcommand) == "function" then
    core:RegisterSlashSubcommand("currency", handleSlashCommand)
  end

  C_Timer.After(0.25, function()
    anchorToBagBar()
    updateAll()
  end)

  -- Safety refresh after the initial item and currency caches have populated.
  C_Timer.After(1.0, updateAll)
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
