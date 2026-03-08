local addonName, core = ...

local defaults = {
  features = {
    rightClickModifier = true,
    achievementsBackButton = true,
    totalSoldAuctionAmount = true,
  },
  rightClickModifier = {
    rcmri = false,
    rcmdi = true,
    rcmro = true,
    rcmdo = true,
    rcmtf = 0.2,
  },
  auctionHouseFilterDefaults = {},
}

local function copyDefaults(dst, src)
  for key, value in pairs(src) do
    if type(value) == "table" then
      if type(dst[key]) ~= "table" then
        dst[key] = {}
      end
      copyDefaults(dst[key], value)
    elseif dst[key] == nil then
      dst[key] = value
    end
  end
end

local function ensureDB()
  WhatevrOCDDB = WhatevrOCDDB or {}
  copyDefaults(WhatevrOCDDB, defaults)
end

local function isFeatureEnabled(featureKey)
  return WhatevrOCDDB and WhatevrOCDDB.features and WhatevrOCDDB.features[featureKey]
end

local featureLabels = {
  rightClickModifier = "Right Click Modifier",
  achievementsBackButton = "Achievements Back Button",
  totalSoldAuctionAmount = "Total Sold Auction Amount",
}

local featureOrder = {
  "rightClickModifier",
  "achievementsBackButton",
  "totalSoldAuctionAmount",
}

local function getQualityLabel(itemQuality)
  local text = _G["ITEM_QUALITY" .. itemQuality .. "_DESC"] or ("Quality " .. tostring(itemQuality))
  if C_Item and C_Item.GetItemQualityColor then
    local _, _, _, hex = C_Item.GetItemQualityColor(itemQuality)
    if hex then
      return "|c" .. hex .. text .. "|r"
    end
  end
  return text
end

