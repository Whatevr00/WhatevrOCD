local addonName, core = ...

local defaults = {
  features = {
    paragonReputation = true,
    stackTracker = false,
    rightClickModifier = true,
    totalSoldAuctionAmount = true,
    useFriendNotesAsNames = false,
    hideDmgMeterWhenNotInInstance = false,
    worldQuestsInQuestLog = true,
  },
  rightClickModifier = {
    rcmri = false,
    rcmdi = true,
    rcmro = true,
    rcmdo = true,
    rcmtf = 0.2,
  },
  autoQuestTurnIn = {
    enabled = false,
    point = "CENTER",
    relativePoint = "CENTER",
    x = 0,
    y = -180,
  },
  auctionHouseCurrentExpansionOnly = false,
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

  local legacyAuctionFilters = WhatevrOCDDB.auctionHouseFilterDefaults
  local currentExpansionFilter = Enum and Enum.AuctionHouseFilter and Enum.AuctionHouseFilter.CurrentExpansionOnly
  if WhatevrOCDDB.auctionHouseCurrentExpansionOnly == nil
    and type(legacyAuctionFilters) == "table"
    and currentExpansionFilter ~= nil then
    WhatevrOCDDB.auctionHouseCurrentExpansionOnly = legacyAuctionFilters[currentExpansionFilter] == true
  end
  WhatevrOCDDB.auctionHouseFilterDefaults = nil

  copyDefaults(WhatevrOCDDB, defaults)
end

local function isFeatureEnabled(featureKey)
  return WhatevrOCDDB and WhatevrOCDDB.features and WhatevrOCDDB.features[featureKey]
end

local featureLabels = {
  paragonReputation = "Paragon Reputation",
  stackTracker = "Stack Tracker",
  rightClickModifier = "Right Click Modifier",
  totalSoldAuctionAmount = "Total Sold Auction Amount",
  useFriendNotesAsNames = "Use Friend Notes as Names",
  worldQuestsInQuestLog = "World Quests listed in Quest Log.",
}

local function applyAuctionFilters()
  local currentExpansionFilter = Enum and Enum.AuctionHouseFilter and Enum.AuctionHouseFilter.CurrentExpansionOnly
  if currentExpansionFilter == nil then
    return
  end

  AUCTION_HOUSE_DEFAULT_FILTERS = type(AUCTION_HOUSE_DEFAULT_FILTERS) == "table" and AUCTION_HOUSE_DEFAULT_FILTERS or {}
  AUCTION_HOUSE_DEFAULT_FILTERS[currentExpansionFilter] = WhatevrOCDDB.auctionHouseCurrentExpansionOnly == true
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
  addHeader(category, "Features")

  local featureTooltips = {
    paragonReputation = "Enhances Paragon reputation bars. Requires Reload to Apply.",
    stackTracker = "Tracks the bags-and-bank stack count of one item with a movable button. Requires Reload to Apply.",
    rightClickModifier = "Adjusts right-click mouselook behavior. Requires Reload to Apply.",
    totalSoldAuctionAmount = "Adds Total Auction Values to Bottom of Auctions Sold Page. Requires Reload to Apply.",
    useFriendNotesAsNames = "Renames Friends as Their Note Entry. Requires Reload to Apply.",
    worldQuestsInQuestLog = "Adds active world quests to the Quest Log. Requires Reload to Apply.",
  }

  local generalOptions = {
    { id = "autoQuest", label = "Auto Quest" },
  }
  for featureKey, label in pairs(featureLabels) do
    generalOptions[#generalOptions + 1] = {
      id = featureKey,
      label = label,
      featureKey = featureKey,
    }
  end

  local tooltipIDModule = core and core.modules and core.modules.tooltipid
  if tooltipIDModule then
    generalOptions[#generalOptions + 1] = {
      id = "tooltipID",
      label = tooltipIDModule.name or "Tooltip ID",
    }
  end

  table.sort(generalOptions, function(left, right)
    local leftLabel = left.label:lower()
    local rightLabel = right.label:lower()
    if leftLabel == rightLabel then
      return left.id < right.id
    end
    return leftLabel < rightLabel
  end)

  for _, option in ipairs(generalOptions) do
    if option.featureKey then
      local featureKey = option.featureKey
      local defaultValue = defaults.features[featureKey] == true and Settings.Default.True or Settings.Default.False
      local setting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_FEATURE_" .. featureKey:upper(),
        Settings.VarType.Boolean,
        option.label,
        defaultValue,
        function()
          return WhatevrOCDDB.features[featureKey] == true
        end,
        function(value)
          WhatevrOCDDB.features[featureKey] = value == true
          if StaticPopup_Show then
            StaticPopup_Show("CONFIG_RL")
          end
        end
      )
      Settings.CreateCheckbox(category, setting, featureTooltips[featureKey])
    elseif option.id == "autoQuest" then
      local setting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_AUTO_QUEST",
        Settings.VarType.Boolean,
        option.label,
        Settings.Default.False,
        function()
          return WhatevrOCDDB.autoQuestTurnIn.enabled == true
        end,
        function(value)
          WhatevrOCDDB.autoQuestTurnIn.enabled = value == true
          local autoQuestFrame = _G.WhatevrOCD_AutoQuestTurnInFrame
          if autoQuestFrame and autoQuestFrame.CheckButton then
            autoQuestFrame.CheckButton:SetChecked(value == true)
          end
        end
      )
      Settings.CreateCheckbox(category, setting, "Automatically accepts quests and turns in quests without multiple reward choices.")
    elseif option.id == "tooltipID" then
      local setting = Settings.RegisterProxySetting(
        category,
        "WHATEVROCD_MODULE_TOOLTIPID",
        Settings.VarType.Boolean,
        option.label,
        tooltipIDModule.defaultEnabled and Settings.Default.True or Settings.Default.False,
        function()
          return core:IsModuleEnabled("tooltipid")
        end,
        function(value)
          WhatevrOCDDB.core.modulesEnabled.tooltipid = value == true
          if StaticPopup_Show then
            StaticPopup_Show("CONFIG_RL")
          end
        end
      )
      Settings.CreateCheckbox(category, setting, "Adds IDs to Tooltips. Requires Reload.")
    end
  end

  addHeader(category, "Auction House")
  local auctionSetting = Settings.RegisterAddOnSetting(
    category,
    "WHATEVROCD_AUCTION_HOUSE_CURRENT_EXPANSION_ONLY",
    "auctionHouseCurrentExpansionOnly",
    WhatevrOCDDB,
    "boolean",
    "Default to Current Expansion",
    defaults.auctionHouseCurrentExpansionOnly
  )
  Settings.CreateCheckbox(category, auctionSetting, "Sets Current Expansion Only as the default filter when opening the Auction House.")

  if isFeatureEnabled("stackTracker") and core and type(core.AddStackTrackerSettings) == "function" then
    core:AddStackTrackerSettings(category)
  end

  Settings.RegisterAddOnCategory(category)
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

