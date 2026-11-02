-- Feature bundle. Sections keep independent local scopes and original load order.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrQualityOfLife.lua
-- Behavior adapted from Leatrix Plus 12.1.09 by Leatrix, with author permission.
local _, core = ...
local domains = assert(core.FeatureDomains)
local Read = core.SafeCallValues
local qol = { cvars = {} }
core.QualityOfLife = qol

-- Restore only values we still own; retain changes made by the player or another addon.
function qol:SetCVar(owner, name, value)
  local current = Read(GetCVar, name)
  if current == nil then return end
  value, current = tostring(value), tostring(current)
  local state = self.cvars[name]
  if state and state.owner ~= owner then return end
  if not state then state = { owner=owner, original=current }; self.cvars[name] = state end
  if current ~= value then
    local ok = core.SafeCall(SetCVar, name, value)
    if not ok then return end
  end
  state.applied = value
end

function qol:RestoreCVars(owner)
  for name, state in pairs(self.cvars) do
    if state.owner == owner then
      local current = Read(GetCVar, name)
      if current ~= nil and tostring(current) == state.applied then
        core.SafeCall(SetCVar, name, state.original)
      end
      self.cvars[name] = nil
    end
  end
end

domains:RegisterDomain("qualityOfLife", "qualityOfLife", {
  maxCameraZoom=true, weather=true, weatherDensity=3, tradingPost=true,
  combatSelfHighlight=true,
})
local events = CreateFrame("Frame")
local tradingToggle, tradingHooked
local function Enabled(key) return domains:IsEnabled("qualityOfLife", key) end
local function NotifySelfHighlight()
  core.SafeCall(_G.Settings and Settings.NotifyUpdate,"PROXY_SELF_HIGHLIGHT")
end
-- Combat-only circle and outline adapted from EnhanceQoL's UIInput settings.
local function ApplySelfHighlight(inCombat)
  if not Enabled("combatSelfHighlight") then
    qol:RestoreCVars("combatSelfHighlight")
    NotifySelfHighlight()
    return
  end
  if type(inCombat)~="boolean" then inCombat=Read(UnitAffectingCombat,"player")==true end
  local active=inCombat and "1" or "0"
  qol:SetCVar("combatSelfHighlight","findYourselfAnywhere",active)
  qol:SetCVar("combatSelfHighlight","findYourselfModeIcon","0")
  qol:SetCVar("combatSelfHighlight","findYourselfModeOutline",active)
  qol:SetCVar("combatSelfHighlight","findYourselfModeCircle",active)
  NotifySelfHighlight()
end
local function UpdateTradingPost()
  if not Enabled("tradingPost") or InCombatLockdown() then return end
  local frame = PerksProgramFrame
  local toggle = frame and frame.FooterFrame and frame.FooterFrame.ToggleAttackAnimation
  if not toggle then return end
  tradingToggle = toggle
  if not tradingHooked then
    hooksecurefunc(toggle, "SetChecked", function(self)
      if Enabled("tradingPost") and not InCombatLockdown() and self:GetChecked() then self:Click() end
    end)
    tradingHooked = true
  end
  if toggle:GetChecked() then toggle:Click() end