local function getAuctionFilterEntries()
  local enum = Enum and Enum.AuctionHouseFilter
  local quality = Enum and Enum.ItemQuality
  if not enum then
    return {}
  end

  local entries = {}
  local function add(id, label, defaultValue)
    if id ~= nil then
      entries[#entries + 1] = { id = id, label = label, defaultValue = defaultValue }
    end
  end

  add(enum.UncollectedOnly, AUCTION_HOUSE_FILTER_UNCOLLECTED_ONLY or "Uncollected only", false)
  add(enum.UsableOnly, AUCTION_HOUSE_FILTER_USABLE_ONLY or "Usable only", false)
  add(enum.CurrentExpansionOnly, AUCTION_HOUSE_FILTER_CURRENTEXPANSION_ONLY or "Current expansion only", false)
  add(enum.UpgradesOnly, AUCTION_HOUSE_FILTER_UPGRADES_ONLY or "Upgrades only", false)
  add(enum.PoorQuality, getQualityLabel((quality and quality.Poor) or 0), true)
  add(enum.CommonQuality, getQualityLabel((quality and quality.Common) or 1), true)
  add(enum.UncommonQuality, getQualityLabel((quality and quality.Uncommon) or 2), true)
  add(enum.RareQuality, getQualityLabel((quality and quality.Rare) or 3), true)
  add(enum.EpicQuality, getQualityLabel((quality and quality.Epic) or 4), true)
  add(enum.LegendaryQuality, getQualityLabel((quality and quality.Legendary) or 5), true)
  add(enum.ArtifactQuality, getQualityLabel((quality and quality.Artifact) or 6), true)
  add(enum.LegendaryCraftedItemOnly, AUCTION_HOUSE_FILTER_RUNECARVING or "Legendary crafted only", false)

  return entries
end

local function getAuctionFilterGroups()
  local enum = Enum and Enum.AuctionHouseFilter
  if not enum then
    return {}
  end

  return {
    {
      category = nil,
      items = {
        enum.UncollectedOnly,
        enum.UsableOnly,
        enum.CurrentExpansionOnly,
      },
    },
    {
      category = AUCTION_HOUSE_FILTER_CATEGORY_EQUIPMENT or "Equipment",
      items = {
        enum.UpgradesOnly,
      },
    },
    {
      category = AUCTION_HOUSE_FILTER_CATEGORY_RARITY or "Rarity",
      items = {
        enum.PoorQuality,
        enum.CommonQuality,
        enum.UncommonQuality,
        enum.RareQuality,
        enum.EpicQuality,
        enum.LegendaryQuality,
        enum.ArtifactQuality,
        enum.LegendaryCraftedItemOnly,
      },
    },
  }
end

local function ensureAuctionFilterDefaults()
  local entries = getAuctionFilterEntries()
  WhatevrOCDDB.auctionHouseFilterDefaults = type(WhatevrOCDDB.auctionHouseFilterDefaults) == "table" and WhatevrOCDDB.auctionHouseFilterDefaults or {}

  local db = WhatevrOCDDB.auctionHouseFilterDefaults
  local valid = {}
  for _, entry in ipairs(entries) do
    valid[entry.id] = true
    if type(db[entry.id]) ~= "boolean" then
      db[entry.id] = entry.defaultValue
    end
  end

  for index, value in pairs(db) do
    if type(index) ~= "number" or type(value) ~= "boolean" or not valid[index] then
      db[index] = nil
    end
  end
end

local function applyAuctionFilters()
  ensureAuctionFilterDefaults()
  local source = WhatevrOCDDB.auctionHouseFilterDefaults

  if type(AUCTION_HOUSE_DEFAULT_FILTERS) ~= "table" then
    AUCTION_HOUSE_DEFAULT_FILTERS = {}
  end

  if AUCTION_HOUSE_DEFAULT_FILTERS == source then
    return
  end

  wipe(AUCTION_HOUSE_DEFAULT_FILTERS)
  for index, value in pairs(source) do
    AUCTION_HOUSE_DEFAULT_FILTERS[index] = value
  end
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
    or not Settings.RegisterAddOnSetting
    or not Settings.CreateCheckbox then
    return
  end

  local rootCategory = core and core.GetRootCategory and core:GetRootCategory() or nil
  if not rootCategory then
    return
  end

  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "General")
  addHeader(category, "General")
  addHeader(category, "Features")

  for _, featureKey in ipairs(featureOrder) do
    local settingID = "WHATEVROCD_FEATURE_" .. featureKey:upper()
    local defaultValue = defaults.features[featureKey] == true and Settings.Default.True or Settings.Default.False
    local setting = Settings.RegisterProxySetting(
      category,
      settingID,
      Settings.VarType.Boolean,
      featureLabels[featureKey],
      defaultValue,
      function()
        return WhatevrOCDDB.features[featureKey] == true
      end,
      function(value)
        WhatevrOCDDB.features[featureKey] = (value == true)
        if StaticPopup_Show then
          StaticPopup_Show("CONFIG_RL")
        end
      end
    )
    Settings.CreateCheckbox(category, setting, "Requires reload to fully apply.")
  end

  Settings.RegisterAddOnCategory(category)

  local auctionEntries = getAuctionFilterEntries()
  local auctionLabelsByID = {}
  local auctionDefaultsByID = {}
  for _, entry in ipairs(auctionEntries) do
    auctionLabelsByID[entry.id] = entry.label
    auctionDefaultsByID[entry.id] = entry.defaultValue
  end

  if #auctionEntries > 0 then
    ensureAuctionFilterDefaults()

    local ahCategory = Settings.RegisterVerticalLayoutSubcategory(category, "Auction House Filter Defaults")
    addHeader(ahCategory, "Auction House Filter Defaults")

    for _, group in ipairs(getAuctionFilterGroups()) do
      if group.category then
        addHeader(ahCategory, group.category)
      end
      for _, id in ipairs(group.items) do
        if auctionLabelsByID[id] ~= nil and auctionDefaultsByID[id] ~= nil then
          local setting = Settings.RegisterAddOnSetting(
            ahCategory,
            "filters" .. tostring(id),
            id,
            WhatevrOCDDB.auctionHouseFilterDefaults,
            "boolean",
            auctionLabelsByID[id],
            auctionDefaultsByID[id]
          )
          Settings.CreateCheckbox(ahCategory, setting, "Default state when opening Auction House.")
        end
      end
    end

    Settings.RegisterAddOnCategory(ahCategory)
  end
end

local function initRightClickModifier()
  if not isFeatureEnabled("rightClickModifier") then
    return
  end

  local db = WhatevrOCDDB.rightClickModifier
  local index = {
    [1] = "rcmri",
    [2] = "rcmdi",
    [3] = "rcmro",
    [4] = "rcmdo",
    [5] = "rcmtf",
  }

  local lastClickTime, now = 0, GetTime

  local function stopClick()
    lastClickTime = now()
    MouselookStop()
  end

  WorldFrame:HookScript("OnMouseUp", function(_, button)
    if button ~= "RightButton" then
      return
    end

    if UnitAffectingCombat("player") then
      if not db[index[1]] then
        if db[index[2]] then
          if db[index[5]] + lastClickTime < now() then
            stopClick()
          end
        else
          stopClick()
        end
      end
    else
      if not db[index[3]] then
        if db[index[4]] then
          if db[index[5]] + lastClickTime < now() then
            stopClick()
          end
        else
          stopClick()
        end
      end
    end
  end)
