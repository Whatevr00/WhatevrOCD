local _, core = ...
local domains = assert(core.FeatureDomains, "WhatevrFeatureDomains.lua must load first")

local DEFAULTS = {
  chatLinkTooltips = false,
  alwaysShowAltPowerText = false,
  cleanObjectiveTracker = false,
  enhanceErrorText = false,
  hideBagBar = false,
  customizeXPBar = false,
  xpBarWidth = 571,
  xpBarHeight = 17,
  xpBarScale = 1,
  channelTicks = false,
}

domains:RegisterDomain("blizzardUI", "blizzardUI", DEFAULTS)

local eventFrame = CreateFrame("Frame")
local hookFlags = {}
local pendingApply = false
local errorState
local objectiveState
local bagStates = setmetatable({}, { __mode = "k" })
local layoutStates = setmetatable({}, { __mode = "k" })
local altPowerStates = setmetatable({}, { __mode = "k" })
local altPowerHooks = setmetatable({}, { __mode = "k" })
local tickMarkers = {}
local tickRefreshQueued = false
local activeSpellID, activeStartTime, activeEndTime, activeChaining
local reportedFeatureErrors = {}
local IsUsableObject = assert(core.IsUsableObject, "WhatevrOCD safe object helpers must load first")
local SafeMethod = assert(core.SafeMethod, "WhatevrOCD safe object helpers must load first")

local MAX_TICK_MARKERS = 24
local DISINTEGRATE = 356995
local AZURE_CELERITY = 1219723
local CHANNEL_DATA = {
  [206931] = { ticks = 3 },
  [198013] = { interval = 0.2 }, [212084] = { ticks = 10 }, [452486] = { ticks = 10 }, [473728] = { interval = 0.2 },
  [740] = { ticks = 4 }, [391528] = { ticks = 16, talentTicks = 12, talents = { 391548, 393991, 393414, 393371 } },
  [356995] = { ticks = 4, talent = AZURE_CELERITY, talentTicks = 5 }, [370960] = { ticks = 5 },
  [120360] = { ticks = 8 }, [203415] = { ticks = 8 }, [257044] = { ticks = 7 },
  [5143] = { ticks = 5, talent = 236628, talentTicks = 8 }, [12051] = { ticks = 6 }, [198100] = { ticks = 8 }, [205021] = { ticks = 5 }, [382440] = { ticks = 4 },
  [101546] = { ticks = 3 }, [113656] = { ticks = 4 }, [115175] = { ticks = 8 }, [117952] = { ticks = 4 }, [191837] = { ticks = 6 }, [443028] = { ticks = 4 },
  [15407] = { ticks = 6 }, [47540] = { ticks = 3, talent = 193134, talentTicks = 4 }, [47757] = { ticks = 3 }, [47758] = { ticks = 3 },
  [48045] = { ticks = 6 }, [64843] = { ticks = 4 }, [64901] = { ticks = 5 }, [263165] = { ticks = 3 }, [373129] = { ticks = 3 },
  [391403] = { ticks = 4 }, [400169] = { ticks = 3 }, [400171] = { ticks = 3 },
  [755] = { ticks = 5 }, [198590] = { ticks = 5 }, [196447] = { ticks = 15 }, [217979] = { ticks = 5 }, [234153] = { ticks = 5 },
  [417537] = { ticks = 3 }, [1257052] = { ticks = 3 }, [291944] = { ticks = 6 },
}
local disintegrate = { channeling = false, lastStart = 0, firstTick = 0 }

local function Enabled(key)
  return domains:IsEnabled("blizzardUI", key)
end

local function CapturePoints(frame)
  local succeeded, count = SafeMethod(frame, "GetNumPoints")
  if not succeeded or type(count) ~= "number" then return nil end
  local points = {}
  for index = 1, count do
    local values = { SafeMethod(frame, "GetPoint", index) }
    if not table.remove(values, 1) then return nil end
    points[index] = values
  end
  return points
end

