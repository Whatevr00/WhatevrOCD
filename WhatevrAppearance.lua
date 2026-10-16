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