local function initUseFriendNotesAsNames()
  if not isFeatureEnabled("useFriendNotesAsNames") then
    return
  end

  local eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("PLAYER_LOGIN")
  eventFrame:RegisterEvent("FRIENDLIST_UPDATE")
  eventFrame:RegisterEvent("BN_FRIEND_INFO_CHANGED")
  eventFrame:RegisterEvent("BN_FRIEND_ACCOUNT_ONLINE")
  eventFrame:RegisterEvent("BN_FRIEND_ACCOUNT_OFFLINE")

  local WOW = _G.FRIENDS_BUTTON_TYPE_WOW
  local BNET = _G.FRIENDS_BUTTON_TYPE_BNET
  local STAR_OFFSET_X, STAR_OFFSET_Y = 0, -14

  local function getButtonNameFS(button)
    return button and (button.Name or button.name)
  end

  local function getRowTypeAndId(button)
    if not button then
      return nil, nil
    end
    local btype = button.buttonType or button.FriendType or button.type
    local id = button.id or button.index
    local ed = button.elementData
    if ed then
      btype = btype or ed.buttonType
      id = id or ed.id
    end
    return btype, id
  end

  local function getNoteNameFav(btype, id)
    if not (btype and id) then
      return nil, nil, nil
    end
    if btype == WOW then
      if C_FriendList and C_FriendList.GetFriendInfoByIndex then
        local info = C_FriendList.GetFriendInfoByIndex(id)
        if info then
          return (info.notes or info.note), info.name, info.isFavorite == true
        end
      end
    elseif btype == BNET then
      if C_BattleNet and C_BattleNet.GetFriendAccountInfo then
        local acc = C_BattleNet.GetFriendAccountInfo(id)
        if acc then
          return acc.note, (acc.accountName or acc.battleTag), acc.isFavorite == true
        end
      elseif BNGetFriendInfo then
        local presenceName, _, battleTag, _, _, _, _, _, _, _, _, _, _, _, _, noteText = BNGetFriendInfo(id)
        return noteText, (presenceName or battleTag), false
      end
    end
    return nil, nil, nil
  end

  local function findFavoriteTexture(button)
    if not button then
      return nil
    end
    local fav = button.Favorite or button.FavoriteIcon or button.FavoriteStar or button.FavoriteIconTexture
    if fav and fav.GetObjectType and fav:GetObjectType() == "Texture" then
      return fav
    end

    local i, region = 1
    while true do
      region = select(i, button:GetRegions())
      if not region then
        break
      end
      if region.GetObjectType and region:GetObjectType() == "Texture" then
        local atlas = region.GetAtlas and region:GetAtlas()
        local name = region.GetName and region:GetName()
        if (atlas and atlas:lower():find("favorite")) or (name and name:lower():find("favorite")) then
          return region
        end
      end
      i = i + 1
    end
    return nil
  end

  local function repositionFavoriteStar(button, nameFS, isFavorite)
    local star = findFavoriteTexture(button)
    if not star then
      return
    end

    if not isFavorite then
      if star.Hide then
        star:Hide()
      end
      return
    end

    if star.Show then
      star:Show()
    end
    if star.ClearAllPoints then
      star:ClearAllPoints()
    end

    if nameFS then
      star:SetPoint("RIGHT", nameFS, "LEFT", STAR_OFFSET_X, STAR_OFFSET_Y)
    else
      star:SetPoint("LEFT", button, "LEFT", 6 + STAR_OFFSET_X, STAR_OFFSET_Y)
    end

    if star.SetDrawLayer then
      star:SetDrawLayer("ARTWORK")
    end
  end

  local function applyNoteToButton(button)
    if not button or not button.IsShown or not button:IsShown() then
      return
    end

    if button.gameAccountInfo then
      repositionFavoriteStar(button, getButtonNameFS(button), false)
      return
    end

    local nameFS = getButtonNameFS(button)
    if not nameFS or not nameFS.SetText then
      return
    end

    local btype, id = getRowTypeAndId(button)
    if not (btype and id and (btype == WOW or btype == BNET)) then
      repositionFavoriteStar(button, nameFS, false)
      return
    end

    local note, defaultName, isFavorite = getNoteNameFav(btype, id)
    if note and note ~= "" then
      nameFS:SetText(note)
    elseif defaultName and defaultName ~= "" then
      nameFS:SetText(defaultName)
    end

    repositionFavoriteStar(button, nameFS, isFavorite == true)
  end

  local function refreshVisibleButtons()
    if _G.FriendsListFrame and _G.FriendsListFrame.ScrollBox and _G.FriendsListFrame.ScrollBox.ForEachFrame then
      _G.FriendsListFrame.ScrollBox:ForEachFrame(applyNoteToButton)
    end

    local sf = _G.FriendsFrameFriendsScrollFrame
    if sf and sf.buttons then
      for _, button in ipairs(sf.buttons) do
        applyNoteToButton(button)
      end
    end
  end

  local function hookFriendsUI()
    if eventFrame.__hooked then
      return
    end
    eventFrame.__hooked = true

    if type(_G.FriendsFrame_UpdateFriends) == "function" then
      hooksecurefunc("FriendsFrame_UpdateFriends", refreshVisibleButtons)
    end

    if _G.FriendsListFrame and _G.FriendsListFrame.ScrollBox and _G.FriendsListFrame.ScrollBox.RegisterCallback then
      local sb = _G.FriendsListFrame.ScrollBox
      sb:RegisterCallback(_G.ScrollBoxListMixin.Event.OnDataRangeChanged, refreshVisibleButtons, addonName)
      sb:RegisterCallback(_G.ScrollBoxListMixin.Event.OnUpdate, refreshVisibleButtons, addonName)
    end

    local container = _G.FriendsListFrame or _G.FriendsFrame
    if container and container.HookScript then
      container:HookScript("OnShow", refreshVisibleButtons)
    end
  end

  eventFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
      hookFriendsUI()
      refreshVisibleButtons()
    else
      refreshVisibleButtons()
    end
  end)
