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
})
local events = CreateFrame("Frame")
local tradingToggle, tradingHooked
local function Enabled(key) return domains:IsEnabled("qualityOfLife", key) end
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
local function Apply()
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
  if domains.active and (Enabled("maxCameraZoom") or Enabled("weather") or Enabled("tradingPost")) then
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("ADDON_LOADED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
  end
end
events:SetScript("OnEvent", function(_, event, addon)
  core:RunProtected("qualityOfLife." .. event, "Quality of life settings", function()
    if event ~= "ADDON_LOADED" or addon == "Blizzard_PerksProgram" then Apply() end
  end)
end)
domains:RegisterController("qualityOfLife", {
  Initialize=Apply, Apply=Apply,
  Disable=function()
    events:UnregisterAllEvents()
    qol:RestoreCVars("camera")
    qol:RestoreCVars("weather")
  end,
})
