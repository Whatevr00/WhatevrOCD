-- Determine Dungeon Journal loot-spec eligibility using the technique adapted
-- from EnhanceQoL's DungeonJournalLootSpec.
local _, core = ...
local domains = assert(core.FeatureDomains)
local Read, Field = core.SafeCallValues, core.SafeFieldValue
domains:RegisterDomain("journalLootSpecs", "journalLootSpecs", {enabled=true})
local events = CreateFrame("Frame")
local textures = setmetatable({}, {__mode="k"})
local scanning, hookedJournal, hookedLoot, scrollBox, callbacks
local cache, specs, context
local selection, received = nil, {}
local function Enabled() return domains:IsEnabled("journalLootSpecs","enabled") end
local function Visible() return Enabled() and Read(function() return EncounterJournal and EncounterJournal:IsShown() end)==true end
local function ClearButton(button)
  for _,texture in ipairs(textures[button] or {}) do texture:Hide() end
end
local function Clear() for button in pairs(textures) do ClearButton(button) end end
local function BuildSpecs()
  local result={}
  for index=1,Read(GetNumClasses) or 0 do
    local class=Read(C_CreatureInfo and C_CreatureInfo.GetClassInfo,index)
    local classID=class and Field(class,"classID")
    if classID then
      local count=Read(C_SpecializationInfo and C_SpecializationInfo.GetNumSpecializationsForClassID,classID) or 0
      for slot=1,count do
        local id,name,_,icon,role=Read(GetSpecializationInfoForClassID,classID,slot)
        if id then result[#result+1]={id=id,name=name,icon=icon,role=role,classID=classID,classFile=Field(class,"classFile")} end
      end
    end
  end
  return result
end

local function Scan(journal, signature)
  if not EJ_GetLootFilter or not EJ_SetLootFilter or not EJ_SelectInstance or not EJ_GetNumLoot then return end
  local classID,specID=Read(EJ_GetLootFilter)
  if classID==nil or specID==nil then return end
  specs=specs or BuildSpecs()
  if #specs==0 then return end
  local instanceID,encounterID=journal.instanceID,journal.encounterID
  local result={}
  scanning=true
  local ok,reason=pcall(function()
    EJ_SelectInstance(instanceID)
    for _,spec in ipairs(specs) do
      EJ_SetLootFilter(spec.classID,spec.id)
      for index=1,EJ_GetNumLoot() or 0 do
        local loot=Read(C_EncounterJournal and C_EncounterJournal.GetLootInfoByIndex,index)
        local itemID=loot and Field(loot,"itemID")
        if itemID then
          result[itemID]=result[itemID] or {}
          result[itemID][spec.id]=true
        end
      end
    end
  end)
  -- Restore both journal selection and loot filter after every scan, including failures.
  local encounterOK=true
  if encounterID then encounterOK=core.SafeCall(EJ_SelectEncounter,encounterID) end
  local filterOK=core.SafeCall(EJ_SetLootFilter,classID,specID)
  scanning=false
  if not ok then error(reason,0) end
  if not encounterOK or not filterOK then error("Could not restore Dungeon Journal loot selection",0) end
  cache,context=result,signature
end

local function Icons(itemID)
  local eligible=cache and cache[itemID]
  if not eligible then return {} end
  local _,_,playerClass=Read(UnitClass,"player")
  local all,counts,totals=true,{},{}
  for _,spec in ipairs(specs) do
    totals[spec.classID]=(totals[spec.classID] or 0)+1
    if eligible[spec.id] then counts[spec.classID]=(counts[spec.classID] or 0)+1 else all=false end
  end
  if all then return {{icon=922035}} end
  local icons,classes={},{}
  for _,spec in ipairs(specs) do
    if eligible[spec.id] and spec.classID==playerClass then
      if counts[spec.classID]==totals[spec.classID] and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[spec.classFile] then
        if not classes[spec.classID] then
          classes[spec.classID]=true
          icons[#icons+1]={icon="Interface\\TargetingFrame\\UI-Classes-Circles",coords=CLASS_ICON_TCOORDS[spec.classFile]}
        end
      else icons[#icons+1]={icon=spec.icon} end
    end
  end
  return icons
end
local function Paint(button)
  ClearButton(button)
  local itemID=Field(button,"itemID")
  if not itemID or Read(button.IsVisible,button)~=true then return end
  local icons=Icons(itemID)
  local size=20 -- Draw at 125% of the native 16-pixel size.
  textures[button]=textures[button] or {}
  for index,info in ipairs(icons) do
    local texture=textures[button][index]
    if not texture then texture=button:CreateTexture(nil,"OVERLAY",nil,7); textures[button][index]=texture end
    texture:SetTexture(info.icon)
    texture:SetTexCoord(unpack(info.coords or {0,1,0,1}))
    texture:SetSize(size,size)
    texture:ClearAllPoints()
    texture:SetPoint("TOPRIGHT",button,"TOPRIGHT",-(index-1)*(size-1),-4)
    texture:Show()
  end
end
local Queue
local function Detach()
  if scrollBox and callbacks then
    for event,callback in pairs(callbacks) do core.SafeMethod(scrollBox,"UnregisterCallback",event,callback) end
  end
  scrollBox,callbacks=nil,nil
end
local function Refresh()
  if not Visible() or scanning then return end
  local journal=EncounterJournal
  if not journal.instanceID then Clear(); return end
  local signature=tostring(journal.instanceID)..":"..tostring(journal.encounterID)..":"..tostring(Read(EJ_GetDifficulty))
  if selection~=signature then selection=signature; received={} end
  if context~=signature then Clear(); Scan(journal,signature) end
  if not cache or context~=signature then Clear(); return end
  local container=journal.encounter and journal.encounter.info and journal.encounter.info.LootContainer
  local box=container and container.ScrollBox
  if not box then return end
  if box~=scrollBox then
    Detach(); Clear(); scrollBox=box
    local enum=ScrollBoxListMixin and ScrollBoxListMixin.Event
    if enum then
      callbacks={
        [enum.OnAcquiredFrame]=function() Queue() end,
        [enum.OnReleasedFrame]=function(_,button) if button then ClearButton(button) end end,
        [enum.OnDataRangeChanged]=function() Queue() end,
      }
      for event,callback in pairs(callbacks) do core.SafeMethod(box,"RegisterCallback",event,callback) end
    end
  end
  local buttons=Read(box.GetFrames,box)
  if type(buttons)=="table" then for _,button in ipairs(buttons) do Paint(button) end end
end
Queue=function()
  if not scanning and Visible() then
    core:Defer("journalLootSpecs.refresh",0,function()
      core:RunProtected("journalLootSpecs.refresh","Dungeon Journal loot icons",Refresh)
    end,"journalLootSpecs")
  end
end
local function InstallHooks()
  local journal=_G.EncounterJournal
  if journal and journal~=hookedJournal then
    hookedJournal=journal
    core.SafeMethod(journal,"HookScript","OnShow",Queue)
    core.SafeMethod(journal,"HookScript","OnHide",function() core:CancelDeferredOwner("journalLootSpecs"); Clear() end)
  end
  if not hookedLoot and type(EncounterJournal_LootUpdate)=="function" then
    hookedLoot=pcall(hooksecurefunc,"EncounterJournal_LootUpdate",Queue)
  end
end
local function Disable()
  events:UnregisterAllEvents(); core:CancelDeferredOwner("journalLootSpecs")
  Detach(); Clear(); cache,context,specs,selection=nil,nil,nil,nil; received={}
end
local function Apply()
  if not Enabled() then Disable(); return end
  events:RegisterEvent("ADDON_LOADED")
  events:RegisterEvent("EJ_LOOT_DATA_RECIEVED")
  events:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
  InstallHooks(); Queue()
end
events:SetScript("OnEvent",function(_,event,argument)
  if not Enabled() then return end
  if event=="ADDON_LOADED" then
    if argument=="Blizzard_EncounterJournal" then InstallHooks(); Queue() end
  elseif event=="EJ_LOOT_DATA_RECIEVED" then
    -- Coalesce repeated filter notifications and refresh missing metadata once
    -- per item and journal selection.
    if scanning then return end
    local itemID=type(argument)=="number" and argument or "unknown"
    if not received[itemID] then received[itemID]=true; context=nil; Queue() end
  elseif argument=="player" or argument==nil then Queue() end
end)
domains:RegisterController("journalLootSpecs",{Initialize=Apply,Apply=Apply,Disable=Disable})
