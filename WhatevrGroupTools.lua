-- Queue timers, group death alerts, and keystone countdown controls.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrQueueTimers.lua
-- Queue-entry countdowns adapted from Leatrix Plus by Leatrix.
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
  settingsCategory="general", settingsSection="Group Finder", order=30,
  get=function() return domains:Get("combatIndicators", "queueEntryCountdown") end,
  set=function(value) domains:Set("combatIndicators", "queueEntryCountdown", value == true); domains:Apply("queueTimers") end,
})
-- END FEATURE: WhatevrQueueTimers.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrGroupDeathAlerts.lua
-- Text-only death alerts adapted from EnhanceQoL 13.16.1.
-- Display every role for two seconds using the fixed 2026-10-31 profile:
-- white 28-point outlined Friz Quadrata at CENTER +17,+232 on HIGH strata.
local _,core=...
local domains=assert(core.FeatureDomains)
local Read,Method=core.SafeCallValues,core.SafeMethod
local Alerts={}
core.GroupDeathAlerts=Alerts
domains:RegisterDomain("groupDeathAlerts","groupDeathAlerts",{enabled=true})
local events=CreateFrame("Frame")
local function Enabled() return domains:IsEnabled("groupDeathAlerts","enabled") end
local function Hide()
  core:CancelDeferredOwner("groupDeathAlerts")
  if Alerts.frame then Alerts.frame:Hide() end
end
local function EnsureFrame()
  if Alerts.frame then return Alerts.frame end
  local frame=CreateFrame("Frame","WhatevrOCD_GroupDeathAlerts",UIParent)
  frame:SetSize(320,36)
  frame:SetFrameStrata("HIGH")
  frame:SetPoint("CENTER",UIParent,"CENTER",17,232)
  frame:EnableMouse(false)
  frame.text=frame:CreateFontString(nil,"OVERLAY")
  frame.text:SetPoint("CENTER")
  frame.text:SetJustifyH("CENTER")
  frame.text:SetFont("Fonts\\FRIZQT__.TTF",28,"OUTLINE")
  frame.text:SetTextColor(1,1,1,1)
  frame:Hide()
  Alerts.frame=frame
  return frame
end
local function UnitForGUID(guid)
  if Read(UnitGUID,"player")==guid then return "player" end
  local raid=Read(IsInRaid)==true
  local count=Read(raid and GetNumGroupMembers or GetNumSubgroupMembers)
  if type(count)~="number" or count~=count then return end
  count=math.max(0,math.min(raid and 40 or 4,math.floor(count)))
  for index=1,count do
    local unit=(raid and "raid" or "party")..index
    if Read(UnitGUID,unit)==guid then return unit end
  end
end
local function ColoredName(unit)
  local name=Read(UnitName,unit)
  if type(name)~="string" or name=="" then return end
  local _,class=Read(UnitClass,unit)
  if type(class)~="string" then return name end
  local color=Read(C_ClassColor and C_ClassColor.GetClassColor,class)
  if color then
    local ok,colored=Method(color,"WrapTextInColorCode",name)
    if ok and type(colored)=="string" then return colored end
  end
  local r,g,b=Read(GetClassColor,class)
  if type(r)~="number" or type(g)~="number" or type(b)~="number" or r~=r or g~=g or b~=b then return name end
  local function Byte(value) return math.floor(math.max(0,math.min(1,value))*255+0.5) end
  return ("|cff%02x%02x%02x%s|r"):format(Byte(r),Byte(g),Byte(b),name)
end
local function HandleDeath(argument)
  if not Enabled() then return end
  local guid=Read(function() return argument end)
  if type(guid)~="string" or guid=="" then return end
  local unit=UnitForGUID(guid)
  if not unit or Read(UnitIsFeignDeath,unit)==true or Read(UnitIsDeadOrGhost,unit)~=true then return end
  local name=ColoredName(unit)
  if not name then return end
  Hide()
  local frame=EnsureFrame()
  frame.text:SetText(name.." died")
  frame:Show()
  core:Defer("groupDeathAlerts.hide",2,Hide,"groupDeathAlerts")
