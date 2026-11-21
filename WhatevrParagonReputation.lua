-- Show paragon reputation progress and pending-reward overlays.
local _, core = ...
core:RegisterDatabaseRootKey("account", "paragonReputation")

local PARAGON_COLOR = CreateColor(0, 0.5, 0.9)
local PARAGON_OVERLAY_COLOR = CreateColor(0.15, 0.65, 1)
local FALLBACK_STATUS_BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"

local hookInstalled = false
local loaderFrame
local active = false
local reportedEntries = setmetatable({}, { __mode = "k" })
local globalEntryErrorReported = false
local SafeMethod = assert(core.SafeMethod, "WhatevrOCD safe object helpers must load first")

local function GetDatabase()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.paragonReputation = type(WhatevrOCDDB.paragonReputation) == "table"
    and WhatevrOCDDB.paragonReputation or {}
  local db = WhatevrOCDDB.paragonReputation
  if type(db.enabled) ~= "boolean" then db.enabled = true end
  core:PruneDatabaseTable(db, { enabled=true })
  return db
end

local function HideOverlay(reputationBar)
  local overlay = reputationBar and reputationBar.WhatevrOCDParagonOverlay
  if overlay then SafeMethod(overlay, "Hide") end
end

local function ApplyStatusBarTexture(sourceBar, targetBar)
  local _, sourceTexture = SafeMethod(sourceBar, "GetStatusBarTexture")
  local _, sourceAtlas = SafeMethod(sourceTexture, "GetAtlas")
  if sourceAtlas then
    if not SafeMethod(targetBar, "SetStatusBarTexture", FALLBACK_STATUS_BAR_TEXTURE) then return false end
    local _, targetTexture = SafeMethod(targetBar, "GetStatusBarTexture")
    return SafeMethod(targetTexture, "SetAtlas", sourceAtlas, false)
  end

  local _, texture = SafeMethod(sourceTexture, "GetTexture")
  return SafeMethod(targetBar, "SetStatusBarTexture", texture or FALLBACK_STATUS_BAR_TEXTURE)
end

local function CreateBarOverlay(reputationBar)
  local overlay
  local succeeded = core:RunProtected("paragonReputation.overlay", "Paragon Reputation overlay", function()
    local candidate = CreateFrame("StatusBar", nil, reputationBar)
    overlay = candidate
    candidate:SetAllPoints(reputationBar)
    candidate:SetFrameLevel(reputationBar:GetFrameLevel())
    candidate:EnableMouse(false)
    assert(ApplyStatusBarTexture(reputationBar, candidate))
    candidate:SetStatusBarColor(PARAGON_OVERLAY_COLOR:GetRGB())

    local spark = candidate:CreateTexture(nil, "ARTWORK", nil, 1)
    spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    spark:SetPoint("CENTER", candidate:GetStatusBarTexture(), "RIGHT")
    spark:SetBlendMode("ADD")
    spark:SetSize(38, 38)
    spark:SetVertexColor(0.25, 0.75, 1)
    candidate.spark = spark
  end)
  if not succeeded then
    SafeMethod(overlay, "Hide")
    return nil
  end
  reputationBar.WhatevrOCDParagonOverlay = overlay
  return overlay
end

local function GetStoredRewardCount(hasRewardPending, paragonStorageLevel)
  if not hasRewardPending then return 0 end
  if type(paragonStorageLevel) == "number" and paragonStorageLevel > 0 then
    return math.floor(paragonStorageLevel)
  end
  return 1
end

local function FormatProgressText(progress, threshold, storedRewards, tooLowLevelForParagon)
  local progressText = HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(REPUTATION_PROGRESS_FORMAT:format(
    BreakUpLargeNumbers(progress),
    BreakUpLargeNumbers(threshold)
  ))
  if storedRewards > 0 then
    local rewardLabel = storedRewards == 1 and "reward stored" or "rewards stored"
    progressText = ("%s  |cff4dbdff%d %s|r"):format(progressText, storedRewards, rewardLabel)
    if tooLowLevelForParagon then
      progressText = progressText .. "  |cffaaaaaa(unavailable at current level)|r"
    end
  end
  return progressText
end