local function CaptureLayout(frame)
  if not IsUsableObject(frame) or layoutStates[frame] then return layoutStates[frame] ~= nil end
  local gotWidth, width = SafeMethod(frame, "GetWidth")
  local gotHeight, height = SafeMethod(frame, "GetHeight")
  local gotScale, scale = SafeMethod(frame, "GetScale")
  local points = CapturePoints(frame)
  if not gotWidth or not gotHeight or not gotScale or not points then return false end
  layoutStates[frame] = { width=width, height=height, scale=scale, points=points }
  return true
end

local function RestoreLayout(frame)
  local state = frame and layoutStates[frame]
  if not state then return end
  SafeMethod(frame, "SetSize", state.width, state.height)
  SafeMethod(frame, "SetScale", state.scale)
  if SafeMethod(frame, "ClearAllPoints") then
    for _, point in ipairs(state.points) do SafeMethod(frame, "SetPoint", unpack(point)) end
  end
end

local function ApplyErrorFrame()
  if not UIErrorsFrame then return end
  if not errorState then
    local font, size, flags = UIErrorsFrame:GetFont()
    errorState = { font = font, size = size, flags = flags, width = UIErrorsFrame:GetWidth(), height = UIErrorsFrame:GetHeight() }
  end
  if Enabled("enhanceErrorText") then
    UIErrorsFrame:SetFont(errorState.font, 22, "OUTLINE")
    UIErrorsFrame:SetSize(800, 120)
  else
    UIErrorsFrame:SetFont(errorState.font, errorState.size, errorState.flags)
    UIErrorsFrame:SetSize(errorState.width, errorState.height)
  end
end

local function ApplyObjectiveTracker()
  local header = _G.ObjectiveTrackerFrame and ObjectiveTrackerFrame.Header
  if not header then return end
  if not objectiveState then
    objectiveState = { background = header.Background and header.Background:IsShown(), text = header.Text and header.Text:IsShown() }
  end
  if Enabled("cleanObjectiveTracker") then
    if header.Background then header.Background:Hide() end
    if header.Text then header.Text:Hide() end
  else
    if header.Background then header.Background:SetShown(objectiveState.background) end
    if header.Text then header.Text:SetShown(objectiveState.text) end
  end
end

local function ApplyBagBar()
  local hidden = Enabled("hideBagBar")
  for _, frame in ipairs({ _G.BagsBar, _G.CharacterReagentBag0Slot }) do
    if frame then
      if bagStates[frame] == nil then bagStates[frame] = frame:IsShown() == true end
      if hidden then frame:Hide() else frame:SetShown(bagStates[frame]) end
    end
  end
end

local function RestoreStatusBars()
  for frame in pairs(layoutStates) do RestoreLayout(frame) end
end

local function ResizeStatusContainer(container)
  if not container then return end
  if not CaptureLayout(container) then return end
  local width = math.max(300, math.min(600, domains:Get("blizzardUI", "xpBarWidth")))
  local height = math.max(17, math.min(50, domains:Get("blizzardUI", "xpBarHeight")))
  local scale = math.max(0.5, math.min(3, domains:Get("blizzardUI", "xpBarScale")))
  container:SetSize(width, height)
  container:SetScale(scale)

  for _, child in ipairs({ container:GetChildren() }) do
    local childCaptured = CaptureLayout(child)
    if child.StatusBar then
      local statusCaptured = CaptureLayout(child.StatusBar)
      local point, relativeTo, relativePoint = child:GetPoint(1)
      if childCaptured then child:SetSize(width, height) end
      if statusCaptured then child.StatusBar:SetSize(width * (565 / 571), height * (11 / 17)) end
      if point and childCaptured then child:ClearAllPoints(); child:SetPoint(point, relativeTo, relativePoint, -5 * (width / 571), (3 / 20) * height) end
    end
    if child.ExhaustionLevelFillBar then
      local fill = child.ExhaustionLevelFillBar
      local fillCaptured = CaptureLayout(fill)
      local point, relativeTo, relativePoint = fill:GetPoint(1)
      if fillCaptured then fill:SetSize(width * (565 / 571), height * (11 / 17)) end
      if point and fillCaptured then fill:ClearAllPoints(); fill:SetPoint(point, relativeTo, relativePoint, 5 * (width / 571), (3 / 20) * height) end
      if child.ExhaustionTick and child.ExhaustionTick.UpdateTickPosition then child.ExhaustionTick:UpdateTickPosition() end
    end
  end