end
local function Disable()
  events:UnregisterAllEvents()
  Hide()
end
local function Apply()
  Disable()
  if Enabled() then events:RegisterEvent("UNIT_DIED") end
end
events:SetScript("OnEvent",function(_,event,guid)
  if event=="UNIT_DIED" then
    core:RunProtected("groupDeathAlerts.death","Group death alerts",function() HandleDeath(guid) end)
  end
end)
domains:RegisterController("groupDeathAlerts",{Initialize=Apply,Apply=Apply,Disable=Disable})
core:RegisterGeneralSetting({
  id="WHATEVROCD_GROUP_DEATH_ALERTS",label="Group Death Alerts",default=true,
  tooltip="Shows a class-colored name and death message for you and group members for two seconds.",
  settingsCategory="general",settingsSection="Group Finder",order=40,
  get=function() return domains:Get("groupDeathAlerts","enabled") end,
  set=function(value) domains:Set("groupDeathAlerts","enabled",value==true);domains:Apply("groupDeathAlerts") end,
})
-- END FEATURE: WhatevrGroupDeathAlerts.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrKeystone.lua
-- Register countdown-start automation and helper controls in the shared keystone domain.
local _,core=...
local domains=assert(core.FeatureDomains)
local Read,Method=core.SafeCallValues,core.SafeMethod
local CancelKeyStart

do
-- Local pull-countdown keystone activation adapted from EnhanceQoL 13.16.1.
domains:RegisterDomain("autoKeystoneStart","autoKeystoneStart",{enabled=true})
local events=CreateFrame("Frame")
local hooked=setmetatable({}, {__mode="k"})
local function Enabled() return domains:IsEnabled("autoKeystoneStart","enabled") end
local function Cancel() core:CancelDeferredOwner("autoKeystoneStart") end
CancelKeyStart=Cancel
local function SlottedKey()
  if Read(InCombatLockdown)~=false or Read(IsEncounterInProgress)==true then return end
  if Read(C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive)==true then return end
  local frame=_G.ChallengesKeystoneFrame
  local ok,shown=Method(frame,"IsShown")
  if not ok or shown~=true then return end
  local map,level=Read(C_ChallengeMode and C_ChallengeMode.GetSlottedKeystoneInfo)
  if type(map)~="number" or type(level)~="number" or map~=map or level~=level or map<=0 or level<=0 then return end
  return map,level,frame
end
local function Countdown(argument,duration)
  Cancel()
  if not Enabled() then return end
  local guid,seconds=Read(function() return argument,duration end)
  local player=Read(UnitGUID,"player")
  if type(guid)~="string" or type(player)~="string" or guid~=player then return end
  if type(seconds)~="number" or seconds~=seconds or seconds<=0 or seconds>3600 then return end
  local map,level,frame=SlottedKey()
  if not map then return end
  if not hooked[frame] then
    local ok=Method(frame,"HookScript","OnHide",Cancel)
    if not ok then return end
    hooked[frame]=true
  end
  core:Defer("autoKeystoneStart.finish",seconds,function()
    if not Enabled() then return end
    local currentMap,currentLevel,currentFrame=SlottedKey()
    if map~=currentMap or level~=currentLevel or frame~=currentFrame then return end
    local ok,result=core.SafeCall(C_ChallengeMode and C_ChallengeMode.StartChallengeMode)
    if ok and result~=false then Method(frame,"Hide") end
  end,"autoKeystoneStart")
end
local function Disable()
  Cancel()
  events:UnregisterAllEvents()
end
local function Apply()
  Disable()
  if not Enabled() then return end
  for _,event in ipairs({"START_PLAYER_COUNTDOWN","CANCEL_PLAYER_COUNTDOWN","PLAYER_ENTERING_WORLD","PLAYER_REGEN_DISABLED","CHALLENGE_MODE_START"}) do
    events:RegisterEvent(event)
  end