end

local function initAuctionHouseFilterDefaults()
  ensureAuctionFilterDefaults()

  local frame = CreateFrame("Frame")
  local function hookAuctionHouseOnShow()
    if AuctionHouseFrame and not frame._whatevrOCDHookedOnShow then
      AuctionHouseFrame:HookScript("OnShow", function()
        applyAuctionFilters()
      end)
      frame._whatevrOCDHookedOnShow = true
    end
  end

  frame:RegisterEvent("PLAYER_LOGIN")
  frame:RegisterEvent("ADDON_LOADED")
  frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
      ensureAuctionFilterDefaults()

      if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Blizzard_AuctionHouseUI") then
        hookAuctionHouseOnShow()
        applyAuctionFilters()
      end
      return
    end

    if event == "ADDON_LOADED" and arg1 == "Blizzard_AuctionHouseUI" then
      hookAuctionHouseOnShow()
      applyAuctionFilters()
    end
  end)
end

local function initAchievementsBackButton()
  if not isFeatureEnabled("achievementsBackButton") then
    return
  end

  local started = false
  local history = {}
  local goingBackFlag = false

  local lastCategoryChangeTime = GetTime()
  local lastCategoryID = nil
  local lastCategoryScrollPosition = nil
  local lastCategoryCollapseState = {}

  local lastAchievementChangeTime = GetTime()
  local lastAchievementID = nil
  local lastAchievementScrollPosition = nil

  local backButton = nil

  local function AchievmentsBack()
    if next(history) == nil then
      return
    end

    goingBackFlag = true

    local _, storedAchievementID, _, storedCategoryID, _, _, storedAchievementsScrollPosition, storedCategoriesScrollPosition, storedCategoryCollapseState = unpack(tremove(history))

    if WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE then
      achievementFunctions.selectedCategory = storedCategoryID

      if storedCategoryID == "summary" then
        AchievementFrame_ShowSubFrame(AchievementFrameSummary)
      else
        AchievementFrameAchievements_Update()
      end

      if storedAchievementID then
        AchievementFrame_SelectAchievement(storedAchievementID)
      end

      if type(storedCategoryCollapseState) == "table" then
        for _, category in pairs(ACHIEVEMENTUI_CATEGORIES) do
          if storedCategoryCollapseState[category.id] then
            category.collapsed = storedCategoryCollapseState[category.id].collapsed
            category.hidden = storedCategoryCollapseState[category.id].hidden
          end
        end
      end
      AchievementFrameCategories_Update()

      if storedCategoriesScrollPosition ~= nil then
        AchievementFrameCategoriesContainer.scrollBar:SetValue(storedCategoriesScrollPosition)
      end
      if storedAchievementsScrollPosition ~= nil then
        AchievementFrameAchievementsContainer.scrollBar:SetValue(storedAchievementsScrollPosition)
      end
    else
      AchievementFrame_UpdateAndSelectCategory(storedCategoryID)

      if storedAchievementID then
        AchievementFrame_SelectAchievement(storedAchievementID)
      end

      if storedCategoriesScrollPosition ~= nil then
        AchievementFrameCategories.ScrollBar:SetScrollPercentage(storedCategoriesScrollPosition)
      end
      if storedAchievementsScrollPosition ~= nil then
        AchievementFrameAchievements.ScrollBar:SetScrollPercentage(storedAchievementsScrollPosition)
      end
    end

    if next(history) == nil then
      backButton:Disable()
    end

    goingBackFlag = false
  end

  local function RememberLastState()
    if goingBackFlag or not lastCategoryID then
      return
    end
    if next(history) and history[#history][1] == GetTime() then
      return
    end

    local lastAchievementTitle, lastCategoryTitle, lastCategoryParentID

    if lastAchievementID then
      _, lastAchievementTitle = GetAchievementInfo(lastAchievementID)
    end

    if lastCategoryID == "summary" then
      lastCategoryTitle, lastCategoryParentID = ACHIEVEMENT_SUMMARY_CATEGORY, -1
    else
      lastCategoryTitle, lastCategoryParentID = GetCategoryInfo(lastCategoryID)
    end

    local lastCategoryCollapseStateToInsert = {}
    for k, v in pairs(lastCategoryCollapseState) do
      lastCategoryCollapseStateToInsert[k] = {}
      lastCategoryCollapseStateToInsert[k].collapsed = v.collapsed
      lastCategoryCollapseStateToInsert[k].hidden = v.hidden
    end

    tinsert(history, {
      GetTime(),
      lastAchievementID,
      lastAchievementTitle,
      lastCategoryID,
      lastCategoryTitle,
      lastCategoryParentID,
      lastAchievementScrollPosition,
      lastCategoryScrollPosition,
      lastCategoryCollapseStateToInsert,
    })

    backButton:Enable()
  end

  hooksecurefunc("UIParentLoadAddOn", function(name)
    if name ~= "Blizzard_AchievementUI" or started then
      return
    end

    local buttonParentFrame = nil
    local buttonAnchorFrame = nil

    if WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE then
      hooksecurefunc("AchievementFrameCategories_Update", function()
        if lastCategoryID ~= achievementFunctions.selectedCategory then
          RememberLastState()

          lastCategoryChangeTime = GetTime()
          lastCategoryID = achievementFunctions.selectedCategory
          lastCategoryScrollPosition = AchievementFrameCategoriesContainer.scrollBar:GetValue()

          lastCategoryCollapseState = wipe(lastCategoryCollapseState) or {}
          for _, category in pairs(ACHIEVEMENTUI_CATEGORIES) do
            lastCategoryCollapseState[category.id] = {}
            lastCategoryCollapseState[category.id].collapsed = category.collapsed
            lastCategoryCollapseState[category.id].hidden = category.hidden
          end

          lastAchievementID = nil
        end
      end)

      hooksecurefunc("AchievementFrameAchievements_Update", function()
        local achievementID = AchievementFrameAchievements.selection
        if achievementID and achievementID ~= lastAchievementID then
          if lastCategoryID ~= GetAchievementCategory(achievementID) or lastAchievementID then
            RememberLastState()
          end

          lastAchievementChangeTime = GetTime()
          lastAchievementID = achievementID
          lastAchievementScrollPosition = AchievementFrameAchievementsContainer.scrollBar:GetValue()
        end
      end)

      AchievementFrameAchievementsContainer.scrollBar:HookScript("OnValueChanged", function(_, value)
        if lastAchievementChangeTime == GetTime() and lastAchievementScrollPosition ~= value then
          lastAchievementScrollPosition = value
        end
      end)

      AchievementFrameCategoriesContainer.scrollBar:HookScript("OnValueChanged", function(_, value)
        if (lastCategoryChangeTime == GetTime() or lastAchievementChangeTime == GetTime()) and lastCategoryScrollPosition ~= value then
          lastCategoryScrollPosition = value
        end
      end)

      buttonParentFrame = AchievementFrameHeader
      buttonAnchorFrame = AchievementFrameHeaderPointBorder
    else
      hooksecurefunc("AchievementFrameCategories_OnCategoryChanged", function(categoryID)
        if lastCategoryID ~= categoryID then
          RememberLastState()

          lastCategoryChangeTime = GetTime()
          lastCategoryID = categoryID
          lastCategoryScrollPosition = AchievementFrameCategories.ScrollBox.scrollPercentage

          lastAchievementID = nil
        end
      end)

      hooksecurefunc("AchievementFrame_SelectAchievement", function(achievementID)
        if achievementID and achievementID ~= lastAchievementID then
          RememberLastState()

          lastAchievementChangeTime = GetTime()
          lastAchievementID = achievementID
          lastAchievementScrollPosition = AchievementFrameAchievements.ScrollBox.scrollPercentage

          lastCategoryScrollPosition = AchievementFrameCategories.ScrollBox.scrollPercentage
        end
      end)

      hooksecurefunc(AchievementTemplateMixin, "ProcessClick", function()
        local achievementID = AchievementFrameAchievements_GetSelectedAchievementId()

        if achievementID and achievementID ~= lastAchievementID and achievementID ~= 0 then
          if lastCategoryID ~= GetAchievementCategory(achievementID) or lastAchievementID then
            RememberLastState()
          end

          lastAchievementChangeTime = GetTime()
          lastAchievementID = achievementID
          lastAchievementScrollPosition = AchievementFrameAchievements.ScrollBox.scrollPercentage

          lastCategoryScrollPosition = AchievementFrameCategories.ScrollBox.scrollPercentage
        end
      end)

      local achievementScrollBar = AchievementFrameAchievements.ScrollBar
      achievementScrollBar:RegisterCallback(achievementScrollBar.Event.OnScroll, function(_, scrollPercent)
        if lastAchievementChangeTime == GetTime() and lastAchievementScrollPosition ~= scrollPercent then
          lastAchievementScrollPosition = scrollPercent
        end
      end)

      local categoryScrollBar = AchievementFrameCategories.ScrollBar
      categoryScrollBar:RegisterCallback(categoryScrollBar.Event.OnScroll, function(_, scrollPercent)
        if (lastCategoryChangeTime == GetTime() or lastAchievementChangeTime == GetTime()) and lastCategoryScrollPosition ~= scrollPercent then
          lastCategoryScrollPosition = scrollPercent
        end
      end)

      buttonParentFrame = AchievementFrame.Header
      buttonAnchorFrame = AchievementFrame.Header.PointBorder
    end

    backButton = CreateFrame("Button", nil, buttonParentFrame)
    backButton:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
    backButton:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down")
    backButton:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Disabled")
    backButton:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")

    local isElvUISkin = false
    if C_AddOns.IsAddOnLoaded("ElvUI") then
      local E = unpack(ElvUI or {})
      if E and E.private and E.private.skins and E.private.skins.blizzard and E.private.skins.blizzard.enable and E.private.skins.blizzard.achievement then
        isElvUISkin = true
      end
    end

    local hasKrowiFilter = C_AddOns.IsAddOnLoaded("Krowi_AchievementFilter")

    if isElvUISkin then
      backButton:SetSize(25, 25)
      if hasKrowiFilter then
        backButton:SetPoint("BOTTOMRIGHT", AchievementFrameCategories, "TOPRIGHT", 0, -1)
      else
        backButton:SetPoint("BOTTOMLEFT", AchievementFrameAchievements, "TOPLEFT", -1, -3)
      end
    else
      backButton:SetSize(29, 29)
      if hasKrowiFilter then
        backButton:SetPoint("BOTTOM", KrowiAF_AchievementFrameBrowsingHistoryPrevAchievementButton, "TOP", 0, -5)
      else
        backButton:SetPoint("LEFT", buttonAnchorFrame, "RIGHT", 10, 1)
      end
    end

    backButton:SetScript("OnClick", function()
      AchievmentsBack()
    end)
    backButton:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(BACK)
    end)
    backButton:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)

    backButton:Disable()
    started = true
  end)
