-- Apply feature-controlled Blizzard UI changes and restore owned state when disabled.
local _, core = ...
local Unpack = unpack or table.unpack
local domains = assert(core.FeatureDomains, "WhatevrFeatureDomains.lua must load first")

local DEFAULTS = {
  chatLinkTooltips = false,
  alwaysShowAltPowerText = false,
  cleanObjectiveTracker = true,
  enhanceErrorText = false,
  hideBagBar = false,
  hideBossBanner = true,
  hideEventToasts = true,
  currentExpansionAuctionHouse = true,
  currentExpansionCraftingOrders = true,
  hideMinimapCoordinates = true,
  customizeXPBar = false,
  xpBarWidth = 571,
  xpBarHeight = 17,
  xpBarScale = 1,
}

domains:RegisterDomain("blizzardUI", "blizzardUI", DEFAULTS)

local eventFrame = CreateFrame("Frame")
local hookFlags = {}
local pendingApply = false
local errorState
local minimapCoordinatesState
local toastEventFrame
local toastHooks = setmetatable({}, { __mode = "k" })
local bagStates = setmetatable({}, { __mode = "k" })
local layoutStates = setmetatable({}, { __mode = "k" })
local altPowerStates = setmetatable({}, { __mode = "k" })
local altPowerHooks = setmetatable({}, { __mode = "k" })
local reportedFeatureErrors = {}
local IsUsableObject = assert(core.IsUsableObject, "WhatevrOCD safe object helpers must load first")
local SafeMethod = assert(core.SafeMethod, "WhatevrOCD safe object helpers must load first")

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

local function CaptureLayout(frame, move)
  if not IsUsableObject(frame) or layoutStates[frame] then return layoutStates[frame] ~= nil end
  local gotWidth, width = SafeMethod(frame, "GetWidth")
  local gotHeight, height = SafeMethod(frame, "GetHeight")
  local gotScale, scale = SafeMethod(frame, "GetScale")
  local points = move and CapturePoints(frame) or nil
  if not gotWidth or not gotHeight or not gotScale or (move and not points) then return false end
  layoutStates[frame] = { width=width, height=height, scale=scale, points=points }
  return true
end

local function RestoreLayout(frame)
  local state = frame and layoutStates[frame]
  if not state then return end
  SafeMethod(frame, "SetSize", state.width, state.height)
  SafeMethod(frame, "SetScale", state.scale)
  if state.points and SafeMethod(frame, "ClearAllPoints") then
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
  if Enabled("cleanObjectiveTracker") then
    if header.Background then header.Background:Hide() end
    if header.Text then header.Text:Hide() end
  else
    if header.Background then header.Background:Show() end
    if header.Text then header.Text:Show() end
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

local function ApplyBossBanner()
  if not Enabled("hideBossBanner") or not _G.BossBanner then return end
  if not hookFlags.bossBanner and type(BossBanner.PlayBanner) == "function" then
    hookFlags.bossBanner = pcall(hooksecurefunc, BossBanner, "PlayBanner", function(banner)
      if Enabled("hideBossBanner") then SafeMethod(banner, "Hide") end
    end)
  end
  SafeMethod(BossBanner, "Hide")
end

local function SuppressEventToast(frame)
  if not Enabled("hideEventToasts") then return end
  if frame.currentDisplayingToast and C_EventToastManager and C_EventToastManager.RemoveCurrentToast then
    core.SafeCall(C_EventToastManager.RemoveCurrentToast)
  end
  SafeMethod(frame, "ReleaseToasts")
  frame.currentDisplayingToast = nil
  if not SafeMethod(frame, "StopToasting") then SafeMethod(frame, "Hide") end
end

local function RestoreEventToasts()
  if not toastEventFrame then return end
  SafeMethod(toastEventFrame, "RegisterEvent", "DISPLAY_EVENT_TOASTS")
  toastEventFrame = nil
end

local function ApplyEventToasts()
  if not Enabled("hideEventToasts") then RestoreEventToasts(); return end
  local frame = _G.EventToastManagerFrame
  if not frame then return end
  if not toastHooks[frame] and type(frame.DisplayToast) == "function" then
    toastHooks[frame] = pcall(hooksecurefunc, frame, "DisplayToast", SuppressEventToast)
  end
  local checked, registered = SafeMethod(frame, "IsEventRegistered", "DISPLAY_EVENT_TOASTS")
  if checked and registered and SafeMethod(frame, "UnregisterEvent", "DISPLAY_EVENT_TOASTS") then
    toastEventFrame = frame
  end
  SuppressEventToast(frame)
end