end

local function initMasqueSkins()
  local MSQ = LibStub and LibStub("Masque", true)
  if not MSQ then
    return
  end

  local addonVersion = "1.0.0"
  if C_AddOns and C_AddOns.GetAddOnMetadata then
    addonVersion = C_AddOns.GetAddOnMetadata(addonName, "Version") or addonVersion
  end

  MSQ:AddSkin("Cooldown Manager", {
    Shape = "Blizzard",
    API_VERSION = 110210,
    Description = "Replicates Blizzard's cooldown manager",
    Version = addonVersion,
    Author = "Felicific",
    Mask = {
      Atlas = "UI-HUD-CoolDownManager-Mask",
      SetAllPoints = true,
    },
    Icon = {
      Width = 36,
      Height = 36,
      UseMask = true,
    },
    Normal = {
      Atlas = "UI-HUD-CoolDownManager-IconOverlay",
      Width = 48,
      Height = 48,
    },
    Cooldown = {
      Texture = [[Interface\HUD\UI-HUD-CoolDownManager-Icon-Swipe]],
      Color = { 0, 0, 0, 0.7 },
      SetAllPoints = true,
      EdgeTexture = [[Interface\Cooldown\UI-HUD-ActionBar-SecondaryCooldown]],
    },
  })

  local baseTexturePath = [[Interface\AddOns\WhatevrOCD\Textures\]]
  MSQ:AddSkin("Kenzo", {
    Author = "icw82",
    Version = "2.0.0",
    Masque_Version = 60000,
    Shape = "Square",
    Icon = {
      Width = 32,
      Height = 32,
      TexCoords = { 0.06, 0.94, 0.06, 0.94 },
    },
    Backdrop = {
      Width = 64,
      Height = 64,
      BlendMode = "BLEND",
      Color = { 50, 50, 50, 1 },
      Texture = baseTexturePath .. "Backdrop",
    },
    Normal = {
      Width = 64,
      Height = 64,
      Static = true,
      BlendMode = "BLEND",
      Texture = baseTexturePath .. "Normal",
    },
    Gloss = {
      Width = 64,
      Height = 64,
      Color = { 1, 1, 1, 0.3 },
      Texture = baseTexturePath .. "Gloss",
    },
    Highlight = {
      Width = 64,
      Height = 64,
      Color = { 0, 0.5, 1, 1 },
      Texture = baseTexturePath .. "Highlight",
    },
    Checked = {
      Width = 64,
      Height = 64,
      BlendMode = "ADD",
      Color = { 1, 0.8, 0.2, 1 },
      Texture = baseTexturePath .. "Checked",
    },
    Border = {
      Width = 64,
      Height = 64,
      BlendMode = "ADD",
      Color = { 1, 1, 1, 0.5 },
      Texture = baseTexturePath .. "Highlight",
    },
    Pushed = {
      Width = 64,
      Height = 64,
      Color = { 0, 0, 0, 1 },
      Texture = baseTexturePath .. "Pushed",
    },
    Cooldown = {
      Width = 32,
      Height = 32,
    },
    AutoCastable = {
      Width = 64,
      Height = 64,
      Texture = baseTexturePath .. "AutoCastable",
    },
    Flash = {
      Width = 64,
      Height = 64,
      Color = { 1, 0, 0, 1 },
    },
    Disabled = {
      Width = 64,
      Height = 64,
      Static = true,
      Color = { 1, 1, 1, 0.5 },
    },
    Name = {
      Width = 32,
      Height = 10,
      OffsetY = 3,
    },
    Count = {
      Width = 32,
      Height = 10,
      OffsetX = -2,
      OffsetY = 3,
    },
    HotKey = {
      Width = 32,
      Height = 10,
      OffsetX = -1,
      OffsetY = -4,
    },
    AutoCast = {
      Width = 32,
      Height = 32,
      OffsetX = 0.5,
      OffsetY = -0.5,
    },
  }, true)