end

local function initTotalSoldAuctionAmount()
  if not isFeatureEnabled("totalSoldAuctionAmount") then
    return
  end

  local function profits()
    local sum = 0
    local profit = 0

    for _, val in pairs(C_AuctionHouse.GetOwnedAuctions()) do
      if val.status == 1 then
        sum = sum + val.buyoutAmount
        profit = profit + val.buyoutAmount
      else
        sum = sum + (val.buyoutAmount * val.quantity)
      end
    end

    return sum / 10000, profit / 10000
  end

  local frame = CreateFrame("Frame")
  frame:RegisterEvent("OWNED_AUCTIONS_UPDATED")
  frame:SetScript("OnEvent", function()
    if not AuctionHouseFrame or not AuctionHouseFrame.AuctionsFrame or not AuctionHouseFrame.AuctionsFrame.CancelAuctionButton then
      return
    end

    local textFrame = _G.pm_profits or CreateFrame("Frame", "pm_profits", AuctionHouseFrame.AuctionsFrame.CancelAuctionButton)
    textFrame:SetSize(100, 16)
    textFrame:SetPoint("RIGHT", AuctionHouseFrame.AuctionsFrame.CancelAuctionButton, "LEFT", -10, 0)

    textFrame.Text = textFrame.Text or textFrame:CreateFontString()
    textFrame.Text:SetFontObject(GameFontNormal)
    textFrame.Text:SetPoint("RIGHT")
    textFrame.Text:SetJustifyH("CENTER")
    textFrame.Text:SetJustifyV("MIDDLE")

    local sum, profit = profits()
    textFrame.Text:SetText(profit .. "g / " .. sum .. "g")
  end)
end

local module = {
  id = "general",
  name = "General",
  defaultEnabled = true,
}

function module:OnEnable()
  ensureDB()
  createSettingsPanel()
  initRightClickModifier()
  initAuctionHouseFilterDefaults()
  initAchievementsBackButton()
  initTotalSoldAuctionAmount()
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