end

local function ApplyXPBars()
  if not Enabled("customizeXPBar") then RestoreStatusBars(); return end
  ResizeStatusContainer(_G.MainStatusTrackingBarContainer)
  ResizeStatusContainer(_G.SecondaryStatusTrackingBarContainer)
end

local function CaptureAltPower(frame)
  if not frame or not frame.statusFrame or altPowerStates[frame] then return end
  local status = frame.statusFrame
  local text = status.text
  local gotShown, statusShown = SafeMethod(status, "IsShown")
  local gotStrata, strata = SafeMethod(status, "GetFrameStrata")
  local gotLevel, level = SafeMethod(status, "GetFrameLevel")
  if not gotShown or not gotStrata or not gotLevel then return false end
  local font, size, flags
  local textShown, textPoints = false, {}
  if text then
    local gotTextShown
    gotTextShown, textShown = SafeMethod(text, "IsShown")
    textPoints = CapturePoints(text)
    local gotFont
    gotFont, font, size, flags = SafeMethod(text, "GetFont")
    if not gotTextShown or not gotFont or not textPoints then return false end
  end
  altPowerStates[frame] = {
    statusShown=statusShown, textShown=textShown, textPoints=textPoints,
    font=font, size=size, flags=flags, strata=strata, level=level,
  }
  return true
end

local function RestoreAltPower(frame)
  local state = frame and altPowerStates[frame]
  local status = frame and frame.statusFrame
  if not state or not status then return end
  status:SetShown(state.statusShown)
  status:SetFrameStrata(state.strata)
  status:SetFrameLevel(state.level)
  if status._whatevrAltPowerBackground then status._whatevrAltPowerBackground:Hide() end
  if status.text then
    status.text:SetShown(state.textShown)
    if state.font then status.text:SetFont(state.font, state.size, state.flags) end
    status.text:ClearAllPoints()
    for _, point in ipairs(state.textPoints) do status.text:SetPoint(unpack(point)) end
  end
end

local function StyleAltPower(frame)
  if not frame or not frame.statusFrame then return end
  if not CaptureAltPower(frame) then return end
  if not Enabled("alwaysShowAltPowerText") then RestoreAltPower(frame); return end
  local status, text = frame.statusFrame, frame.statusFrame.text
  status:Show()
  if not text then return end
  text:Show()
  text:ClearAllPoints()
  text:SetPoint("CENTER", status, "CENTER")
  local font, size = text:GetFont()
  if font then text:SetFont(font, size, "OUTLINE") end
  status:SetFrameStrata(frame:GetFrameStrata() or "MEDIUM")
  status:SetFrameLevel((frame:GetFrameLevel() or 0) + 5)
  local background = status._whatevrAltPowerBackground
  if not background then
    background = status:CreateTexture(nil, "BACKGROUND", nil, 7)
    background:SetAtlas("Rewards-Shadow")
    status._whatevrAltPowerBackground = background
  end
  background:ClearAllPoints()
  background:SetPoint("TOPLEFT", text, "TOPLEFT", -20, 6)
  background:SetPoint("BOTTOMRIGHT", text, "BOTTOMRIGHT", 20, -6)
  background:SetAlpha(text:GetText() and 0.8 or 0)
  background:Show()
end

local function AltPowerFrames()
  return { _G.PlayerPowerBarAlt, _G.FocusFramePowerBarAlt, _G.TargetFramePowerBarAlt, _G.Boss1TargetFramePowerBarAlt,
    _G.Boss2TargetFramePowerBarAlt, _G.Boss3TargetFramePowerBarAlt, _G.Boss4TargetFramePowerBarAlt, _G.Boss5TargetFramePowerBarAlt }
end