end

local function getDamageMeter()
  return _G.DamageMeter
end

local function registerDamageMeterSlashCommand()
  core:RegisterSlashSubcommand("dmgmeter", function()
    local damageMeter = getDamageMeter()
    if not damageMeter then
      print("|cff80c0ffWhatevrOCD|r: DamageMeter not found.")
      return
    end

    if damageMeter.IsShown and damageMeter:IsShown() then
      if damageMeter.Hide then
        damageMeter:Hide()
      end
      print("|cff80c0ffWhatevrOCD|r: Damage meter hidden.")
    else
      if damageMeter.Show then
        damageMeter:Show()
      end
      print("|cff80c0ffWhatevrOCD|r: Damage meter shown.")
    end
  end)
end

local function initHideDmgMeterWhenNotInInstance()
  if not isFeatureEnabled("hideDmgMeterWhenNotInInstance") then
    return
  end

  local frame = CreateFrame("Frame")

  local function updateDamageMeterVisibility()
    local damageMeter = getDamageMeter()
    if not damageMeter then
      return
    end

    local inInstance = IsInInstance()
    if inInstance then
      if damageMeter.Show then
        damageMeter:Show()
      end
    else
      if damageMeter.Hide then
        damageMeter:Hide()
      end
    end
  end

  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  frame:RegisterEvent("SCENARIO_UPDATE")
  frame:RegisterEvent("CHALLENGE_MODE_START")
  frame:SetScript("OnEvent", function()
    updateDamageMeterVisibility()
  end)
