local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value, message) if not value then error(message, 2) end end
wipe = function(t) for key in pairs(t) do t[key] = nil end end
issecretvalue = function() return false end
local now, timers, frames = 0, {}, {}
local function Widget()
  local widget = {shown=true, scripts={}, events={}}
  function widget:SetScript(key, callback) self.scripts[key] = callback end
  function widget:RegisterEvent(event) self.events[event] = true end
  widget.RegisterUnitEvent = widget.RegisterEvent
  function widget:UnregisterAllEvents() wipe(self.events) end
  function widget:Show() self.shown = true end
  function widget:Hide() self.shown = false end
  function widget:IsShown() return self.shown end
  function widget:SetCooldownFromDurationObject(duration) self.shown = duration.active end
  function widget:SetShown(value) self.shown = value == true end
  function widget:GetFrameLevel() return 1 end
  function widget:CreateAnimationGroup()
    local group = {scripts={}, playing=false}
    function group:SetScript(key, callback) self.scripts[key] = callback end
    function group:CreateAnimation() return Widget() end
    function group:Stop() self.playing = false end
    function group:Play() self.playing = true; if self.scripts.OnPlay then self.scripts.OnPlay() end end
    function group:SetToFinalAlpha() end
    return group
  end
  widget.CreateTexture, widget.CreateFontString = Widget, Widget
  for _, method in ipairs({"SetSize", "EnableMouse", "ClearAllPoints", "SetPoint", "SetAllPoints", "SetAlpha", "SetText", "SetTexture",
    "SetNormalTexture", "SetTexCoord", "SetFontObject", "SetJustifyH", "SetWidth", "SetShadowColor", "SetShadowOffset",
    "RegisterForClicks", "SetColorTexture", "SetTextColor", "SetMovable", "SetClampedToScreen", "SetFrameLevel",
    "SetBackdrop", "SetBackdropBorderColor", "SetFont", "SetScale", "SetFromAlpha", "SetToAlpha", "SetDuration", "SetSmoothing"}) do
    widget[method] = function() end
  end
  return widget
end
CreateFrame = function(_, name)
  local frame = Widget()
  frames[#frames+1] = frame
  if name then _G[name] = frame end
  return frame
end
CreateFont = Widget
C_Timer = {After=function(delay, callback) timers[#timers+1] = {at=now+delay, callback=callback} end}
local function RunUntil(target)
  local iterations = 0
  while true do
    local nextIndex, at
    for index, timer in ipairs(timers) do
      if timer.at <= target and (not at or timer.at < at) then nextIndex, at = index, timer.at end
    end
    if not nextIndex then break end
    iterations = iterations + 1
    Check(iterations < 100, "tracker timers must remain bounded")
    local timer = table.remove(timers, nextIndex)
    now = timer.at
    timer.callback()
  end
  now = target
end
SlashCmdList, UIParent = {}, {}
STANDARD_TEXT_FONT = "test.ttf"
GetProfessions = function() end
IsResting = function() return true end
GetTime = function() return now end
local core = {}
geterrorhandler = function() return function(message) error(message) end end
assert(loadfile("WhatevrOCD.lua"))("WhatevrOCD", core)
MainMenuBarBackpackButton = {GetParent=function() return UIParent end}
local quantity = 1
C_CurrencyInfo = {GetCurrencyInfo=function() return {name="Currency", iconFileID=101, quantity=quantity} end}
core.CurrencyData = {{name="Test", entries={{type="currency", id=101, color={1,1,1}}}}}
assert(loadfile("WhatevrCurrency.lua"))("WhatevrOCD", core)
local currency = core.modules.currency
currency:OnEnable()
RunUntil(0.1)
Check(WhatevrOCDCurrencyAnchor:IsShown(), "enabling while rested must show the tracker immediately")
local row, currencyEvents
for _, frame in ipairs(frames) do
  if frame.entry then row = frame end
  if frame.events.CURRENCY_DISPLAY_UPDATE then currencyEvents = frame end
end
Check(row and currencyEvents, "currency runtime must build its row and register its events")
quantity = 0
currencyEvents.scripts.OnEvent(currencyEvents, "CURRENCY_DISPLAY_UPDATE", 101)
RunUntil(0.2)
Check(row.isFading and row.fadeGroup.playing, "removing a visible currency must start its row fade")
currency:OnDisable()
Check(not row.isFading and not row.fadeGroup.playing, "disabling must stop row fades that would freeze under a hidden parent")
quantity = 1
currency:OnEnable()
RunUntil(0.3)
Check(WhatevrOCDCurrencyAnchor:IsShown() and row:IsShown() and not row.isFading,
  "re-enable must restore visibility and render without waiting for old animations")
currency:OnDisable()

-- A repeated failed-dispel alert receives two seconds from the newest alert.
local values, combatController = {}, nil
core.FeatureDomains = {
  active=true,
  RegisterDomain=function(_, _, _, defaults) for key,value in pairs(defaults) do values[key]=value end end,
  RegisterController=function(_, _, controller) combatController = controller end,
  IsEnabled=function(_, _, key) return values[key] == true end,
  Get=function(_, _, key) return values[key] end,
}
assert(loadfile("WhatevrCombatIndicators.lua"))("WhatevrOCD", core)
values.failedActionAlerts, values.failedDispelEnabled = true, true
local combatEvents = frames[#frames]
local function Cast()
  combatEvents.scripts.OnEvent(combatEvents, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 475)
end
local secret, checked, probes = {}, false, 0
issecretvalue = function(value)
  if value == secret then checked = true; return true end
  return false
end
C_Spell = {GetSpellCooldownDuration=function()
  probes = probes + 1
  return {active=secret}
end}
Cast()
RunUntil(1)
Check(checked and probes == 1 and not WhatevrOCDActionAlert, "a secret cooldown must stop verification without an alert")
C_Spell.GetSpellCooldownDuration = function() return {active=false} end
Cast()
RunUntil(1.3)
Check(WhatevrOCDActionAlert and WhatevrOCDActionAlert:IsShown(), "failed dispel verification must show an alert")
RunUntil(2)
Cast()
RunUntil(3.3)
Check(not WhatevrOCDActionAlert.fade.playing, "a repeated alert must not fade at the previous alert's deadline")
RunUntil(4.3)
Check(WhatevrOCDActionAlert.fade.playing, "the newest alert must fade after its full display interval")
combatController.Disable()
Check(not WhatevrOCDActionAlert:IsShown(), "disabling Combat Indicators must hide its alert")
print("WhatevrTrackerLifecycle tests passed")