local function InstallAltPowerHooks()
  for _, frame in ipairs(AltPowerFrames()) do
    if frame and frame.statusFrame then
      local flags = altPowerHooks[frame]
      if not flags then flags = {}; altPowerHooks[frame] = flags end
      if not flags.show then
        flags.show = SafeMethod(frame, "HookScript", "OnShow", function(self) if Enabled("alwaysShowAltPowerText") then StyleAltPower(self) end end)
      end
      if not flags.statusHide then
        flags.statusHide = SafeMethod(frame.statusFrame, "HookScript", "OnHide", function(status)
        if Enabled("alwaysShowAltPowerText") then SafeMethod(status, "Show") end
        end)
      end
    end
  end
end

local function ApplyAltPower()
  if Enabled("alwaysShowAltPowerText") then InstallAltPowerHooks() end
  for _, frame in ipairs(AltPowerFrames()) do StyleAltPower(frame) end
end

local function HideTicks()
  for _, marker in ipairs(tickMarkers) do marker:Hide() end
end

local function IsKnown(spellID)
  return C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook and C_SpellBook.IsSpellKnownOrInSpellBook(spellID)
end

local function TickCount(data)
  if data.talents then
    for _, spellID in ipairs(data.talents) do if IsKnown(spellID) then return data.talentTicks end end
  elseif data.talent and IsKnown(data.talent) then return data.talentTicks end
  return data.ticks
end

local function PositionTicks(times, duration)
  HideTicks()
  local bar = _G.PlayerCastingBarFrame
  if not Enabled("channelTicks") or not bar or duration <= 0 then return end
  local width, height = bar:GetSize()
  if not width or width <= 0 or not height or height <= 0 then return end
  local scale = bar:GetEffectiveScale()
  local pixel = scale and scale > 0 and 1 / scale or 1
  local markerWidth = math.max(pixel, math.floor(2 * scale + 0.5) / scale)
  local markerHeight = math.max(pixel, math.floor(height * 0.82 * scale + 0.5) / scale)
  for index, elapsed in ipairs(times) do
    if index > MAX_TICK_MARKERS then break end
    if elapsed >= 0 and elapsed < duration * 0.995 then
      local marker = tickMarkers[index]
      if not marker then marker = bar:CreateTexture(nil, "OVERLAY", nil, 7); marker:SetColorTexture(1, 1, 1, 0.9); tickMarkers[index] = marker end
      marker:SetSize(markerWidth, markerHeight)
      marker:ClearAllPoints()
      marker:SetPoint("CENTER", bar, "LEFT", width * (1 - elapsed / duration), 0)
      marker:Show()
    end
  end
end