end

local function ensureAutoQuestDB()
  WhatevrOCDDB.autoQuestTurnIn = WhatevrOCDDB.autoQuestTurnIn or {}

  local db = WhatevrOCDDB.autoQuestTurnIn
  for key, value in pairs(defaults.autoQuestTurnIn) do
    if db[key] == nil then
      db[key] = value
    end
  end

  return db
end

local function isAutoQuestEnabled()
  return WhatevrOCDDB.autoQuestTurnIn.enabled == true
end

local function createAutoQuestToggle()
  local db = ensureAutoQuestDB()
  local frame = CreateFrame("Frame", "WhatevrOCD_AutoQuestTurnInFrame", UIParent)
  frame:SetSize(108, 30)
  frame:SetPoint(db.point, UIParent, db.relativePoint, db.x, db.y)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:SetFrameStrata("MEDIUM")

  local fadeWidth = 12
  local backgroundAlpha = 0.6

  local backgroundLeft = frame:CreateTexture(nil, "BACKGROUND")
  backgroundLeft:SetTexture("Interface/Buttons/WHITE8X8")
  backgroundLeft:SetPoint("TOPLEFT", frame, "TOPLEFT", -10, 0)
  backgroundLeft:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -10, 0)
  backgroundLeft:SetWidth(fadeWidth)
  backgroundLeft:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, backgroundAlpha))

  local backgroundRight = frame:CreateTexture(nil, "BACKGROUND")
  backgroundRight:SetTexture("Interface/Buttons/WHITE8X8")
  backgroundRight:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 10, 0)
  backgroundRight:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 10, 0)
  backgroundRight:SetWidth(fadeWidth)
  backgroundRight:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, backgroundAlpha), CreateColor(0, 0, 0, 0))

  local backgroundCenter = frame:CreateTexture(nil, "BACKGROUND")
  backgroundCenter:SetColorTexture(0, 0, 0, backgroundAlpha)
  backgroundCenter:SetPoint("TOPLEFT", backgroundLeft, "TOPRIGHT")
  backgroundCenter:SetPoint("BOTTOMRIGHT", backgroundRight, "BOTTOMLEFT")

  local check = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
  frame.CheckButton = check
  check:SetSize(26, 26)
  check:SetPoint("LEFT", 5, 0)
  check:SetChecked(db.enabled)
  check.Text:SetFontObject(GameFontNormal)
  check.Text:SetText("Auto Quest")
  check.Text:ClearAllPoints()
  check.Text:SetPoint("BOTTOMLEFT", check, "BOTTOMRIGHT", 0, 6)
  check.Text:SetTextColor(1, 0.82, 0)
  frame:SetWidth(5 + check:GetWidth() + check.Text:GetStringWidth() + 6)
  check:SetHitRectInsets(0, -check.Text:GetStringWidth() - 6, 0, 0)
  check:SetScript("OnClick", function(self)
    db.enabled = self:GetChecked() == true
  end)

  local editMode = false
  local function setEditMode(active)
    editMode = active == true
    frame:EnableMouse(editMode)
    if editMode then
      frame:RegisterForDrag("LeftButton")
    else
      frame:RegisterForDrag()
    end
    check:EnableMouse(not editMode)
  end

  frame:SetScript("OnDragStart", function(self)
    if editMode then
      self:StartMoving()
    end
  end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relativePoint, x, y = self:GetPoint(1)
    db.point = point
    db.relativePoint = relativePoint
    db.x = x
    db.y = y
  end)

  local editModeHooked = false
  local function hookEditMode()
    if editModeHooked or not EditModeManagerFrame then
      return
    end

    editModeHooked = true
    EditModeManagerFrame:HookScript("OnShow", function()
      setEditMode(true)
    end)
    EditModeManagerFrame:HookScript("OnHide", function()
      setEditMode(false)
    end)
    setEditMode(EditModeManagerFrame:IsShown())
  end

  hookEditMode()

  local editModeLoader = CreateFrame("Frame")
  editModeLoader:RegisterEvent("ADDON_LOADED")
  editModeLoader:SetScript("OnEvent", function(self, _, loadedAddon)
    if loadedAddon == "Blizzard_EditMode" then
      hookEditMode()
      self:UnregisterEvent("ADDON_LOADED")
    end
  end)
