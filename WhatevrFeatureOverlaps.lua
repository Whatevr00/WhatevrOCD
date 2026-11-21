-- Detect supported addon overlaps and provide settings links for resolving them.
local _,core=...
local Overlaps={}
core.FeatureOverlaps=Overlaps
local Read=core.SafeCallValues
local function Profile()
  local db=_G.EnhanceQoLDB
  if type(db)~="table" or type(db.profiles)~="table" then return nil end
  local guid=Read(UnitGUID,"player")
  local name=type(db.profileKeys)=="table" and guid and db.profileKeys[guid] or db.profileGlobal
  if name and type(db.profiles[name])=="table" then return db.profiles[name] end
  local only
  for _,profile in pairs(db.profiles) do if only then return nil end; only=profile end
  return only
end
local function Domain(domain,key)
  return core.FeatureDomains and core.FeatureDomains:IsEnabled(domain,key)==true or false
end
local function Setting(root,key)
  -- Check the individual CanIMogIt equipment-tooltip options; there is no master toggle.
  if root=="CanIMogIt" and key=="equipmentTooltips" then return true end
  local db=root=="EnhanceQoL" and Profile() or root=="EnhanceQoLPrivate" and _G.EnhanceQoLDBPrivate
    or root=="Leatrix" and _G.LeaPlusDB or root=="Plumber" and _G.PlumberDB
  if type(db)~="table" then return nil end
  if root=="EnhanceQoL" and key=="showMissingEnchantOverlayOnCharframe" then
    -- Report an overlay overlap only when character-frame enchant display is
    -- active; inspect-frame preferences do not control this panel.
    local display=db.charDisplayOptions
    local enchants=type(display)=="table" and display.enchants==true
      or display==nil and db.showEnchantOnCharframe==true
    if not enchants then return false end
    local mode=db.charEnchantDisplayMode
    if mode=="FULL_ICON" or mode=="BADGE_ICON" or mode=="WARNING_ICON" or mode=="APPLIED_ICON" then return true end
    return db.showMissingEnchantOverlayOnCharframe~=false
  end
  local value=db[key]
  if value==true or value=="On" then return true end
  if value==false or value=="Off" then return false end
  return nil -- Resolve missing values through the source addon's default.
end
local function Active()
  return core.InventoryManager and core.InventoryManager:IsEnabled()
