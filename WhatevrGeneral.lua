local addonName, core = ...

local defaults = {
  features = {
    rightClickModifier = true,
    totalSoldAuctionAmount = true,
    useFriendNotesAsNames = false,
    hideDmgMeterWhenNotInInstance = false,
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
  totalSoldAuctionAmount = "Total Sold Auction Amount",
  useFriendNotesAsNames = "Use Friend Notes as Names",
  hideDmgMeterWhenNotInInstance = "Hide Dmg Meter when not in instance",
}

local featureOrder = {
  "rightClickModifier",
  "totalSoldAuctionAmount",
  "useFriendNotesAsNames",
  "hideDmgMeterWhenNotInInstance",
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

    local ahCategory = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Auction House Default Filters")
    addHeader(ahCategory, "Auction House Default Filters")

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

local function initHideDmgMeterWhenNotInInstance()
  if not isFeatureEnabled("hideDmgMeterWhenNotInInstance") then
    return
  end

  local frame = CreateFrame("Frame")

  local function getDamageMeter()
    return _G.DamageMeter
  end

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

  SLASH_WHATEVROCDDMGMETER1 = "/dmgmeter"
  SLASH_WHATEVROCDDMGMETER2 = "/dmgtoggle"
  SlashCmdList.WHATEVROCDDMGMETER = function()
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
  end

  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  frame:RegisterEvent("SCENARIO_UPDATE")
  frame:RegisterEvent("CHALLENGE_MODE_START")
  frame:SetScript("OnEvent", function()
    updateDamageMeterVisibility()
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
  initRightClickModifier()
  initAuctionHouseFilterDefaults()
  initTotalSoldAuctionAmount()
  initUseFriendNotesAsNames()
  initMasqueSkins()
  initHideDmgMeterWhenNotInInstance()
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
