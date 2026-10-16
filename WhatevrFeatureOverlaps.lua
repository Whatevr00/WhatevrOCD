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
  local db=root=="EnhanceQoL" and Profile() or root=="EnhanceQoLPrivate" and _G.EnhanceQoLDBPrivate
    or root=="Leatrix" and _G.LeaPlusDB or root=="Plumber" and _G.PlumberDB
  if type(db)~="table" then return nil end
  if root=="EnhanceQoL" and key=="showMissingEnchantOverlayOnCharframe" then
    -- The overlay style defaults on, but does nothing unless character-frame
    -- enchant display is enabled. Inspect-frame options do not affect our panel.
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
  return nil -- An absent saved value can mean a source addon's default.
end
local function Active()
  return core.InventoryManager and core.InventoryManager:IsEnabled()
end
local definitions={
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
  page:SetScript("OnShow",function(self) self:RegisterEvent("ADDON_LOADED") end)
  page:SetScript("OnHide",function(self) self:UnregisterAllEvents() end)
  page:SetScript("OnEvent",function() manager:RefreshSelected() end)
  return page
end
core.InventoryManager:RegisterPage("overlaps",70,CreatePage,"Overlaps")
