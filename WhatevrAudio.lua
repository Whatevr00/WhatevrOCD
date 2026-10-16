-- Sound selections and rested-zone behavior adapted from Leatrix Plus by Leatrix.
local _, core = ...
local domains, preset, qol = assert(core.FeatureDomains), assert(core.LeatrixPreset), assert(core.QualityOfLife)
local Read = core.SafeCallValues
local defaults = { gameSounds=true, mountSounds=true, restedEmotes=true, syncOutput=true }
for _, group in ipairs(preset.sounds) do defaults[group.key] = true end
domains:RegisterDomain("audio", "audio", defaults)
local events = CreateFrame("Frame")
local muted, movieHooks = {}, setmetatable({}, {__mode="k"})
local outputPending = false
local function Enabled(key) return domains:IsEnabled("audio", key) end

local function UpdateMutes(clear)
  local wanted = {}
  for _, group in ipairs(preset.sounds) do
    if not clear and Enabled(group.kind == "game" and "gameSounds" or "mountSounds") and Enabled(group.key) then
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