local function EnhanceReputationEntry(entry)
  local content = entry and entry.Content
  local reputationBar = content and content.ReputationBar
  if not reputationBar then return end

  if not active then
    HideOverlay(reputationBar)
    return
  end

  local factionID = entry.factionID
  if not factionID or not C_Reputation.IsFactionParagonForCurrentPlayer(factionID) then
    HideOverlay(reputationBar)
    return
  end

  local currentValue, threshold, _, hasRewardPending, tooLowLevelForParagon, paragonStorageLevel =
    C_Reputation.GetFactionParagonInfo(factionID)
  if type(currentValue) ~= "number" or type(threshold) ~= "number" or threshold <= 0 then
    HideOverlay(reputationBar)
    return
  end

  local progress = currentValue % threshold
  local storedRewards = GetStoredRewardCount(hasRewardPending, paragonStorageLevel)
  local baseValue = hasRewardPending and threshold or progress

  for _, method in ipairs({ "UpdateBarValues", "UpdateBarColor", "UpdateBarProgressText", "UpdateReputationStandingText", "TryShowReputationStandingText" }) do
    if type(reputationBar[method]) ~= "function" then return end
  end

  reputationBar:UpdateBarValues(0, threshold, baseValue)
  reputationBar:UpdateBarColor(PARAGON_COLOR)
  reputationBar:UpdateBarProgressText(FormatProgressText(progress, threshold, storedRewards, tooLowLevelForParagon))
  reputationBar:UpdateReputationStandingText("Paragon")
  reputationBar:TryShowReputationStandingText()

  if not hasRewardPending then
    HideOverlay(reputationBar)
    return
  end

  local overlay = reputationBar.WhatevrOCDParagonOverlay or CreateBarOverlay(reputationBar)
  if not overlay then return end
  ApplyStatusBarTexture(reputationBar, overlay)
  overlay:SetMinMaxValues(0, threshold)
  overlay:SetValue(progress)
  overlay.spark:SetShown(progress / threshold > 0.05)
  overlay:Show()
end

local function SafeEnhanceReputationEntry(entry)
  local succeeded, message = xpcall(function() EnhanceReputationEntry(entry) end, function(reason)
    return tostring(reason) .. (debugstack and ("\n" .. debugstack(2, 20, 20)) or "")
  end)
  if succeeded then
    if type(entry) == "table" then reportedEntries[entry] = nil else globalEntryErrorReported = false end
    return
  end
  local alreadyReported = type(entry) == "table" and reportedEntries[entry] or globalEntryErrorReported
  if alreadyReported then return end
  if type(entry) == "table" then reportedEntries[entry] = true else globalEntryErrorReported = true end
  local handler = geterrorhandler and geterrorhandler()
  if type(handler) == "function" then handler("WhatevrOCD Paragon Reputation entry failed: " .. tostring(message)) end
end

local function RefreshReputationFrame()
  local frame = _G.ReputationFrame
  if frame and type(frame.IsShown) == "function" and type(frame.Update) == "function" then
    local shown, isShown = pcall(frame.IsShown, frame)
    if shown and isShown then pcall(frame.Update, frame) end
  end
end

local function InstallHook()
  if hookInstalled then return true end
  local mixin = _G.ReputationEntryMixin
  if type(mixin) ~= "table" or type(mixin.Initialize) ~= "function" then return false end
  hookInstalled = pcall(hooksecurefunc, mixin, "Initialize", SafeEnhanceReputationEntry)
  if not hookInstalled then return false end
  if loaderFrame then loaderFrame:UnregisterAllEvents() end
  return true
end

local function WaitForReputationUI()
  if InstallHook() then return end
  loaderFrame = loaderFrame or CreateFrame("Frame")
  loaderFrame:RegisterEvent("ADDON_LOADED")
  loaderFrame:RegisterEvent("PLAYER_LOGIN")
  loaderFrame:SetScript("OnEvent", function()
    core:RunProtected("paragonReputation.loader", "Paragon Reputation loader", function()
      if InstallHook() then RefreshReputationFrame() end
    end)
  end)
end

local function SetRuntimeEnabled(value)
  active = value == true
  if active then WaitForReputationUI()
  elseif loaderFrame then loaderFrame:UnregisterAllEvents() end
  RefreshReputationFrame()
end

local function SetEnabled(value)
  local enabled = value == true
  GetDatabase().enabled = enabled
  SetRuntimeEnabled(enabled)
end

core:RegisterGeneralSetting({
  id = "WHATEVROCD_FEATURE_PARAGONREPUTATION",
  label = "Paragon Reputation",
  tooltip = "Enhances Paragon reputation bars. Applies immediately.",
  default = true,
  order = 50,
  settingsCategory = "blizzardUI",
  settingsSection = "XP and Reputation",
  get = function() return GetDatabase().enabled == true end,
  set = SetEnabled,
})

local module = {
  id = "paragonReputation",
  name = "Paragon Reputation",
  defaultEnabled = true,
  showInModules = false,
}

function module:OnEnable()
  SetRuntimeEnabled(GetDatabase().enabled)
end

function module:OnDisable()
  SetRuntimeEnabled(false)
end

core:RegisterModule(module.id, module)