end
local definitions={
  {"Appearance collection tooltips","CanIMogIt","CanIMogIt","equipmentTooltips","Disable Can I Mog It? and reload to use WhatevrOCD's collection tooltips",function()
    return core.CollectionStatus and core.CollectionStatus:IsActive()==true
  end},
  {"Healer mana display","EnhanceQoL","EnhanceQoL","groupToolsHealerManaEnabled","Group Tools > Healer Mana",function() return Domain("healerMana","enabled") end},
  {"Pull countdown command","EnhanceQoL","EnhanceQoL","enablePullTimerSlashCommand","System > Pull timer slash command",function() return Domain("shortcuts","pullTimer") end},
  {"Combat self-highlight","EnhanceQoL","EnhanceQoL","combatSelfHighlight","UI & Input > Combat self-highlight",function() return Domain("qualityOfLife","combatSelfHighlight") end},
  {"Low-durability warning","EnhanceQoL","EnhanceQoL","durabilityWarningEnabled","Items > Durability warning",function() return Domain("durabilityWarning","enabled") end},
  {"Tooltip guild colors","EnhanceQoLTooltip","EnhanceQoL","TooltipColorGuildName","Tooltips > Unit > Guild color",function() return Domain("tooltipDetails","guildColor") end},
  {"Tooltip target of target","EnhanceQoLTooltip","EnhanceQoL","TooltipUnitShowTargetOfTarget","Tooltips > Unit > Target of target",function() return Domain("tooltipDetails","target") end},
  {"Tooltip item level","EnhanceQoLTooltip","EnhanceQoL","TooltipUnitShowItemLevel","Tooltips > Unit > Item level",function() return Domain("tooltipDetails","itemLevel") end},
  {"Tooltip Mythic+ rating","EnhanceQoLTooltip","EnhanceQoL","TooltipShowMythicScore","Tooltips > Unit > Mythic+ score",function() return Domain("tooltipDetails","mythic") end},
  {"Tooltip realm information","EnhanceQoLTooltip","EnhanceQoL","TooltipShowRealmInfo","Tooltips > Unit > Realm information",function() return Domain("tooltipDetails","realm") end},
  {"Unit tooltip class colors","EnhanceQoLTooltip","EnhanceQoL","TooltipShowClassColor","Tooltips > Unit > Show class colors",function() return Domain("unitTooltips","classColors") end},
  {"Unit tooltip health-bar hiding","EnhanceQoLTooltip","EnhanceQoL","TooltipUnitHideHealthBar","Tooltips > Unit > Hide health bar",function() return Domain("unitTooltips","hideHealthBar") end},
  {"Unit tooltip PvP text hiding","EnhanceQoLTooltip","EnhanceQoL","TooltipHidePVP","Tooltips > Unit > Hide PvP line",function() return Domain("unitTooltips","hidePVP") end},
  {"Unit tooltip faction hiding","EnhanceQoLTooltip","EnhanceQoL","TooltipHideFaction","Tooltips > Unit > Hide faction line",function() return Domain("unitTooltips","hideFaction") end},
  {"Loot trade-timer removal confirmation","EnhanceQoL","EnhanceQoL","confirmTimerRemovalTrade","UI & Input > Confirm trade-timer removal",function() return Domain("automation","autoConfirmTradeTimerRemoval") end},
  {"Expensive vendor purchase confirmation","EnhanceQoL","EnhanceQoL","confirmHighCostItem","UI & Input > Confirm high-cost item purchases",function() return Domain("automation","autoConfirmHighCostPurchases") end},
  {"Automatic keystone insertion","EnhanceQoLDungeonRaid","EnhanceQoL","autoInsertKeystone","Dungeon/Raid > Keystone Helper > Auto insert keystone",function() return Domain("automation","autoInsertKeystone") end},
  {"Dungeon Journal loot-spec icons","EnhanceQoL","EnhanceQoL","dungeonJournalLootSpecIcons","Loot > Dungeon Journal loot-spec icons",function() return Domain("journalLootSpecs","enabled") end},
  {"Known vendor collectible markers","EnhanceQoL","EnhanceQoL","markKnownOnMerchant","Vendor > Mark known collectibles",function() return Domain("vendorMarkers","knownCollectibles") end},
  {"Collected vendor pet markers","EnhanceQoL","EnhanceQoL","markCollectedPetsOnMerchant","Vendor > Mark collected pets",function() return Domain("vendorMarkers","collectedPets") end},
  {"Auction House current-expansion filter","EnhanceQoL","EnhanceQoL","alwaysUserCurExpAuctionHouse","Map & Navigation > Current expansion Auction House filter",function() return Domain("blizzardUI","currentExpansionAuctionHouse") end},
  {"Crafting Orders current-expansion filter","EnhanceQoL","EnhanceQoL","alwaysUserCurExpCraftingOrders","Map & Navigation > Current expansion Crafting Orders filter",function() return Domain("blizzardUI","currentExpansionCraftingOrders") end},
  {"Easy item destroy","EnhanceQoL","EnhanceQoL","deleteItemFillDialog","UI & Input > Fill item deletion dialog",function() return Domain("automation","fillDeleteConfirmation") end},
  {"Easy item destroy","Leatrix_Plus","Leatrix","EasyItemDestroy","System > Easy item destroy",function() return Domain("automation","fillDeleteConfirmation") end},
  {"Event toast hiding","EnhanceQoL","EnhanceQoL","hideEventToasts","UI & Input > Hide Event Toasts",function() return Domain("blizzardUI","hideEventToasts") end},
  {"Boss victory/loot banner hiding","EnhanceQoL","EnhanceQoL","autoHideBossBanner","Loot > Hide boss banner",function() return Domain("blizzardUI","hideBossBanner") end},
  {"Audio output sync","Leatrix_Plus","Leatrix","KeepAudioSynced","Audio > Keep Audio Synced",function() return Domain("audio","syncOutput") end},
  {"Audio output sync","EnhanceQoL","EnhanceQoL","keepAudioSynced","Audio > Keep audio synced",function() return Domain("audio","syncOutput") end},
  {"Queue countdowns","Leatrix_Plus","Leatrix","ShowReadyTimer","System > Show Ready Timer",function() return Domain("combatIndicators","queueEntryCountdown") end},
  {"Dressing room","Leatrix_Plus","Leatrix","EnhanceDressup","Frames > Enhance Dressup",function() return Domain("dressingRoom","enabled") end},
  {"Camera zoom","Leatrix_Plus","Leatrix","MaxCameraZoom","System > Max Camera Zoom",function() return Domain("qualityOfLife","maxCameraZoom") end},
  {"Weather density","Leatrix_Plus","Leatrix","SetWeatherDensity","System > Set Weather Density",function() return Domain("qualityOfLife","weather") end},
  {"Game sound muting","Leatrix_Plus","Leatrix","MuteGameSounds","System > Mute Game Sounds",function() return Domain("audio","gameSounds") end},
  {"Mount sound muting","Leatrix_Plus","Leatrix","MuteMountSounds","System > Mute Mount Sounds",function() return Domain("audio","mountSounds") end},
  {"Instance difficulty label","EnhanceQoL","EnhanceQoL","showInstanceDifficulty","Dungeon/Raid > Show instance difficulty",function() return false end},
  {"Instance difficulty label","Plumber","Plumber","InstanceDifficulty","Modules > Instance Difficulty",function() return false end},
  {"Automatic repair","EnhanceQoL","EnhanceQoL","autoRepair","Vendor > Automatically repair",function() return Active() and core.AutoJunkLoot:GetSetting("autoRepair")==true end},
  {"Warband gold balancing","EnhanceQoL","EnhanceQoLPrivate","autoWarbandGold","Vendor > Bank > Automatic Warband gold",function()
    if not Active() or not core.Gold then return false end
    local account,character=core.Gold:GetSettings(); return account.enabled and not character.excluded
  end},
  {"Missing enchant overlay","EnhanceQoL","EnhanceQoL","showMissingEnchantOverlayOnCharframe","Gear > Show on Character Frame > Enchants; Enchant display",function()
    return core.CharacterSheet and core.CharacterSheet.Controller and core.CharacterSheet.Controller.active
      and core.CharacterSheet.db and core.CharacterSheet.db.equipmentWarnings~=false
  end},
}
function Overlaps:GetRows()
  local rows,owners={},{}
  for _,definition in ipairs(definitions) do
    local loaded=Read(C_AddOns and C_AddOns.IsAddOnLoaded,definition[2])==true
    local installed=loaded or Read(C_AddOns and C_AddOns.GetAddOnInfo,definition[2])~=nil
    if installed then
      local source=Setting(definition[3],definition[4])
      local own=definition[6]()==true
      local row={feature=definition[1],addon=definition[2],key=definition[4],path=definition[5],source=source,loaded=loaded,own=own}
      rows[#rows+1]=row
      owners[row.feature]=owners[row.feature] or {}
      if own then owners[row.feature].WhatevrOCD=true end
      if loaded and source==true then owners[row.feature][row.addon]=true end
    end
  end
  local conflicts={}
  for _,row in ipairs(rows) do
    local count=0; for _ in pairs(owners[row.feature]) do count=count+1 end
    if count>1 and row.loaded and row.source==true then
      row.conflict=true
      conflicts[#conflicts+1]=row
    end
  end
  return conflicts
end
local function CreatePage(parent)
  local manager=core.InventoryManager
  local page=manager:CreateTextPage(parent,"Feature Overlaps","Only enabled conflicts are listed. Choose one owner in the listed addon's settings.")
  manager:CreateButton(page,"Refresh detection",0,-60,160,function() page:Refresh() end)
  function page:Refresh()
    local rows=Overlaps:GetRows()
    local lines={"Only loaded addons with an explicitly enabled feature and multiple active owners are shown. Settings are read-only."}
    for index,row in ipairs(rows) do
      lines[#lines+1]=("%d. |cffffcc00OVERLAP: |r%s\n%s: on (loaded); WhatevrOCD: %s\nSource setting: %s [%s]\n%s")
        :format(index,row.feature,row.addon,
          row.own and "on" or "off / no equivalent",row.path,row.key,
          row.own and "To keep WhatevrOCD as owner, turn off this source feature and reload." or "Keep one source owner enabled for this feature.")
    end
    if #rows==0 then lines[#lines+1]="No enabled feature conflicts detected." end
    self:SetLines(lines)
  end
  page:SetScript("OnShow",function(self) self:RegisterEvent("ADDON_LOADED"); self:Refresh() end)
  page:SetScript("OnHide",function(self) self:UnregisterAllEvents() end)
  page:SetScript("OnEvent",function(self) self:Refresh() end)
  return page
end
local settingsCategory, popup
function Overlaps:RegisterSettings()
  if settingsCategory then return true end
  local api, panel = core.SettingsAPI, core.SettingsPanel
  local root = core.GetRootCategory and core:GetRootCategory()
  if not root or not api or not panel or not panel.GetLayout or not api.CreateElementInitializer then return false end
  local category = api.RegisterVerticalLayoutSubcategory(root, "Feature Overlaps")
  local initializer = api.CreateElementInitializer("WhatevrOCD_SettingsSummaryTemplate", {})
  function initializer:GetExtent() return 470 end
  function initializer:InitFrame(frame)
    if not frame.overlapsPage then
      frame.overlapsPage = CreatePage(frame)
      frame.overlapsPage:SetPoint("TOPLEFT", 8, -8)
      frame.overlapsPage:SetPoint("BOTTOMRIGHT", -8, 8)
    end
    frame.overlapsPage:Refresh()
  end
  panel:GetLayout(category):AddInitializer(initializer)
  api.RegisterAddOnCategory(category)
  settingsCategory = category
  return true
end

function Overlaps:ShowPopup()
  if not popup then
    popup = CreateFrame("Frame", "WhatevrOCD_FeatureOverlaps", UIParent, "ButtonFrameTemplate")
    popup:Hide(); popup:SetSize(720, 520); popup:SetPoint("CENTER")
    popup:SetToplevel(true); popup:SetClampedToScreen(true)
    popup:SetMovable(true); popup:EnableMouse(true); popup:RegisterForDrag("LeftButton")
    popup:SetTitle("Feature Overlaps")
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(popup) end
    if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(popup) end
    if popup.Inset then popup.Inset:Hide() end
    popup:SetScript("OnDragStart", function(self) self:StartMoving() end)
    popup:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    popup.CloseButton:SetScript("OnClick", function() popup:Hide() end)
    popup.page = CreatePage(popup)
    popup.page:SetPoint("TOPLEFT", 24, -52); popup.page:SetPoint("BOTTOMRIGHT", -24, 22)
    UISpecialFrames[#UISpecialFrames+1] = popup:GetName()
  end
  popup:Show(); popup.page:Refresh(); popup:Raise()
end

function Overlaps:OpenSettings()
  if self:RegisterSettings() then core.SettingsAPI.OpenToCategory(settingsCategory:GetID())
  else self:ShowPopup() end
end

local function CheckLogin()
  core:Defer("featureOverlaps.login", 2, function()
    if #Overlaps:GetRows() > 0 then Overlaps:ShowPopup() end
  end, "featureOverlaps")
end
local loginEvents = CreateFrame("Frame")
loginEvents:RegisterEvent("PLAYER_LOGIN")
loginEvents:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_LOGIN")
  CheckLogin()
end)
if Read(IsLoggedIn) == true then
  loginEvents:UnregisterEvent("PLAYER_LOGIN")
  CheckLogin()
end
core:TryOptionalRegistration("settings.featureOverlaps", function() return Overlaps:RegisterSettings() end, 30)
core:RegisterSlashSubcommand("overlaps", function() Overlaps:OpenSettings() end)