local function UpdateTicks(spellID, startTime, endTime, chaining)
  if not Enabled("channelTicks") or not spellID or issecretvalue(spellID) then HideTicks(); return end
  local data = CHANNEL_DATA[spellID]
  local duration = endTime and startTime and endTime - startTime or 0
  if not data or duration <= 0 then HideTicks(); return end
  local times = {}
  if spellID == DISINTEGRATE then
    local count = IsKnown(AZURE_CELERITY) and 5 or 4
    local interval = duration / (count - 1)
    local tickTime = chaining and disintegrate.firstTick or interval
    while tickTime < duration * 0.995 and #times < MAX_TICK_MARKERS do times[#times + 1] = tickTime; tickTime = tickTime + interval end
    disintegrate.previousInterval = interval
  elseif data.interval then
    local tickTime = data.interval
    while tickTime < duration * 0.995 and #times < MAX_TICK_MARKERS do times[#times + 1] = tickTime; tickTime = tickTime + data.interval end
  else
    local count = TickCount(data) or 0
    for index = 1, math.min(count - 1, MAX_TICK_MARKERS) do times[#times + 1] = duration * index / count end
  end
  PositionTicks(times, duration)
end

local function ReadChannel()
  local name, _, _, startMS, endMS, _, _, spellID = UnitChannelInfo("player")
  if not name or issecretvalue(spellID) or issecretvalue(startMS) or issecretvalue(endMS) then return end
  return spellID, startMS / 1000, endMS / 1000
end

local function RefreshChannel(clearWhenMissing)
  local spellID, startTime, endTime = ReadChannel()
  if not spellID then
    if clearWhenMissing then activeSpellID, activeStartTime, activeEndTime, activeChaining = nil, nil, nil, false; HideTicks() end
    return false
  end
  activeSpellID, activeStartTime, activeEndTime = spellID, startTime, endTime
  if spellID == DISINTEGRATE then disintegrate.previousEnd = endTime end
  UpdateTicks(spellID, startTime, endTime, activeChaining)
  return true
end

local function QueueChannelRefresh()
  if tickRefreshQueued then return end
  tickRefreshQueued = true
  local attempts = 0
  local function Try()
    attempts = attempts + 1
    if not domains.active or RefreshChannel(attempts >= 5) or attempts >= 5 then tickRefreshQueued = false; return end
    core:Defer("blizzardUI.channelRefresh", 0.05, Try, "blizzardUI")
  end
  core:Defer("blizzardUI.channelRefresh", 0, Try, "blizzardUI")
end

local function StartChannel()
  local spellID, startTime, endTime = ReadChannel()
  if not spellID then QueueChannelRefresh(); return end
  local chaining = false
  if spellID == DISINTEGRATE then
    if startTime - disintegrate.lastStart < 0.5 then return end
    chaining = disintegrate.channeling
    disintegrate.firstTick = 0
    if chaining and disintegrate.previousEnd and disintegrate.previousInterval then
      disintegrate.firstTick = math.max(0, math.fmod(disintegrate.previousEnd - startTime, disintegrate.previousInterval))
    end
    disintegrate.channeling = true
    disintegrate.lastStart = startTime
    disintegrate.previousEnd = endTime
  end
  activeSpellID, activeStartTime, activeEndTime, activeChaining = spellID, startTime, endTime, chaining
  UpdateTicks(spellID, startTime, endTime, chaining)
end

local function StopChannel()
  if activeSpellID == DISINTEGRATE then disintegrate.channeling = false; disintegrate.firstTick = 0 end
  activeSpellID, activeStartTime, activeEndTime, activeChaining = nil, nil, nil, false
  HideTicks()
end

local function RunFeature(id, operation)
  local succeeded, message = xpcall(operation, function(reason)
    return tostring(reason) .. (debugstack and ("\n" .. debugstack(2, 20, 20)) or "")
  end)
  if succeeded or reportedFeatureErrors[id] then return succeeded end
  reportedFeatureErrors[id] = true
  local handler = geterrorhandler and geterrorhandler()
  if type(handler) == "function" then handler(("WhatevrOCD Blizzard UI feature '%s' failed: %s"):format(id, message)) end
  return false
end

local function OnChatLinkEnter(frame, link)
  if not Enabled("chatLinkTooltips") or not link then return end
  if not SafeMethod(GameTooltip, "SetOwner", frame, "ANCHOR_CURSOR") then return end
  if SafeMethod(GameTooltip, "SetHyperlink", link) then SafeMethod(GameTooltip, "Show") end
end

local function OnChatLinkLeave()
  if Enabled("chatLinkTooltips") then SafeMethod(GameTooltip, "Hide") end
end

local function OnCastingBarSizeChanged()
  if activeSpellID then UpdateTicks(activeSpellID, activeStartTime, activeEndTime, activeChaining) end
end

local function InstallHooks()
  if Enabled("chatLinkTooltips") and not hookFlags.chatEnter and type(ChatFrame_OnHyperlinkEnter) == "function" then
    hookFlags.chatEnter = pcall(hooksecurefunc, "ChatFrame_OnHyperlinkEnter", OnChatLinkEnter)
  end
  if Enabled("chatLinkTooltips") and not hookFlags.chatLeave and type(ChatFrame_OnHyperlinkLeave) == "function" then
    hookFlags.chatLeave = pcall(hooksecurefunc, "ChatFrame_OnHyperlinkLeave", OnChatLinkLeave)
  end
  if Enabled("channelTicks") and _G.PlayerCastingBarFrame then
    if not hookFlags.castingBarShow then
      hookFlags.castingBarShow = SafeMethod(PlayerCastingBarFrame, "HookScript", "OnShow", QueueChannelRefresh)
    end
    if not hookFlags.castingBarSize then
      hookFlags.castingBarSize = SafeMethod(PlayerCastingBarFrame, "HookScript", "OnSizeChanged", OnCastingBarSizeChanged)
    end
  end
end

local function ApplyAll()
  if InCombatLockdown() then pendingApply = true; return end
  pendingApply = false
  RunFeature("errorText", ApplyErrorFrame)
  RunFeature("objectiveTracker", ApplyObjectiveTracker)
  RunFeature("bagBar", ApplyBagBar)
  RunFeature("xpBars", ApplyXPBars)
  RunFeature("altPower", ApplyAltPower)
  RunFeature("channelTicks", function() if Enabled("channelTicks") then QueueChannelRefresh() else StopChannel() end end)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
  if not domains.active then return end
  if event == "UNIT_SPELLCAST_CHANNEL_START" then StartChannel()
  elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then RefreshChannel(true)
  elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then QueueChannelRefresh()
  elseif event:find("^UNIT_SPELLCAST_") then QueueChannelRefresh()
  elseif event == "PLAYER_REGEN_ENABLED" then if pendingApply then ApplyAll() end
  elseif event == "PLAYER_SPECIALIZATION_CHANGED" or event == "TRAIT_CONFIG_UPDATED" or event == "SPELLS_CHANGED" then QueueChannelRefresh()
  elseif event == "PLAYER_ENTERING_WORLD" then core:Defer("blizzardUI.apply", 0, function() if domains.active then ApplyAll() end end, "blizzardUI")
  elseif event == "ADDON_LOADED" then
    local addonName = ...
    if addonName == "Blizzard_ObjectiveTracker" or addonName == "Blizzard_ChatFrameBase"
      or addonName == "Blizzard_PlayerFrame" or addonName == "Blizzard_ActionBar" then
      core:Defer("blizzardUI.apply", 0, function() if domains.active then ApplyAll() end end, "blizzardUI")
    end
  end
end)

