-- Queue-entry countdown behavior adapted from Leatrix Plus by Leatrix.
local _, core = ...
local domains = assert(core.FeatureDomains)
domains.definitions.combatIndicators.defaults.queueEntryCountdown = true
local Read = core.SafeCallValues
local events = CreateFrame("Frame")
local bars, hooked = {}, setmetatable({}, { __mode="k" })
local pvpHooked = false
local lfgDeadline
local function Enabled() return domains:IsEnabled("combatIndicators", "queueEntryCountdown") end
local function Stop(bar)
  if not bar then return end
  bar:SetScript("OnUpdate", nil)
  bar:Hide()
end
local function Start(kind, parent, seconds)
  if not Enabled() or not parent or type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 or seconds >= math.huge then Stop(bars[kind]); return end
  local bar = bars[kind]
  if not bar then
    bar = CreateFrame("StatusBar", nil, parent)
    bar:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", 0, -5)
    bar:SetPoint("TOPRIGHT", parent, "BOTTOMRIGHT", 0, -5)
    bar:SetHeight(5)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(1, 0.85, 0)
    bar.text = bar:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    bar.text:SetPoint("TOP", bar, "BOTTOM", 0, -2)
    bars[kind] = bar
  end
  local deadline = GetTime() + seconds
  local lastSecond
  bar:SetMinMaxValues(0, seconds)
  local function Update()
    if not Enabled() or not parent:IsShown() then Stop(bar); return end
    local remaining = math.max(0, deadline - GetTime())
    local rounded = math.ceil(remaining)
    if lastSecond ~= rounded then
      lastSecond = rounded
      bar:SetValue(remaining)
      bar.text:SetText(rounded .. "s")
    end
    if remaining <= 0 then Stop(bar) end
  end
  bar:Show()
  bar:SetScript("OnUpdate", Update)
  Update()
end
local function InstallHooks()
  local lfg = LFGDungeonReadyPopup
  if lfg and not hooked[lfg] then
    lfg:HookScript("OnHide", function() Stop(bars.lfg); lfgDeadline=nil end)
    lfg:HookScript("OnShow", function()
      if lfgDeadline then Start("lfg", lfg, lfgDeadline - GetTime()) end
    end)
    hooked[lfg] = true
  end
  local pvp = PVPReadyDialog
  if pvp and not hooked[pvp] then
    pvp:HookScript("OnHide", function() Stop(bars.pvp) end)
    hooked[pvp] = true
  end
  if not pvpHooked and type(PVPReadyDialog_Display) == "function" then
    hooksecurefunc("PVPReadyDialog_Display", function(frame, id)
      Start("pvp", frame, Read(GetBattlefieldPortExpiration, id))
    end)
    pvpHooked = true
  end
end
local function Apply()
  events:UnregisterAllEvents()
  if not Enabled() then
    lfgDeadline=nil
    for _, bar in pairs(bars) do Stop(bar) end
    return
  end
  InstallHooks()
  for _, event in ipairs({"ADDON_LOADED", "LFG_PROPOSAL_SHOW", "LFG_PROPOSAL_FAILED", "LFG_PROPOSAL_SUCCEEDED"}) do events:RegisterEvent(event) end
end
events:SetScript("OnEvent", function(_, event)
  core:RunProtected("queueTimers." .. event, "Queue entry countdowns", function()
    if event == "ADDON_LOADED" then InstallHooks()
    elseif event == "LFG_PROPOSAL_SHOW" then
      InstallHooks()
      lfgDeadline = GetTime() + 40
      Start("lfg", LFGDungeonReadyPopup, 40)
    else Stop(bars.lfg); lfgDeadline=nil end
  end)
end)
domains:RegisterController("queueTimers", {
  Initialize=Apply, Apply=Apply,
  Disable=function() events:UnregisterAllEvents(); lfgDeadline=nil; for _, bar in pairs(bars) do Stop(bar) end end,
})
core:RegisterGeneralSetting({
  id="WHATEVROCD_QUEUE_ENTRY_COUNTDOWN", label="Queue Entry Countdowns", default=true,
  tooltip="Shows the dungeon/raid proposal countdown and remaining time to enter a battleground.",
  settingsCategory="combatIndicators", settingsSection="Utility Indicators", order=30,
  get=function() return domains:Get("combatIndicators", "queueEntryCountdown") end,
  set=function(value) domains:Set("combatIndicators", "queueEntryCountdown", value == true); domains:Apply("queueTimers") end,
})