local statusHooks = setmetatable({}, { __mode = "k" })
local function RestoreStatusBars()
  local ticks = {}
  for frame, state in pairs(layoutStates) do
    if state.fillHeight then
      SafeMethod(frame, "SetHeight", state.fillHeight)
      ticks[#ticks + 1] = state.tick
    else
      RestoreLayout(frame)
    end
    layoutStates[frame] = nil
  end
  for _, tick in ipairs(ticks) do SafeMethod(tick, "UpdateTickPosition") end
end

local function ResizeStatusContainer(container)
  if not container or not CaptureLayout(container) then return end
  local width = math.max(300, math.min(600, domains:Get("blizzardUI", "xpBarWidth")))
  local height = math.max(17, math.min(50, domains:Get("blizzardUI", "xpBarHeight")))
  local scale = math.max(0.5, math.min(3, domains:Get("blizzardUI", "xpBarScale")))
  if container:GetWidth() ~= width or container:GetHeight() ~= height then container:SetSize(width, height) end
  container:SetScale(scale)

  -- Blizzard's 571x17 frame has asymmetric padding. Scale the native
  -- bottom-left anchor along with the shared XP and rested XP bounds.
  local sx, sy = width / 571, height / 17
  local innerWidth, innerHeight = 565 * sx, 11 * sy
  for _, child in ipairs({ container:GetChildren() }) do
    if child.StatusBar and CaptureLayout(child, true) and CaptureLayout(child.StatusBar) then
      child:ClearAllPoints()
      child:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", sx, 5 * sy)
      child:SetSize(innerWidth, innerHeight)
      child.StatusBar:SetSize(innerWidth, innerHeight)
      local fill = child.ExhaustionLevelFillBar
      if fill and child.ExhaustionTick and IsUsableObject(fill) then
        if not layoutStates[fill] then
          layoutStates[fill] = { fillHeight=fill:GetHeight(), tick=child.ExhaustionTick }
        end
        fill:SetHeight(innerHeight)
        SafeMethod(child.ExhaustionTick, "UpdateTickPosition")
      end
    end
  end
end

local function ApplyXPBars()
  if not Enabled("customizeXPBar") then RestoreStatusBars(); return end
  ResizeStatusContainer(_G.MainStatusTrackingBarContainer)
  ResizeStatusContainer(_G.SecondaryStatusTrackingBarContainer)
end

local function QueueStatusResize(container)
  if not domains.active or not layoutStates[container] or not Enabled("customizeXPBar") then return end
  core:Defer("blizzardUI.xpBars", 0, function()
    if not domains.active or not layoutStates[container] or not Enabled("customizeXPBar") then return end
    if InCombatLockdown() then pendingApply = true; return end
    ApplyXPBars()
  end, "blizzardUI")
end

local function WatchStatusContainer(container)
  if not container or statusHooks[container] or not IsUsableObject(container) then return end
  if type(container.ResizeContainerBars) == "function" then
    statusHooks[container] = pcall(hooksecurefunc, container, "ResizeContainerBars", QueueStatusResize)
  end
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

local function InstallHooks()
  if Enabled("chatLinkTooltips") and not hookFlags.chatEnter and type(ChatFrame_OnHyperlinkEnter) == "function" then
    hookFlags.chatEnter = pcall(hooksecurefunc, "ChatFrame_OnHyperlinkEnter", OnChatLinkEnter)
  end
  if Enabled("chatLinkTooltips") and not hookFlags.chatLeave and type(ChatFrame_OnHyperlinkLeave) == "function" then
    hookFlags.chatLeave = pcall(hooksecurefunc, "ChatFrame_OnHyperlinkLeave", OnChatLinkLeave)
  end
end

local function RestoreMinimapCoordinates()
  if minimapCoordinatesState == nil or not C_CVar or not C_CVar.SetCVar then return end
  C_CVar.SetCVar("minimapShowPlayerCoords", minimapCoordinatesState)
  minimapCoordinatesState = nil
end

local function ApplyMinimapCoordinates()
  if not C_CVar or not C_CVar.GetCVar or not C_CVar.SetCVar then return end
  local value = C_CVar.GetCVar("minimapShowPlayerCoords")
  if value == nil then return end -- Skip globals absent from this client.
  if minimapCoordinatesState == nil then minimapCoordinatesState = value end
  local desired = Enabled("hideMinimapCoordinates") and "0" or "1"
  if value ~= desired then C_CVar.SetCVar("minimapShowPlayerCoords", desired) end
end

local APPEARANCE_KEYS = {
  "alwaysShowAltPowerText", "cleanObjectiveTracker", "enhanceErrorText", "hideBagBar", "customizeXPBar", "hideMinimapCoordinates", "hideBossBanner", "hideEventToasts",
}

local function AppearanceEnabled()
  for _, key in ipairs(APPEARANCE_KEYS) do if Enabled(key) then return true end end
  return false
end

local function ApplyAll()
  if InCombatLockdown() then
    pendingApply = true
    -- Applying the last unchecked option still needs a combat-end event.
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  local wasPending = pendingApply
  pendingApply = false
  if wasPending and not AppearanceEnabled() then eventFrame:UnregisterEvent("PLAYER_REGEN_ENABLED") end
  RunFeature("errorText", ApplyErrorFrame)
  RunFeature("objectiveTracker", ApplyObjectiveTracker)
  RunFeature("bagBar", ApplyBagBar)
  RunFeature("bossBanner", ApplyBossBanner)
  RunFeature("eventToasts", ApplyEventToasts)
  if Enabled("customizeXPBar") then
    WatchStatusContainer(_G.MainStatusTrackingBarContainer)
    WatchStatusContainer(_G.SecondaryStatusTrackingBarContainer)
  end
  RunFeature("xpBars", ApplyXPBars)
  RunFeature("altPower", ApplyAltPower)
  RunFeature("minimapCoordinates", ApplyMinimapCoordinates)
end

local function QueueExpansionFilter(key, remaining)
  if not Enabled(key) then return end
  core:Defer("blizzardUI." .. key, 0, function()
    if not Enabled(key) then return end
    local filter = Enum and Enum.AuctionHouseFilter and Enum.AuctionHouseFilter.CurrentExpansionOnly
    if not filter then return end
    local auction = key == "currentExpansionAuctionHouse"
    local frame
    if auction then frame = _G.AuctionHouseFrame else frame = _G.ProfessionsCustomerOrdersFrame end
    if frame then
      local checked, shown = SafeMethod(frame, "IsShown")
      if checked and not shown then return end
    end
    local searchBar = frame and (auction and frame.SearchBar or frame.BrowseOrders and frame.BrowseOrders.SearchBar)
    local dropdown = searchBar and (auction and searchBar.FilterButton or searchBar.FilterDropdown)
    if auction and dropdown then
      local checked, filters = SafeMethod(dropdown, "GetFilters")
      if checked and type(filters) == "table" then
        if not filters[filter] then SafeMethod(dropdown, "ToggleFilter", filter) end
        return
      end
    elseif dropdown and type(dropdown.filters) == "table" then
      dropdown.filters[filter] = true
      SafeMethod(dropdown, "ValidateResetState")
      return
    end
    if remaining > 0 then QueueExpansionFilter(key, remaining - 1) end
  end, "blizzardUI")
end

local function DispatchEvent(_, event, ...)
  if not domains.active then return end
  if event == "AUCTION_HOUSE_SHOW" then QueueExpansionFilter("currentExpansionAuctionHouse", 3)
  elseif event == "CRAFTINGORDERS_SHOW_CUSTOMER" then QueueExpansionFilter("currentExpansionCraftingOrders", 3)
  elseif event == "AUCTION_HOUSE_CLOSED" then core:CancelDeferred("blizzardUI.currentExpansionAuctionHouse")
  elseif event == "PLAYER_REGEN_ENABLED" then if pendingApply then ApplyAll() end
  elseif event == "PLAYER_ENTERING_WORLD" then core:Defer("blizzardUI.apply", 0, function() if domains.active then ApplyAll() end end, "blizzardUI")
  elseif event == "ADDON_LOADED" then
    local addonName = ...
    if addonName == "Blizzard_ObjectiveTracker" or addonName == "Blizzard_ChatFrameBase"
      or addonName == "Blizzard_StatusTrackingBar" or addonName == "Blizzard_PlayerFrame" or addonName == "Blizzard_ActionBar"
      or (Enabled("hideBossBanner") and not hookFlags.bossBanner)
      or (Enabled("hideEventToasts") and (not _G.EventToastManagerFrame or not toastHooks[EventToastManagerFrame])) then
      core:Defer("blizzardUI.apply", 0, function() if domains.active then ApplyAll() end end, "blizzardUI")
    end
  end
end

eventFrame:SetScript("OnEvent",function(frame,event,...)
  local arguments={ n=select("#",...), ... }
  core:RunProtected("blizzardUI.event." .. tostring(event), "Blizzard UI event '" .. tostring(event) .. "'",function()
    DispatchEvent(frame,event,Unpack(arguments,1,arguments.n))
  end)
end)

local function RefreshEvents()
  eventFrame:UnregisterAllEvents()
  if not domains.active then return end
  if Enabled("currentExpansionAuctionHouse") then
    eventFrame:RegisterEvent("AUCTION_HOUSE_SHOW")
    eventFrame:RegisterEvent("AUCTION_HOUSE_CLOSED")
  end
  if Enabled("currentExpansionCraftingOrders") then
    eventFrame:RegisterEvent("CRAFTINGORDERS_SHOW_CUSTOMER")
  end
  local appearanceEnabled = AppearanceEnabled()
  if appearanceEnabled then
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("ADDON_LOADED")
  end
  if appearanceEnabled or pendingApply then eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED") end
end

domains:RegisterController("blizzardUI", {
  Initialize = function() wipe(reportedFeatureErrors); if Enabled("chatLinkTooltips") then InstallHooks() end; RefreshEvents(); ApplyAll() end,
  Apply = function() if Enabled("chatLinkTooltips") then InstallHooks() end; RefreshEvents(); ApplyAll() end,
  Disable = function()
    core:CancelDeferredOwner("blizzardUI")
    eventFrame:UnregisterAllEvents()
    pendingApply = false
    local restore = {
      ApplyErrorFrame, ApplyObjectiveTracker, ApplyBagBar, RestoreStatusBars, RestoreMinimapCoordinates, RestoreEventToasts,
      function() for _, frame in ipairs(AltPowerFrames()) do RestoreAltPower(frame) end end,
    }
    for _, operation in ipairs(restore) do pcall(operation) end
  end,
})