local APPEARANCE_KEYS = {
  "alwaysShowAltPowerText", "cleanObjectiveTracker", "enhanceErrorText", "hideBagBar", "customizeXPBar",
}

local function AnyEnabled(keys)
  for _, key in ipairs(keys) do if Enabled(key) then return true end end
  return false
end

local function RefreshEvents()
  eventFrame:UnregisterAllEvents()
  if not domains.active then return end
  local appearanceEnabled = AnyEnabled(APPEARANCE_KEYS)
  local channelEnabled = Enabled("channelTicks")
  if appearanceEnabled or channelEnabled then
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  end
  if appearanceEnabled then eventFrame:RegisterEvent("ADDON_LOADED") end
  if channelEnabled then
    for _, event in ipairs({ "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_STOP",
      "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_INTERRUPTED" }) do
      eventFrame:RegisterUnitEvent(event, "player")
    end
    eventFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    eventFrame:RegisterEvent("TRAIT_CONFIG_UPDATED")
    eventFrame:RegisterEvent("SPELLS_CHANGED")
  end
end

domains:RegisterController("blizzardUI", {
  Initialize = function() wipe(reportedFeatureErrors); if Enabled("chatLinkTooltips") or Enabled("channelTicks") then InstallHooks() end; RefreshEvents(); ApplyAll() end,
  Apply = function() if Enabled("chatLinkTooltips") or Enabled("channelTicks") then InstallHooks() end; RefreshEvents(); ApplyAll() end,
  Disable = function()
    core:CancelDeferredOwner("blizzardUI")
    eventFrame:UnregisterAllEvents()
    pendingApply = false
    local restore = {
      ApplyErrorFrame, ApplyObjectiveTracker, ApplyBagBar, RestoreStatusBars,
      function() for _, frame in ipairs(AltPowerFrames()) do RestoreAltPower(frame) end end,
      StopChannel,
    }
    for _, operation in ipairs(restore) do pcall(operation) end
  end,
})