end
events:SetScript("OnEvent",function(_,event,guid,seconds)
  core:RunProtected("autoKeystoneStart."..event,"Automatic keystone start",function()
    if event=="START_PLAYER_COUNTDOWN" then Countdown(guid,seconds) else Cancel() end
  end)
end)
domains:RegisterController("autoKeystoneStart",{Initialize=Apply,Apply=Apply,Disable=Disable})
core:RegisterGeneralSetting({
  id="WHATEVROCD_AUTO_KEYSTONE_START",label="Start Keystone After Pull Countdown",default=true,
  tooltip="Starts the slotted keystone when a Blizzard pull countdown you started ends. Keep the keystone window open. Cancelling the countdown cancels the start.",
  settingsCategory="automation",settingsSection="Instances",order=40,
  get=function() return domains:Get("autoKeystoneStart","enabled") end,
  set=function(value) domains:Set("autoKeystoneStart","enabled",value==true);domains:Apply("autoKeystoneStart") end,
})
end

do
-- Keystone ready-check and pull controls adapted from EnhanceQoL 13.16.1.
-- Use the selected left-click 10s and right-click 5s timers, with Blizzard/DBM
-- countdowns and party messages.
local Helper={}
core.KeystoneHelper=Helper
domains:RegisterDomain("keystoneHelper","keystoneHelper",{enabled=true})
local events=CreateFrame("Frame")
local parent,deadline,readyPending
local function Enabled() return domains:IsEnabled("keystoneHelper","enabled") end
local function Now() return Read(GetTime) or 0 end
local function Visible() local ok,shown=Method(parent,"IsShown");return ok and shown==true end
local function CanAct()
  return Enabled() and Visible() and Read(InCombatLockdown)==false and Read(IsInGroup)==true
    and Read(IsInRaid)~=true and Read(UnitIsGroupLeader,"player")==true
end
local function PartyMessage(message)
  if Read(IsInGroup)==true and Read(IsInRaid)~=true then core.SafeCall(C_ChatInfo and C_ChatInfo.SendChatMessage,message,"PARTY") end
end
local function DBMCountdown(seconds)
  local instance=Read(function() return select(8,GetInstanceInfo()) end)
  if type(instance)~="number" or instance~=instance then return end
  local channel=Read(IsInGroup,2)==true and "INSTANCE_CHAT" or "PARTY"
  core.SafeCall(C_ChatInfo and C_ChatInfo.SendAddonMessage,"D4",("PT\t%d\t%d"):format(seconds,instance),channel)
end
local function Refresh()
  if not Helper.pull then return end
  local allowed=CanAct()
  Helper.pull:SetShown(allowed)
  Helper.ready:SetShown(allowed)
  Helper.ready:SetEnabled(allowed and not readyPending)
  Helper.ready:SetText(readyPending and "Checking..." or "Ready Check")
  Helper.pull:SetText(deadline and ("Cancel (%ds)"):format(math.max(0,math.ceil(deadline-Now()))) or "Pull Timer")
end
local function ResetPull()
  deadline=nil
  core:CancelDeferred("keystoneHelper.tick")
  Refresh()
end
local function CancelPull(announce)
  if not deadline then return end
  ResetPull()
  if CancelKeyStart then CancelKeyStart() end
  core.SafeCall(C_PartyInfo and C_PartyInfo.DoCountdown,0)
  DBMCountdown(0)
  if announce then PartyMessage("Pull cancelled.") end
end
local function FinishPull()
  if not deadline then return end
  ResetPull()
  PartyMessage("Pull now!")
end
local function Tick()
  if not deadline then return end
  if not CanAct() then CancelPull(false);return end
  local remaining=math.ceil(deadline-Now())
  if remaining<=0 then FinishPull();return end
  Helper.pull:SetText(("Cancel (%ds)"):format(remaining))
  PartyMessage(("Pull in %d..."):format(remaining))
  core:Defer("keystoneHelper.tick",math.min(1,deadline-Now()),Tick,"keystoneHelper")
end
local function PullClick(_,button)
  if not CanAct() then return end
  if deadline then CancelPull(true);return end
  local seconds=button=="RightButton" and 5 or 10
  local ok,result=core.SafeCall(C_PartyInfo and C_PartyInfo.DoCountdown,seconds)
  if not ok or result==false then return end
  deadline=Now()+seconds
  DBMCountdown(seconds)
  PartyMessage(("Pull in %d seconds."):format(seconds))
  Refresh()
  core:Defer("keystoneHelper.tick",1,Tick,"keystoneHelper")