end
local function Apply(inCombat)
  ApplySelfHighlight(inCombat)
  if Enabled("maxCameraZoom") then qol:SetCVar("camera", "cameraDistanceMaxZoomFactor", 2.6)
  else qol:RestoreCVars("camera") end
  if Enabled("weather") then
    local value = tonumber(domains:Get("qualityOfLife", "weatherDensity")) or 3
    if value ~= value then value = 3 end
    value = math.max(0, math.min(3, math.floor(value)))
    qol:SetCVar("weather", "WeatherDensity", value)
    qol:SetCVar("weather", "RAIDweatherDensity", value)
  else qol:RestoreCVars("weather") end
  UpdateTradingPost()
  events:UnregisterAllEvents()
  if domains.active and (Enabled("maxCameraZoom") or Enabled("weather") or Enabled("tradingPost") or Enabled("combatSelfHighlight")) then
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("ADDON_LOADED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
  end
  if Enabled("combatSelfHighlight") then events:RegisterEvent("PLAYER_REGEN_DISABLED") end
end
events:SetScript("OnEvent", function(_, event, addon)
  core:RunProtected("qualityOfLife." .. event, "Quality of life settings", function()
    if event=="PLAYER_REGEN_DISABLED" then ApplySelfHighlight(true)
    elseif event=="PLAYER_REGEN_ENABLED" then Apply(false)
    elseif event ~= "ADDON_LOADED" or addon == "Blizzard_PerksProgram" then Apply() end
  end)
end)
domains:RegisterController("qualityOfLife", {
  Initialize=Apply, Apply=Apply,
  Disable=function()
    events:UnregisterAllEvents()
    qol:RestoreCVars("camera")
    qol:RestoreCVars("weather")
    qol:RestoreCVars("combatSelfHighlight")
    NotifySelfHighlight()
  end,
})
-- END FEATURE: WhatevrQualityOfLife.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAudio.lua
-- Sound selections adapted from Leatrix Plus and EnhanceQoL; rested-zone behavior from Leatrix Plus.
local _, core = ...
local domains, preset, qol = assert(core.FeatureDomains), assert(core.LeatrixPreset), assert(core.QualityOfLife)
local Read = core.SafeCallValues
local defaults = { gameSounds=true, mountSounds=true, restedEmotes=true, syncOutput=true }
for _, group in ipairs(preset.sounds) do
  defaults[group.key]=true
  if group.master then defaults[group.master]=true end
end
domains:RegisterDomain("audio", "audio", defaults)
local events = CreateFrame("Frame")
local muted, movieHooks = {}, setmetatable({}, {__mode="k"})
local outputPending = false
local function Enabled(key) return domains:IsEnabled("audio", key) end

local function UpdateMutes(clear)
  local wanted = {}
  for _, group in ipairs(preset.sounds) do
    if not clear and Enabled(group.master or (group.kind == "game" and "gameSounds" or "mountSounds")) and Enabled(group.key) then
      for _, id in ipairs(group.ids) do wanted[id] = true end
    end
  end
  for id in pairs(muted) do
    if not wanted[id] and core.SafeCall(UnmuteSoundFile, id) then muted[id] = nil end
  end
  for id in pairs(wanted) do
    if not muted[id] and core.SafeCall(MuteSoundFile, id) then muted[id] = true end
  end
end

-- Some mount/Soar sounds become available after the player's faction initializes.
local function ReapplyMountSounds()
  if not Enabled("mountSounds") then return end
  local seen = {}
  for _, group in ipairs(preset.sounds) do
    if group.kind == "mount" and Enabled(group.key) then
      for _, id in ipairs(group.ids) do
        if not seen[id] then
          seen[id] = true
          if core.SafeCall(MuteSoundFile, id) then muted[id] = true end
        end
      end
    end
  end
end

local function UpdateEmotes()
  local zone = Read(GetSubZoneText)
  local quiet = Enabled("restedEmotes") and (Read(IsResting) == true
    or (type(zone) == "string" and preset.emoteZones[zone])
    or Read(C_PetBattles and C_PetBattles.IsInBattle) == true)
  if quiet then qol:SetCVar("emotes", "Sound_EnableEmoteSounds", 0)
  else qol:RestoreCVars("emotes") end
end

local function MoviePlaying()
  return (CinematicFrame and Read(CinematicFrame.IsShown, CinematicFrame))
    or (MovieFrame and Read(MovieFrame.IsShown, MovieFrame))
end
local function SyncOutput(restart)
  if not Enabled("syncOutput") then outputPending=false; qol:RestoreCVars("audioOutput"); return end
  if MoviePlaying() then outputPending = outputPending or restart; return end
  qol:SetCVar("audioOutput", "Sound_OutputDriverIndex", 0)
  if restart or outputPending then
    outputPending = false
    core.SafeCall(Sound_GameSystem_RestartSoundSystem)
  end
end
local function HookMovies()
  for _, name in ipairs({"MovieFrame", "CinematicFrame"}) do
    local frame = _G[name]
    if frame and not movieHooks[frame] then
      frame:HookScript("OnHide", function()
        if Enabled("syncOutput") then SyncOutput(outputPending) end
      end)
      movieHooks[frame] = true
    end
  end
end
local function Apply()
  UpdateMutes()
  UpdateEmotes()
  SyncOutput(false)
  HookMovies()
  events:UnregisterAllEvents()
  if not domains.active then return end
  if Enabled("mountSounds") then events:RegisterUnitEvent("UNIT_FACTION", "player") end
  if Enabled("syncOutput") then
    for _, event in ipairs({"VOICE_CHAT_OUTPUT_DEVICES_UPDATED", "CINEMATIC_STOP", "ADDON_LOADED"}) do events:RegisterEvent(event) end
  end
  if Enabled("restedEmotes") then
    for _, event in ipairs({"PLAYER_UPDATE_RESTING", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PET_BATTLE_OPENING_START", "PET_BATTLE_CLOSE"}) do events:RegisterEvent(event) end
  end
  if Enabled("syncOutput") or Enabled("restedEmotes") then events:RegisterEvent("PLAYER_ENTERING_WORLD") end
end
events:SetScript("OnEvent", function(_, event, unit)
  core:RunProtected("audio." .. event, "Audio settings", function()
    if event == "UNIT_FACTION" then
      if unit == "player" then core:Defer("audio.mounts", 0.1, ReapplyMountSounds, "audio") end
    elseif event == "VOICE_CHAT_OUTPUT_DEVICES_UPDATED" then SyncOutput(true)
    elseif event == "CINEMATIC_STOP" then SyncOutput(outputPending)
    elseif event == "ADDON_LOADED" then HookMovies()
    else UpdateEmotes(); if event == "PLAYER_ENTERING_WORLD" then SyncOutput(false); HookMovies() end end
  end)
end)
domains:RegisterController("audio", {
  Initialize=Apply, Apply=Apply,
  Disable=function()
    events:UnregisterAllEvents()
    outputPending=false
    core:CancelDeferredOwner("audio")
    UpdateMutes(true)
    qol:RestoreCVars("emotes")
    qol:RestoreCVars("audioOutput")
  end,
})
-- END FEATURE: WhatevrAudio.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAppearance.lua
-- Selected transformation IDs and fishing exception adapted from Leatrix Plus by Leatrix.
local _, core = ...
local domains, preset = assert(core.FeatureDomains), assert(core.LeatrixPreset)
local Read, Field = core.SafeCallValues, core.SafeFieldValue
local defaults = { removeTransforms=true }
for _, group in ipairs(preset.transforms) do defaults[group.key] = true end
domains:RegisterDomain("appearance", "appearance", defaults)
local events = CreateFrame("Frame")
local wanted = {}
local fishingFinished = true
local function Enabled(key) return domains:IsEnabled("appearance", key) end
local function Scan()
  if not Enabled("removeTransforms") or InCombatLockdown() then return end
  if Read(C_Secrets and C_Secrets.ShouldAurasBeSecret) == true then return end
  local fishing = Read(UnitChannelInfo, "player") ~= nil
  local matches = {}
  for index = 1, 255 do
    local aura = Read(C_UnitAuras and C_UnitAuras.GetBuffDataByIndex, "player", index)
    if not aura then break end
    local spell = Field(aura, "spellId")
    if type(spell) == "number" and wanted[spell]
      and (spell ~= 394009 or (fishingFinished and not fishing)) then
      matches[#matches + 1] = index
    end
  end
  -- Cancel backwards: removing one buff can shift later aura indices.
  for index = #matches, 1, -1 do core.SafeCall(CancelUnitBuff, "player", matches[index]) end
end
local function QueueScan()
  core:Defer("appearance.scan", 0, Scan, "appearance")
end
local function Apply()
  wipe(wanted)
  events:UnregisterAllEvents()
  core:CancelDeferredOwner("appearance")
  if not Enabled("removeTransforms") then return end
  for _, group in ipairs(preset.transforms) do
    if Enabled(group.key) then for _, spell in ipairs(group.ids) do wanted[spell] = true end end
  end
  if not next(wanted) then return end
  events:RegisterUnitEvent("UNIT_AURA", "player")
  events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
  events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
  events:RegisterEvent("PLAYER_REGEN_ENABLED")
  events:RegisterEvent("PLAYER_ENTERING_WORLD")
  QueueScan()
end
events:SetScript("OnEvent", function(_, event, unit, _, spell)
  core:RunProtected("appearance." .. event, "Appearance settings", function()
    if event == "UNIT_AURA" and unit ~= "player" then return end
    if event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
      if issecretvalue and issecretvalue(spell) then return end
      if unit ~= "player" or spell ~= 131476 then return end
      fishingFinished = event == "UNIT_SPELLCAST_CHANNEL_STOP"
    end
    QueueScan()
  end)
end)
domains:RegisterController("appearance", {
  Initialize=Apply, Apply=Apply,
  Disable=function() events:UnregisterAllEvents(); core:CancelDeferredOwner("appearance"); wipe(wanted); fishingFinished=true end,
})
-- END FEATURE: WhatevrAppearance.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrDressingRoom.lua
-- Dressing-room item buttons and model controls adapted from Leatrix Plus by Leatrix.
local _, core = ...
local domains = assert(core.FeatureDomains)
local Read, Field = core.SafeCallValues, core.SafeFieldValue
domains:RegisterDomain("dressingRoom", "dressingRoom", { enabled=true, itemButtons=true, zoomSpeed=3 })
local events = CreateFrame("Frame")
local scenes, controls, buttons = {}, {}, {}
local hookedDressUp
local slots = {"HeadSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "ShirtSlot", "TabardSlot", "WristSlot", "HandsSlot", "WaistSlot", "LegsSlot", "FeetSlot", "MainHandSlot", "SecondaryHandSlot"}
local function Enabled() return domains:IsEnabled("dressingRoom", "enabled") end
local function Actor()
  local scene = DressUpFrame and DressUpFrame.ModelScene
  return scene and Read(scene.GetPlayerActor, scene)
end
local function RefreshButtons()
  local actor = Actor()
  for _, button in ipairs(buttons) do
    button.itemLink = nil
    local transmog = actor and Read(actor.GetItemTransmogInfo, actor, button.slotID)
    local appearance = Field(transmog, "appearanceID")
    local info = appearance and Read(C_TransmogCollection and C_TransmogCollection.GetAppearanceSourceInfo, appearance)
    button.itemLink = Field(info, "itemLink")
    if appearance and Read(C_TransmogCollection and C_TransmogCollection.IsAppearanceHiddenVisual, appearance) == true then
      button.icon:SetAtlas("transmog-icon-hidden")
    else button.icon:SetTexture(Field(info, "icon") or button.slotTexture) end
    button:SetShown(Enabled() and domains:Get("dressingRoom", "itemButtons") == true)
  end
end
local function CreateButtons()
  local frame = DressUpFrame
  if not frame or not frame.ModelScene or not C_PaperDollInfo then return end
  if #buttons == 0 then
    for index, slot in ipairs(slots) do
      local slotID, texture = Read(C_PaperDollInfo.GetInventorySlotInfo, slot)
      if slotID then
        local button = CreateFrame("Button", nil, DressUpFrameResetButton or frame)
        button.slotID, button.slotTexture = slotID, texture
        button:SetSize(35, 35)
        local left = index <= 7
        button:SetPoint(left and "TOPLEFT" or "TOPRIGHT", frame, left and "TOPLEFT" or "TOPRIGHT", left and 10 or -12, -70 - 40 * (left and (index-1) or (index-8)))
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetAllPoints()
        button:SetHighlightAtlas("UI-HUD-ActionBar-IconFrame-Mouseover")
        button:RegisterForClicks("LeftButtonUp")
        button:SetScript("OnClick", function(self)
          if not Enabled() or not domains:Get("dressingRoom", "itemButtons") then return end
          local actor = Actor()
          if actor then core.SafeCall(actor.UndressSlot, actor, self.slotID); core.SafeCall(actor.SetSheathed, actor, true) end
          RefreshButtons()
        end)
        button:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          if self.itemLink then GameTooltip:SetHyperlink(self.itemLink)
          else GameTooltip:SetText(_G[slot:upper()] or slot) end
          GameTooltip:AddLine("Click to remove this item from the preview.", 0.8, 0.8, 0.8)
          GameTooltip:Show()
        end)
        button:SetScript("OnLeave", GameTooltip_Hide)
        buttons[#buttons + 1] = button
      end
    end
  end
  if not hookedDressUp then
    frame:HookScript("OnShow", function() if Enabled() then RefreshButtons() end end)
    local dropdown = frame.CustomSetDropdown
    if dropdown and type(dropdown.UpdateSaveButton) == "function" then
      hooksecurefunc(dropdown, "UpdateSaveButton", function() if Enabled() then RefreshButtons() end end)
    end
    hookedDressUp = true
  end
  RefreshButtons()
end
local function InstallScene(scene)
  if not scene or not scene.GetScript or not scene.SetScript then return end
  if not scenes[scene] then
    local state = { original=scene:GetScript("OnMouseWheel") }
    state.wrapper = function(self, delta, ...)
      local speed = Enabled() and domains:Get("dressingRoom", "zoomSpeed") or 1
      if type(speed) ~= "number" or speed ~= speed then speed=3 end
      speed = math.max(1, math.min(10, math.floor(speed)))
      for _ = 1, speed do
        if state.original then state.original(self, delta, ...)
        elseif self.activeCamera then core.SafeCall(self.activeCamera.OnMouseWheel, self.activeCamera, delta) end
      end
    end
    scenes[scene] = state
    scene:SetScript("OnMouseWheel", state.wrapper)
  end
  local control = scene.ControlFrame
  if control and not controls[control] then
    local state = { shown=control:IsShown(), active=true }
    controls[control] = state
    control:HookScript("OnShow", function(self)
      if Enabled() and state.active then state.shown=true; self:Hide() end
    end)
    control:Hide()
  end
end
local function Restore()
  for scene, state in pairs(scenes) do
    if scene:GetScript("OnMouseWheel") == state.wrapper then scene:SetScript("OnMouseWheel", state.original) end
    scenes[scene] = nil
  end
  for control, state in pairs(controls) do
    if state.active then
      state.active=false
      if state.shown then control:Show() end
    end
  end
  for _, button in ipairs(buttons) do button:Hide() end
end
local function Apply()
  events:UnregisterAllEvents()
  if not Enabled() then Restore(); return end
  -- Existing control hooks are reused, and their callbacks check the current setting.
  for control, state in pairs(controls) do
    if not state.active then state.shown=control:IsShown(); state.active=true end
    control:Hide()
  end
  InstallScene(CharacterModelScene)
  InstallScene(DressUpFrame and DressUpFrame.ModelScene)
  InstallScene(MountJournal and MountJournal.MountDisplay and MountJournal.MountDisplay.ModelScene)
  InstallScene(PetJournalPetCard and PetJournalPetCard.modelScene)
  InstallScene(TransmogFrame and TransmogFrame.CharacterPreview and TransmogFrame.CharacterPreview.ModelScene)
  CreateButtons()
  events:RegisterEvent("ADDON_LOADED")
end
events:SetScript("OnEvent", function()
  core:RunProtected("dressingRoom.load", "Dressing room integration", Apply)
end)
domains:RegisterController("dressingRoom", {
  Initialize=Apply, Apply=Apply,
  Disable=function() events:UnregisterAllEvents(); Restore() end,
})
-- END FEATURE: WhatevrDressingRoom.lua
  end
  InitializeFeature(...)
end