end

local function initAutoQuest()
  ensureAutoQuestDB()
  createAutoQuestToggle()

  local eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("GOSSIP_SHOW")
  eventFrame:RegisterEvent("QUEST_DETAIL")
  eventFrame:RegisterEvent("QUEST_PROGRESS")
  eventFrame:RegisterEvent("QUEST_COMPLETE")
  eventFrame:SetScript("OnEvent", function(_, event)
    if not isAutoQuestEnabled() then
      return
    end

    if event == "GOSSIP_SHOW" then
      if not C_GossipInfo then
        return
      end

      for _, questInfo in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
        if questInfo.isComplete then
          C_GossipInfo.SelectActiveQuest(questInfo.questID)
          return
        end
      end

      local availableQuests = C_GossipInfo.GetAvailableQuests() or {}
      if availableQuests[1] then
        C_GossipInfo.SelectAvailableQuest(availableQuests[1].questID)
      end
    elseif event == "QUEST_DETAIL" then
      AcceptQuest()
    elseif event == "QUEST_PROGRESS" then
      if IsQuestCompletable() then
        CompleteQuest()
      end
    elseif GetNumQuestChoices() <= 1 then
      GetQuestReward(1)
    end
  end)
end

local module = {
  id = "general",
  name = "General",
  defaultEnabled = true,
  showInModules = false,
}

function module:OnEnable()
  ensureDB()
  createSettingsPanel()
  if isFeatureEnabled("paragonReputation") and core and type(core.InitializeParagonReputation) == "function" then
    core:InitializeParagonReputation()
  end
  if isFeatureEnabled("stackTracker") and core and type(core.InitializeStackTracker) == "function" then
    core:InitializeStackTracker()
  end
  initRightClickModifier()
  initAuctionHouseFilterDefaults()
  initTotalSoldAuctionAmount()
  initUseFriendNotesAsNames()
  initMasqueSkins()
  registerDamageMeterSlashCommand()
  initHideDmgMeterWhenNotInInstance()
  initAutoQuest()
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