end
local function ResetReady()
  readyPending=nil
  core:CancelDeferred("keystoneHelper.ready")
  Refresh()
end
local function ReadyClick()
  if not CanAct() or readyPending then return end
  local ok,result=core.SafeCall(C_PartyInfo and C_PartyInfo.DoReadyCheck or DoReadyCheck)
  if ok and result~=false then
    readyPending=true;Refresh()
    core:Defer("keystoneHelper.ready",35,ResetReady,"keystoneHelper")
  end
end
local function Guard(callback)
  return function(...)
    local args={...}
    core:RunProtected("keystoneHelper.callback","Keystone helper",function() callback(unpack(args)) end)
  end
end
local function Install()
  if Helper.pull then return end
  local frame=_G.ChallengesKeystoneFrame
  if not frame then return end
  parent=frame
  local function Button(label,x,point,callback)
    local button=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    button:SetSize(110,24)
    button:SetPoint(point,parent,point,x,-40)
    button:SetText(label)
    button:RegisterForClicks("LeftButtonUp","RightButtonUp")
    button:SetScript("OnClick",Guard(callback))
    button:Hide()
    return button
  end
  Helper.ready=Button("Ready Check",15,"TOPLEFT",ReadyClick)
  Helper.pull=Button("Pull Timer",-15,"TOPRIGHT",PullClick)
  Helper.pull:SetScript("OnEnter",function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:AddLine("Pull Timer")
    GameTooltip:AddLine("Left-click: 10 seconds. Right-click: 5 seconds. Click again to cancel.",1,1,1,true)
    GameTooltip:Show()
  end)
  Helper.pull:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
  frame:HookScript("OnShow",Guard(Refresh))
  frame:HookScript("OnHide",Guard(function()
    if deadline and Now()>=deadline then FinishPull() else CancelPull(false) end
    ResetReady()
  end))
end
local function Disable()
  CancelPull(false)
  ResetReady()
  events:UnregisterAllEvents()
  core:CancelDeferredOwner("keystoneHelper")
  if Helper.pull then Helper.pull:Hide();Helper.ready:Hide() end
end
local function Apply()
  Disable()
  if not Enabled() then return end
  Install();Refresh()
  core.SafeCall(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix,"D4")
  for _,event in ipairs({"ADDON_LOADED","CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN","GROUP_ROSTER_UPDATE","PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","READY_CHECK","READY_CHECK_FINISHED","CANCEL_PLAYER_COUNTDOWN","CHALLENGE_MODE_START"}) do events:RegisterEvent(event) end
end
events:SetScript("OnEvent",Guard(function(_,event)
  if not Enabled() then return end
  if event=="CHALLENGE_MODE_START" then
    if deadline then FinishPull() end
    ResetReady()
  elseif event=="CANCEL_PLAYER_COUNTDOWN" then ResetPull()
  elseif event=="READY_CHECK" then readyPending=true;Refresh()
  elseif event=="READY_CHECK_FINISHED" then ResetReady()
  else
    Install()
    if deadline and not CanAct() then CancelPull(false) end
    Refresh()
  end
end))
domains:RegisterController("keystoneHelper",{Initialize=Apply,Apply=Apply,Disable=Disable})
core:RegisterGeneralSetting({
  id="WHATEVROCD_KEYSTONE_HELPER",label="Keystone Helper",default=true,
  tooltip="Adds ready-check and pull-timer buttons to the keystone window for the party leader. Left-click starts 10 seconds; right-click starts 5 seconds.",
  settingsCategory="automation",settingsSection="Instances",order=50,
  get=function() return domains:Get("keystoneHelper","enabled") end,
  set=function(value) domains:Set("keystoneHelper","enabled",value==true);domains:Apply("keystoneHelper") end,
})
end
-- END FEATURE: WhatevrKeystone.lua
  end
  InitializeFeature(...)
end
