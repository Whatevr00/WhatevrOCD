-- Combat indicators, durability warnings, and readable or opaque healer-mana display.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrCombatIndicators.lua
local _, core = ...
local Unpack = unpack or table.unpack
local domains = assert(core.FeatureDomains, "WhatevrFeatureDomains.lua must load first")

local DEFAULTS = {
  mountableIndicator = false,
  mountScale = 2.6,
  mountAlpha = 1,
  mountHideInCombat = true,
  mountHideWhenMounted = true,
  spellCooldownIndicator = false,
  spellCooldownScale = 1,
  spellCooldownAlpha = 1,
  spellCooldownZoom = 0,
  spellCooldownSquare = false,
  spellCooldownBorder = 1,
  failedActionAlerts = false,
  failedDispelEnabled = true,
  failedDispelSound = "",
  alertScale = 1,
  alertAlpha = 1,
  alertFontName = "Friz Quadrata TT",
  alertFontSize = 20,
  alertFontFlags = "OUTLINE",
  editLayouts = {},
  mountIndicatorPoint = "BOTTOM",
  mountIndicatorRelativePoint = "BOTTOM",
  mountIndicatorX = -127,
  mountIndicatorY = 80,
  cooldownIndicatorPoint = "CENTER",
  cooldownIndicatorRelativePoint = "CENTER",
  cooldownIndicatorX = -69,
  cooldownIndicatorY = 26,
  alertPoint = "CENTER",
  alertRelativePoint = "CENTER",
  alertX = 0,
  alertY = 150,
}

domains:RegisterDomain("combatIndicators", "combatIndicators", DEFAULTS)

local eventFrame = CreateFrame("Frame")
local mountFrame, cooldownFrame, alertFrame
local editMode = { active = false, registered = false, frames = {}, selected = nil }
local spellThrottle = {}
local alertToken = 0
local dispelCooldownProbe
local ROUND_MASK_TEXTURE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

local VALID_POINTS = { TOPLEFT=true, TOP=true, TOPRIGHT=true, LEFT=true, CENTER=true, RIGHT=true, BOTTOMLEFT=true, BOTTOM=true, BOTTOMRIGHT=true }
local DISPELS = {
  [475]=true, [527]=true, [2782]=true, [4987]=true, [51886]=true, [77130]=true, [88423]=true, [115450]=true,
  [218164]=true, [213634]=true, [213644]=true, [360823]=true, [365585]=true, [374251]=true,
}
local IGNORED_COOLDOWN_SPELLS = { [1292641]=true, [372608]=true, [372610]=true }

local function Enabled(key)
  return domains:IsEnabled("combatIndicators", key)
end

local function AnyIndicatorEnabled()
  return Enabled("mountableIndicator") or Enabled("spellCooldownIndicator")
    or Enabled("failedActionAlerts")
end

local function CurrentLayoutKey()
  if C_EditMode and C_EditMode.GetLayouts then
    local ok, info = pcall(C_EditMode.GetLayouts)
    if ok and type(info) == "table" and info.activeLayout then return tostring(info.activeLayout) end
  end
  return "default"
end

local function LayoutTable(create)
  local database = domains.combatIndicators
  if not database then return end
  local layouts = rawget(database, "editLayouts")
  if type(layouts) ~= "table" and create then layouts = {}; rawset(database, "editLayouts", layouts) end
  if type(layouts) ~= "table" then return end
  local key = CurrentLayoutKey()
  local layout = layouts[key]
  if type(layout) ~= "table" and create then layout = {}; layouts[key] = layout end
  return layout
end

local function ApplyFramePosition(entry)
  local frame = entry.frame
  local layout = LayoutTable(false)
  local saved = layout and layout[entry.id]
  local point = saved and saved.point or domains:Get("combatIndicators", entry.pointPrefix .. "Point")
  local relativePoint = saved and saved.relativePoint or domains:Get("combatIndicators", entry.pointPrefix .. "RelativePoint")
  local x = saved and saved.x or domains:Get("combatIndicators", entry.pointPrefix .. "X")
  local y = saved and saved.y or domains:Get("combatIndicators", entry.pointPrefix .. "Y")
  if not VALID_POINTS[point] then point = "CENTER" end
  if not VALID_POINTS[relativePoint] then relativePoint = point end
  frame:ClearAllPoints()
  frame:SetPoint(point, UIParent, relativePoint, tonumber(x) or 0, tonumber(y) or 0)
end

local function SaveFramePosition(entry)
  local point, relativeTo, relativePoint, x, y = entry.frame:GetPoint(1)
  if not VALID_POINTS[point] or not VALID_POINTS[relativePoint] or (relativeTo and relativeTo ~= UIParent) then return end
  local layout = LayoutTable(true)
  layout[entry.id] = { point=point, relativePoint=relativePoint, x=x, y=y }
end

local function AddDialogButton(dialog, label, x, y, width, callback)
  local button = CreateFrame("Button", nil, dialog, "SharedButtonTemplate")
  button:SetSize(width or 92, 22)
  button:SetPoint("TOPLEFT", x, y)
  button:SetText(label)
  button:SetScript("OnClick", callback)
  return button
end

local function CreateEditDialog()
  if editMode.dialog then return editMode.dialog end
  local dialog = CreateFrame("Frame", "WhatevrOCDEditModeControls", UIParent)
  dialog:SetSize(250, 155)
  dialog:SetPoint("CENTER", UIParent, "CENTER", 360, 0)
  dialog:SetFrameStrata("DIALOG")
  dialog.Border = CreateFrame("Frame", nil, dialog, "DialogBorderTranslucentTemplate")
  dialog.Border:SetAllPoints()
  dialog.title = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  dialog.title:SetPoint("TOP", 0, -12)
  dialog.help = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  dialog.help:SetPoint("TOP", dialog.title, "BOTTOM", 0, -7)
  dialog.help:SetText("Drag the highlighted frame to move it.")
  AddDialogButton(dialog, "Scale -", 20, -62, 92, function()
    local entry = editMode.selected
    if not entry then return end
    local value = math.max(0.5, domains:Get("combatIndicators", entry.scaleKey) - 0.1)
    domains:Set("combatIndicators", entry.scaleKey, value); entry.frame:SetScale(value)
  end)
  AddDialogButton(dialog, "Scale +", 138, -62, 92, function()
    local entry = editMode.selected
    if not entry then return end
    local value = math.min(3, domains:Get("combatIndicators", entry.scaleKey) + 0.1)
    domains:Set("combatIndicators", entry.scaleKey, value); entry.frame:SetScale(value)
  end)
  AddDialogButton(dialog, "Alpha -", 20, -91, 92, function()
    local entry = editMode.selected
    if not entry then return end
    local value = math.max(0.1, domains:Get("combatIndicators", entry.alphaKey) - 0.1)
    domains:Set("combatIndicators", entry.alphaKey, value); entry.frame:SetAlpha(value)
  end)
  AddDialogButton(dialog, "Alpha +", 138, -91, 92, function()
    local entry = editMode.selected
    if not entry then return end
    local value = math.min(1, domains:Get("combatIndicators", entry.alphaKey) + 0.1)
    domains:Set("combatIndicators", entry.alphaKey, value); entry.frame:SetAlpha(value)
  end)
  dialog:Hide()
  editMode.dialog = dialog
  return dialog
end

local function SelectEditFrame(entry)
  editMode.selected = entry
  for _, candidate in ipairs(editMode.frames) do candidate.selection:SetBackdropBorderColor(candidate == entry and 1 or 0.4, candidate == entry and 0.82 or 0.7, 0, 1) end
  local dialog = CreateEditDialog()
  dialog.title:SetText(entry.label)
  dialog:Show()
end

local function RegisterEditableFrame(frame, definition)
  local entry = {
    frame=frame, id=definition.id, label=definition.label, enabledKey=definition.enabledKey,
    scaleKey=definition.scaleKey, alphaKey=definition.alphaKey, pointPrefix=definition.pointPrefix,
  }
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(false)
  local selection = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  selection:SetPoint("TOPLEFT", -3, 3)
  selection:SetPoint("BOTTOMRIGHT", 3, -3)
  selection:SetFrameLevel(frame:GetFrameLevel() + 20)
  selection:SetBackdrop({ edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=1 })
  selection:SetBackdropBorderColor(1, 0.82, 0, 1)
  selection:EnableMouse(false)
  selection:Hide()
  entry.selection = selection
  frame:SetScript("OnMouseDown", function(_, button) if editMode.active and button == "LeftButton" then SelectEditFrame(entry) end end)
  frame:SetScript("OnDragStart", function(self) if editMode.active and not InCombatLockdown() then SelectEditFrame(entry); self:StartMoving() end end)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SaveFramePosition(entry) end)
  editMode.frames[#editMode.frames + 1] = entry
  ApplyFramePosition(entry)
  return entry
end

local function SetEditMode(active)
  if not AnyIndicatorEnabled() then active = false end
  editMode.active = active == true
  if not editMode.active and editMode.dialog then editMode.dialog:Hide() end
  editMode.selected = nil
  for _, entry in ipairs(editMode.frames) do
    ApplyFramePosition(entry)
    entry.frame:SetScale(domains:Get("combatIndicators", entry.scaleKey))
    entry.frame:SetAlpha(domains:Get("combatIndicators", entry.alphaKey))
    entry.frame:EnableMouse(editMode.active)
    if editMode.active then entry.frame:RegisterForDrag("LeftButton") else entry.frame:RegisterForDrag() end
    entry.selection:SetShown(editMode.active and Enabled(entry.enabledKey))
    if editMode.active and Enabled(entry.enabledKey) then entry.frame:Show() end
  end
  if not editMode.active and domains.active and AnyIndicatorEnabled() then domains:Apply("combatIndicators") end
end

local function RegisterEditModeCallbacks()
  editMode.hooks = editMode.hooks or {}
  local hooks = editMode.hooks
  if EventRegistry and EventRegistry.RegisterCallback then
    if not hooks.enter then
      hooks.enter = pcall(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Enter", function()
        if domains.active then pcall(SetEditMode, true) end
      end, "WhatevrOCDIndicators")
    end
    if not hooks.exit then
      hooks.exit = pcall(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Exit", function()
        if domains.active then pcall(SetEditMode, false) end
      end, "WhatevrOCDIndicators")
    end
  end
  if _G.EditModeManagerFrame then
    if not hooks.show and type(EditModeManagerFrame.HookScript) == "function" then
      hooks.show = pcall(EditModeManagerFrame.HookScript, EditModeManagerFrame, "OnShow", function()
        if domains.active then pcall(SetEditMode, true) end
      end)
    end
    if not hooks.hide and type(EditModeManagerFrame.HookScript) == "function" then
      hooks.hide = pcall(EditModeManagerFrame.HookScript, EditModeManagerFrame, "OnHide", function()
        if domains.active then pcall(SetEditMode, false) end
      end)
    end
  end
  editMode.registered = hooks.enter and hooks.exit and hooks.show and hooks.hide
end

local function CreateMountFrame()
  if mountFrame then return end
  mountFrame = CreateFrame("Frame", "WhatevrOCDMountableIndicator", UIParent)
  mountFrame:SetSize(32, 32)
  local icon = mountFrame:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints(); icon:SetAtlas("Fyrakk-Flying-Icon", true); icon:SetVertexColor(1, 210/255, 0, 1)
  RegisterEditableFrame(mountFrame, { id="mount", label="Mountable Indicator", enabledKey="mountableIndicator", scaleKey="mountScale", alphaKey="mountAlpha", pointPrefix="mountIndicator" })
  mountFrame:Hide()
end

local function RefreshMount()
  CreateMountFrame()
  mountFrame:SetScale(domains:Get("combatIndicators", "mountScale")); mountFrame:SetAlpha(domains:Get("combatIndicators", "mountAlpha"))
  if editMode.active then mountFrame:SetShown(Enabled("mountableIndicator")); return end
  if not Enabled("mountableIndicator") then mountFrame:Hide(); return end
  local usable = C_Spell and C_Spell.IsSpellUsable and C_Spell.IsSpellUsable(23214)
  if issecretvalue(usable) then usable = false end
  if domains:Get("combatIndicators", "mountHideInCombat") and InCombatLockdown() then usable = false end
  local form = GetShapeshiftFormID and GetShapeshiftFormID()
  if domains:Get("combatIndicators", "mountHideWhenMounted") and (IsMounted() or form == 27 or form == 29) then usable = false end
  mountFrame:SetShown(usable == true)
end

local function ApplyCooldownStyle()
  if not cooldownFrame then return end
  local square = domains:Get("combatIndicators", "spellCooldownSquare")
  local border = math.max(1, math.min(6, domains:Get("combatIndicators", "spellCooldownBorder")))
  local zoom = math.max(0, math.min(0.5, domains:Get("combatIndicators", "spellCooldownZoom"))) / 2
  cooldownFrame.icon:SetTexCoord(zoom, 1-zoom, zoom, 1-zoom)
  cooldownFrame:SetBackdrop({ edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=square and border or 0 })
  cooldownFrame:SetBackdropBorderColor(0, 0, 0, square and 1 or 0)
  cooldownFrame.overlay:SetAlpha(square and 0 or 1)
  cooldownFrame.cooldown:ClearAllPoints()
  if square then
    cooldownFrame.mask:SetTexture("Interface\\Buttons\\WHITE8X8"); cooldownFrame.mask:Show()
    cooldownFrame.cooldown:SetPoint("TOPLEFT",cooldownFrame,"TOPLEFT",border,-border)
    cooldownFrame.cooldown:SetPoint("BOTTOMRIGHT",cooldownFrame,"BOTTOMRIGHT",-border,border)
    cooldownFrame.cooldown:SetSwipeTexture("Interface\\Buttons\\WHITE8X8")
  else
    cooldownFrame.mask:SetTexture(ROUND_MASK_TEXTURE); cooldownFrame.mask:Show()
    cooldownFrame.cooldown:SetAllPoints(cooldownFrame)
    cooldownFrame.cooldown:SetSwipeTexture(ROUND_MASK_TEXTURE)
  end
end

local function CreateCooldownFrame()
  if cooldownFrame then return end
  cooldownFrame = CreateFrame("Frame", "WhatevrOCDSpellCooldownIndicator", UIParent, "BackdropTemplate")
  cooldownFrame:SetSize(30, 30)
  cooldownFrame.icon = cooldownFrame:CreateTexture(nil, "ARTWORK"); cooldownFrame.icon:SetAllPoints()
  cooldownFrame.mask = cooldownFrame:CreateMaskTexture(); cooldownFrame.mask:SetAllPoints(cooldownFrame.icon); cooldownFrame.mask:SetTexture(ROUND_MASK_TEXTURE)
  cooldownFrame.icon:AddMaskTexture(cooldownFrame.mask)
  cooldownFrame.overlay = cooldownFrame:CreateTexture(nil, "OVERLAY", nil, 4)
  cooldownFrame.overlay:SetAtlas("UI-HUD-CoolDownManager-IconOverlay"); cooldownFrame.overlay:SetSize(45,45); cooldownFrame.overlay:SetPoint("CENTER")
  cooldownFrame.cooldown = CreateFrame("Cooldown", nil, cooldownFrame, "CooldownFrameTemplate")
  cooldownFrame.cooldown:SetAllPoints(); cooldownFrame.cooldown:SetDrawEdge(false); cooldownFrame.cooldown:SetDrawSwipe(true); cooldownFrame.cooldown:SetDrawBling(false)
  cooldownFrame.fade = cooldownFrame:CreateAnimationGroup()
  local animation = cooldownFrame.fade:CreateAnimation("Alpha")
  animation:SetFromAlpha(1); animation:SetToAlpha(0); animation:SetDuration(1); animation:SetStartDelay(0.3); animation:SetSmoothing("IN")
  cooldownFrame.fade:SetScript("OnFinished", function() cooldownFrame.pulseActive=false; if not editMode.active then cooldownFrame:Hide() end end)
  RegisterEditableFrame(cooldownFrame, { id="spellCooldown", label="Spell on Cooldown", enabledKey="spellCooldownIndicator", scaleKey="spellCooldownScale", alphaKey="spellCooldownAlpha", pointPrefix="cooldownIndicator" })
  ApplyCooldownStyle(); cooldownFrame:Hide()
end

local function ShowCooldown(spellID)
  if not Enabled("spellCooldownIndicator") or issecretvalue(spellID) or not spellID or IGNORED_COOLDOWN_SPELLS[spellID] then return end
  local now = GetTime()
  if spellThrottle[spellID] and now - spellThrottle[spellID] < 0.5 then return end
  spellThrottle[spellID] = now
  local cooldown = C_Spell and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(spellID)
  if not cooldown or issecretvalue(cooldown.isOnGCD) or issecretvalue(cooldown.isActive)
    or cooldown.isOnGCD or not cooldown.isActive then return end
  local info = C_Spell.GetSpellInfo(spellID)
  if not info or not info.iconID then return end
  CreateCooldownFrame(); ApplyCooldownStyle()
  cooldownFrame.fade:Stop(); cooldownFrame:SetAlpha(domains:Get("combatIndicators", "spellCooldownAlpha")); cooldownFrame:SetScale(domains:Get("combatIndicators", "spellCooldownScale"))
  cooldownFrame.icon:SetTexture(info.iconID); cooldownFrame.pulseActive=true; cooldownFrame:Show()
  local duration = C_Spell.GetSpellCooldownDuration and C_Spell.GetSpellCooldownDuration(spellID)
  if duration and cooldownFrame.cooldown.SetCooldownFromDurationObject then cooldownFrame.cooldown:SetCooldownFromDurationObject(duration)
  elseif not issecretvalue(cooldown.startTime) and not issecretvalue(cooldown.duration) and cooldown.startTime and cooldown.duration then
    cooldownFrame.cooldown:SetCooldown(cooldown.startTime, cooldown.duration, issecretvalue(cooldown.modRate) and 1 or cooldown.modRate or 1)
  end
  cooldownFrame.fade:Play()
end

local function DispelStartedCooldown(spellID)
  if not C_Spell or not C_Spell.GetSpellCooldownDuration then return nil end
  local duration = C_Spell.GetSpellCooldownDuration(spellID, true)
  if issecretvalue(duration) or not duration then return nil end
  if not dispelCooldownProbe then
    dispelCooldownProbe = CreateFrame("Cooldown", nil, UIParent, "CooldownFrameTemplate")
    dispelCooldownProbe:SetSize(1,1); dispelCooldownProbe:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",0,-100)
  end
  local succeeded = pcall(dispelCooldownProbe.SetCooldownFromDurationObject, dispelCooldownProbe, duration)
  if not succeeded then return nil end
  local shown = dispelCooldownProbe:IsShown()
  if not issecretvalue(shown) then return shown end
end

local function ApplyAlertFont()
  if not alertFrame then return end
  local font = STANDARD_TEXT_FONT
  local lsm = _G.LibStub and LibStub("LibSharedMedia-3.0", true)
  if lsm then font = lsm:Fetch("font", domains:Get("combatIndicators", "alertFontName"), true) or font end
  alertFrame.text:SetFont(font, domains:Get("combatIndicators", "alertFontSize"), domains:Get("combatIndicators", "alertFontFlags"))
end

local function CreateAlertFrame()
  if alertFrame then return end
  alertFrame = CreateFrame("Frame", "WhatevrOCDActionAlert", UIParent)
  alertFrame:SetSize(360, 40)
  alertFrame.text = alertFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge"); alertFrame.text:SetPoint("CENTER"); alertFrame.text:SetTextColor(1,0.1,0.1)
  alertFrame.fade = alertFrame:CreateAnimationGroup()
  local animation = alertFrame.fade:CreateAnimation("Alpha"); animation:SetFromAlpha(1); animation:SetToAlpha(0); animation:SetDuration(0.4)
  alertFrame.fade:SetToFinalAlpha(true); alertFrame.fade:SetScript("OnFinished", function() if not editMode.active then alertFrame:Hide() end end)
  RegisterEditableFrame(alertFrame, { id="alerts", label="Failed Dispel Alerts", enabledKey="failedActionAlerts", scaleKey="alertScale", alphaKey="alertAlpha", pointPrefix="alert" })
  ApplyAlertFont(); alertFrame:Hide()
end

local function PlayConfiguredSound(name)
  if not name or name == "" then return end
  if name == "Raid Warning" and SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING,"Master"); return end
  if name == "Ready Check" and SOUNDKIT and SOUNDKIT.READY_CHECK then PlaySound(SOUNDKIT.READY_CHECK,"Master"); return end
  local lsm = _G.LibStub and LibStub("LibSharedMedia-3.0", true)
  local file = lsm and lsm:Fetch("sound", name, true)
  if file then PlaySoundFile(file, "Master") end
end

local function ShowAlert(text, sound)
  if not Enabled("failedActionAlerts") then return end
  CreateAlertFrame(); ApplyAlertFont(); alertFrame.fade:Stop()
  alertFrame:SetScale(domains:Get("combatIndicators", "alertScale")); alertFrame:SetAlpha(domains:Get("combatIndicators", "alertAlpha"))
  alertFrame.text:SetText(text); alertFrame:Show(); PlayConfiguredSound(sound)
  alertToken = alertToken + 1
  local token = alertToken
  core:CancelDeferred("combatIndicators.alertFade")
  core:Defer("combatIndicators.alertFade", 2, function()
    if alertToken == token and alertFrame and alertFrame:IsShown() and not editMode.active then alertFrame.fade:Play() end
  end, "combatIndicators")
end

local function IsTracked(collection, spellID)
  if collection[spellID] then return true end
  local base = C_Spell and C_Spell.GetBaseSpell and C_Spell.GetBaseSpell(spellID)
  return base and collection[base] or false
end

local function HandleSuccessfulCast(unit, spellID)
  if (unit ~= "player" and unit ~= "pet") or issecretvalue(spellID) or not spellID then return end
  if Enabled("spellCooldownIndicator") then spellThrottle[spellID] = GetTime() end
  if not Enabled("failedActionAlerts") then return end
  if domains:Get("combatIndicators", "failedDispelEnabled") and IsTracked(DISPELS, spellID) then
    local attempts = 0
    local deferKey = "combatIndicators.dispel." .. tostring(spellID)
    local function VerifyDispel()
      if not domains.active or not Enabled("failedActionAlerts") then return end
      -- Only a readable false can count toward a failed dispel.
      if DispelStartedCooldown(spellID) ~= false then return end
      attempts = attempts + 1
      if attempts < 3 then core:Defer(deferKey, 0.05, VerifyDispel, "combatIndicators"); return end
      ShowAlert("DISPEL FAILED", domains:Get("combatIndicators", "failedDispelSound"))
    end
    core:Defer(deferKey, 0.1, VerifyDispel, "combatIndicators")
  end
end

local function ApplyAll()
  if AnyIndicatorEnabled() then RegisterEditModeCallbacks() end
  if Enabled("mountableIndicator") then CreateMountFrame() end
  if Enabled("spellCooldownIndicator") then CreateCooldownFrame() end
  if Enabled("failedActionAlerts") then CreateAlertFrame() end
  if mountFrame then RefreshMount() end
  if cooldownFrame then
    ApplyCooldownStyle()
    cooldownFrame:SetScale(domains:Get("combatIndicators","spellCooldownScale"))
    cooldownFrame:SetAlpha(domains:Get("combatIndicators","spellCooldownAlpha"))
  end
  if alertFrame then
    ApplyAlertFont()
    alertFrame:SetScale(domains:Get("combatIndicators","alertScale"))
    alertFrame:SetAlpha(domains:Get("combatIndicators","alertAlpha"))
  end
  if editMode.active then SetEditMode(true) end
  if not editMode.active then
    if cooldownFrame and not cooldownFrame.pulseActive then cooldownFrame:Hide() end
    if alertFrame and not Enabled("failedActionAlerts") then alertFrame:Hide() end
    if mountFrame and not Enabled("mountableIndicator") then mountFrame:Hide() end
  end
end

local function DispatchEvent(_, event, ...)
  if not domains.active then return end
  if event=="UNIT_SPELLCAST_FAILED" then local unit,_,spellID=...; if unit=="player" then ShowCooldown(spellID) end
  elseif event=="UNIT_SPELLCAST_SUCCEEDED" then local unit,_,spellID=...; HandleSuccessfulCast(unit,spellID)
  elseif event=="ADDON_LOADED" then local addon=...; if addon=="Blizzard_EditMode" then RegisterEditModeCallbacks() end
  else RefreshMount() end
end

eventFrame:SetScript("OnEvent",function(frame,event,...)
  local arguments={ n=select("#",...), ... }
  core:RunProtected("combatIndicators.event." .. tostring(event), "Combat Indicators event '" .. tostring(event) .. "'",function()
    DispatchEvent(frame,event,Unpack(arguments,1,arguments.n))
  end)
end)

local function RefreshEvents()
  eventFrame:UnregisterAllEvents()
  if not domains.active then return end
  local cooldownEnabled=Enabled("spellCooldownIndicator")
  local alertsEnabled=Enabled("failedActionAlerts")
  local mountEnabled=Enabled("mountableIndicator")
  if cooldownEnabled then eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED","player") end
  if cooldownEnabled or alertsEnabled then eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED","player","pet") end
  if mountEnabled then
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED","MOUNT_JOURNAL_USABILITY_CHANGED","PLAYER_MOUNT_DISPLAY_CHANGED","UPDATE_SHAPESHIFT_FORM"}) do
      eventFrame:RegisterEvent(event)
    end
  end
  if cooldownEnabled or alertsEnabled or mountEnabled then eventFrame:RegisterEvent("ADDON_LOADED") end
end

domains:RegisterController("combatIndicators",{
  Initialize=function() RefreshEvents(); ApplyAll() end,
  Apply=function() RefreshEvents(); ApplyAll() end,
  Disable=function() core:CancelDeferredOwner("combatIndicators"); eventFrame:UnregisterAllEvents(); alertToken=alertToken+1; if mountFrame then mountFrame:Hide() end; if cooldownFrame then cooldownFrame.fade:Stop(); cooldownFrame:Hide() end; if alertFrame then alertFrame.fade:Stop(); alertFrame:Hide() end end,
})
-- END FEATURE: WhatevrCombatIndicators.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrDurabilityWarning.lua
-- Durability warning behavior adapted from EnhanceQoL's ItemInventory settings;
-- this section manages the warning frame and its events.
local _,core=...
local domains=assert(core.FeatureDomains)
local Read,Method=core.SafeCallValues,core.SafeMethod
local Warning={}
core.DurabilityWarning=Warning
domains:RegisterDomain("durabilityWarning","durabilityWarning",{
  enabled=true,threshold=20,blink=true,blinkRate=0.7,font="Friz Quadrata TT",fontSize=32,fontFlags="OUTLINE",
  red=1,green=0.1,blue=0.1,alpha=1,point="TOP",relativePoint="TOP",x=19,y=-240,
  readyCheck=false,readyThreshold=40,readyDuration=12,
})
local events=CreateFrame("Frame")
local preview,readyUntil=false,0
local callbacks={}
local points={TOPLEFT=true,TOP=true,TOPRIGHT=true,LEFT=true,CENTER=true,RIGHT=true,BOTTOMLEFT=true,BOTTOM=true,BOTTOMRIGHT=true}
local function Get(key) return domains:Get("durabilityWarning",key) end
local function Enabled() return domains:IsEnabled("durabilityWarning","enabled") end
local function Number(key,low,high)
  local value=tonumber(Get(key))
  if not value or value~=value then value=domains.definitions.durabilityWarning.defaults[key] end
  return math.max(low,math.min(high,value))
end
local function Indestructible(link)
  if type(link)~="string" then return false end
  local item=link:match("item:([^|]+)")
  if not item then return false end
  local fields={}
  for value in (item..":"):gmatch("(.-):") do fields[#fields+1]=value end
  local count=math.min(100,tonumber(fields[13]) or 0)
  for index=14,13+count do if tonumber(fields[index])==43 then return true end end
  return false
end
local function Durability()
  if Read(PlayerIsTimerunning)==true then return 100 end
  local current,total=0,0
  for slot=1,19 do
    local link=Read(GetInventoryItemLink,"player",slot)
    if link and not Indestructible(link) then
      local value,maximum=Read(GetInventoryItemDurability,slot)
      if type(value)=="number" and type(maximum)=="number" and maximum>0 and value>=0 then
        current=current+math.min(value,maximum);total=total+maximum
      end
    end
  end
  if total<=0 then return 100 end
  return math.floor(current/total*100+0.5)
end
local function Stop()
  if Warning.frame then
    Warning.frame:SetScript("OnUpdate",nil);Warning.frame:StopMovingOrSizing()
    Warning.frame:EnableMouse(false);Warning.frame:RegisterForDrag()
    Warning.frame:SetAlpha(1);Warning.frame:Hide()
  end
end
local function EnsureFrame()
  if Warning.frame then return Warning.frame end
  local frame=CreateFrame("Frame","WhatevrOCD_DurabilityWarning",UIParent)
  frame:SetFrameStrata("HIGH");frame:SetClampedToScreen(true);frame:SetMovable(true)
  frame.text=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightLarge")
  frame.text:SetPoint("CENTER",frame,"CENTER",0,0)
  frame.text:SetJustifyH("CENTER");frame.text:SetJustifyV("MIDDLE")
  frame:SetScript("OnDragStart",function(self) if preview and Enabled() and not InCombatLockdown() then self:StartMoving() end end)
  frame:SetScript("OnDragStop",function(self)
    self:StopMovingOrSizing()
    if not Enabled() then return end
    local ok,point,relative,relativePoint,x,y=Method(self,"GetPoint",1)
    if ok and (relative==UIParent or relative==nil) and points[point] and points[relativePoint] and type(x)=="number" and type(y)=="number" then
      for key,value in pairs({point=point,relativePoint=relativePoint,x=x,y=y}) do domains:Set("durabilityWarning",key,value) end
    end
  end)
  Warning.frame=frame
  return frame
end
local function Blink(frame)
  local rate=Number("blinkRate",0.1,5)
  local hold=math.min(0.12,rate*0.1)
  local elapsed=(Read(GetTime) or 0)%rate
  local value=1
  if elapsed>hold then value=0.25+0.75*(0.5+0.5*math.cos((elapsed-hold)/(rate-hold)*math.pi*2)) end
  frame:SetAlpha(value)
end
local function Refresh()
  if not Enabled() then Stop();return end
  local percent=Durability()
  Warning.percent=percent
  local ready=Get("readyCheck")==true and (Read(GetTime) or 0)<readyUntil and percent<=Number("readyThreshold",0,100)
  if not preview and (Read(PlayerIsTimerunning)==true or percent>Number("threshold",0,100) and not ready) then Stop();return end
  local frame=EnsureFrame()
  local font=STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
  if LibStub then
    local ok,lib=pcall(LibStub,"LibSharedMedia-3.0",true)
    if ok and lib then font=Read(lib.Fetch,lib,"font",Get("font"),true) or font end
  end
  frame.text:SetFont(font,Number("fontSize",8,96),Get("fontFlags"))
  frame.text:SetTextColor(Number("red",0,1),Number("green",0,1),Number("blue",0,1),Number("alpha",0,1))
  frame.text:SetText(("%d%% Durability"):format(percent))
  frame:SetSize(math.max(1,(Read(frame.text.GetStringWidth,frame.text) or 236)+24),math.max(1,(Read(frame.text.GetStringHeight,frame.text) or 32)+16))
  frame:ClearAllPoints()
  local point,relative=Get("point"),Get("relativePoint")
  frame:SetPoint(points[point] and point or "TOP",UIParent,points[relative] and relative or "TOP",Number("x",-4000,4000),Number("y",-4000,4000))
  frame:EnableMouse(preview)
  if preview then frame:RegisterForDrag("LeftButton") else frame:RegisterForDrag() end
  frame:Show()
  if Get("blink")==true then
    Blink(frame)
    local elapsed=0
    frame:SetScript("OnUpdate",function(self,delta)
      elapsed=elapsed+delta
      if elapsed>=1/30 then elapsed=0;Blink(self) end
    end)
  else frame:SetScript("OnUpdate",nil);frame:SetAlpha(1) end
end
Warning.Refresh=Refresh
local function Queue()
  core:Defer("durabilityWarning.refresh",0,function() core:RunProtected("durabilityWarning.refresh","Durability warning",Refresh) end,"durabilityWarning")
end
local function RegisterEditMode()
  if not EventRegistry or not EventRegistry.RegisterCallback then return end
  for _,definition in ipairs({{event="EditMode.Enter",active=true},{event="EditMode.Exit",active=false}}) do
    if not callbacks[definition.event] then
      callbacks[definition.event]=pcall(EventRegistry.RegisterCallback,EventRegistry,definition.event,function()
        if not Enabled() then return end
        preview=definition.active;Queue()
      end,Warning)
    end
  end
end
local function Disable()
  events:UnregisterAllEvents();core:CancelDeferredOwner("durabilityWarning")
  preview,readyUntil=false,0;Stop()
end
local function Apply()
  if not Enabled() then Disable();return end
  events:UnregisterAllEvents()
  for _,event in ipairs({"PLAYER_ENTERING_WORLD","UPDATE_INVENTORY_DURABILITY","PLAYER_EQUIPMENT_CHANGED","ADDON_LOADED"}) do events:RegisterEvent(event) end
  if Get("readyCheck")==true then events:RegisterEvent("READY_CHECK") else readyUntil=0;core:CancelDeferred("durabilityWarning.readyEnd") end
  RegisterEditMode()
  local _,editing=Method(_G.EditModeManagerFrame,"IsShown")
  if editing~=nil then preview=editing==true end
  Refresh()
end
events:SetScript("OnEvent",function(_,event,argument)
  if not Enabled() then return end
  if event=="ADDON_LOADED" then if argument=="Blizzard_EditMode" then RegisterEditMode() end;return end
  if event=="READY_CHECK" then
    local duration=Number("readyDuration",1,60)
    readyUntil=(Read(GetTime) or 0)+duration
    core:Defer("durabilityWarning.readyEnd",duration,function() readyUntil=0;Queue() end,"durabilityWarning")
  end
  Queue()
end)
domains:RegisterController("durabilityWarning",{Initialize=Apply,Apply=Apply,Disable=Disable})
-- END FEATURE: WhatevrDurabilityWarning.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrHealerMana.lua
-- Healer mana presentation adapted from EnhanceQoL's GroupTools; this section
-- registers and tears down its own display lifecycle.
local _,core=...
local domains=assert(core.FeatureDomains)
local Read,Method,F=core.SafeCallValues,core.SafeMethod,core.SafeFieldValue
local IsSecret=issecretvalue or function() return false end
local Mana={}
core.HealerMana=Mana
domains:RegisterDomain("healerMana","healerMana",{
  enabled=true,dungeons=true,raids=false,showName=true,growUp=false,alignment="LEFT",width=220,
  font="Friz Quadrata TT",fontSize=14,fontFlags="OUTLINE",strata="MEDIUM",red=1,green=1,blue=1,alpha=1,
  point="LEFT",relativePoint="LEFT",x=396,y=-55,
})
local events=CreateFrame("Frame")
local preview=false
local tracked,callbacks={},{}
local powerEvents={"UNIT_POWER_UPDATE","UNIT_DISPLAYPOWER","UNIT_MAXPOWER"}
local points={TOPLEFT=true,TOP=true,TOPRIGHT=true,LEFT=true,CENTER=true,RIGHT=true,BOTTOMLEFT=true,BOTTOM=true,BOTTOMRIGHT=true}
local strata={BACKGROUND=true,LOW=true,MEDIUM=true,HIGH=true,DIALOG=true,FULLSCREEN=true,FULLSCREEN_DIALOG=true,TOOLTIP=true}
local function Get(key) return domains:Get("healerMana",key) end
local function Enabled() return domains:IsEnabled("healerMana","enabled") end
local function Number(key,low,high)
  local value=tonumber(Get(key))
  if not value or value~=value then value=domains.definitions.healerMana.defaults[key] end
  return math.max(low,math.min(high,value))
end
local function Scope()
  local inside,kind=Read(IsInInstance)
  return inside==true and (kind=="party" and Get("dungeons")==true or kind=="raid" and Get("raids")==true)
end
local function DisplayName(unit)
  local name=Read(UnitName,unit)
  if type(name)~="string" then return "Healer" end
  name=Read(Ambiguate,name,"short") or name
  local _,class=Read(UnitClass,unit)
  if type(class)=="string" then
    local color=Read(C_ClassColor and C_ClassColor.GetClassColor,class)
    if color then local ok,wrapped=Method(color,"WrapTextInColorCode",name);if ok and type(wrapped)=="string" then return wrapped end end
    local fallback=RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    local hex=fallback and F(fallback,"colorStr")
    if type(hex)=="string" then return "|c"..hex..name.."|r" end
  end
  return name
end
local function Output(entry,value,showName)
  local readable=not IsSecret(value)
  if readable and entry.lastValue==value and entry.lastName==entry.name and entry.lastShowName==showName then return end
  if showName then entry.line:SetFormattedText("%s%% - %s",value,entry.name)
  else entry.line:SetFormattedText("%s%%",value) end
  -- Clear the cached display after opaque input so the next readable value redraws.
  entry.lastValue=readable and value or nil
  entry.lastName,entry.lastShowName=entry.name,showName
end
local function SetMana(entry,override)
  local line=entry.line
  local showName=Get("showName")==true
  -- Pass opaque mana through Blizzard's formatter directly to the display;
  -- Lua comparisons, rounding, and concatenation require readable values.
  local ok,displayed=pcall(function()
    local percent=override
    if percent==nil then
      local powerType=Enum and Enum.PowerType and Enum.PowerType.Mana or 0
      if UnitPowerPercent then
        percent=UnitPowerPercent(entry.unit,powerType,true,CurveConstants and CurveConstants.ScaleTo100)
      else
        local current,maximum=Read(UnitPower,entry.unit,powerType),Read(UnitPowerMax,entry.unit,powerType)
        if type(current)=="number" and type(maximum)=="number" and maximum>0 then percent=current/maximum*100 end
      end
    end
    if IsSecret(percent) then
      if not C_StringUtil or not C_StringUtil.RoundToNearestString then return false end
      Output(entry,C_StringUtil.RoundToNearestString(percent),showName)
      return true
    end
    if type(percent)~="number" or percent~=percent then return false end
    Output(entry,tostring(math.floor(math.max(0,math.min(100,percent))+0.5)),showName)
    return true
  end)
  if not ok or not displayed then core.SafeCall(Output,entry,"--",showName) end
  if Read(line.IsShown,line)~=true then Method(line,"Show") end
end
local function Stop()
  tracked={}
  for _,event in ipairs(powerEvents) do events:UnregisterEvent(event) end
  local frame=Mana.frame
  if frame then
    for _,line in ipairs(frame.texts) do line:SetText("");line:Hide() end
    frame:StopMovingOrSizing();frame:EnableMouse(false);frame:RegisterForDrag();frame:Hide()
  end
end
local function EnsureFrame()
  if Mana.frame then return Mana.frame end
  local frame=CreateFrame("Frame","WhatevrOCD_HealerMana",UIParent)
  frame.texts={}
  frame:SetMovable(true);frame:SetClampedToScreen(true)
  frame:SetScript("OnDragStart",function(self) if preview and Enabled() and not InCombatLockdown() then self:StartMoving() end end)
  frame:SetScript("OnDragStop",function(self)
    self:StopMovingOrSizing()
    if not Enabled() then return end
    local ok,point,relative,relativePoint,x,y=Method(self,"GetPoint",1)
    if ok and (relative==UIParent or relative==nil) and points[point] and points[relativePoint] and type(x)=="number" and type(y)=="number" then
      for key,value in pairs({point=point,relativePoint=relativePoint,x=x,y=y}) do domains:Set("healerMana",key,value) end
    end
  end)
  Mana.frame=frame
  return frame
end
local function Roster()
  local result={}
  if Read(IsInRaid)==true then
    for index=1,math.min(40,Read(GetNumGroupMembers) or 0) do result[#result+1]="raid"..index end
  else
    result[1]="player"
    for index=1,math.min(4,Read(GetNumSubgroupMembers) or 0) do result[#result+1]="party"..index end
  end
  return result
end
local function Refresh()
  Stop()
  if not Enabled() or not preview and not Scope() then return end
  local healers={}
  if preview then healers={"player","player"}
  else
    for _,unit in ipairs(Roster()) do
      if Read(UnitExists,unit)==true and Read(UnitIsConnected,unit)==true and Read(UnitGroupRolesAssigned,unit)=="HEALER" then healers[#healers+1]=unit end
    end
  end
  if #healers==0 then return end
  local frame=EnsureFrame()
  local font=STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
  if LibStub then local ok,lib=pcall(LibStub,"LibSharedMedia-3.0",true);if ok and lib then font=Read(lib.Fetch,lib,"font",Get("font"),true) or font end end
  local size=Number("fontSize",8,64)
  local width=Get("showName")==true and Number("width",54,600) or 54
  local alignment=Get("alignment");if alignment~="CENTER" and alignment~="RIGHT" then alignment="LEFT" end
  for index,unit in ipairs(healers) do
    local line=frame.texts[index]
    if not line then line=frame:CreateFontString(nil,"OVERLAY");frame.texts[index]=line end
    line:SetFont(font,size,Get("fontFlags"))
    line:SetTextColor(Number("red",0,1),Number("green",0,1),Number("blue",0,1),Number("alpha",0,1))
    line:SetJustifyH(alignment);line:SetWidth(width);line:SetMaxLines(1);line:SetWordWrap(false);line:SetNonSpaceWrap(false)
    line:ClearAllPoints()
    local up=Get("growUp")==true
    line:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT",frame,up and "BOTTOMLEFT" or "TOPLEFT",0,(up and 1 or -1)*(index-1)*(size+4))
    local entry={unit=unit,line=line,name=Get("showName")==true and DisplayName(unit) or ""}
    if not preview then tracked[unit]=entry end
    SetMana(entry,preview and (index==1 and 69 or 50) or nil)
  end
  frame:SetSize(width,math.max(size,#healers*(size+4)))
  local layer=Get("strata");frame:SetFrameStrata(strata[layer] and layer or "MEDIUM")
  local point,relative=Get("point"),Get("relativePoint")
  frame:ClearAllPoints();frame:SetPoint(points[point] and point or "LEFT",UIParent,points[relative] and relative or "LEFT",Number("x",-4000,4000),Number("y",-4000,4000))
  frame:EnableMouse(preview)
  if preview then frame:RegisterForDrag("LeftButton") else frame:RegisterForDrag() end
  frame:Show()
  if not preview then for _,event in ipairs(powerEvents) do events:RegisterEvent(event) end end
end
Mana.Refresh=Refresh
local function Queue()
  core:Defer("healerMana.roster",0,function() core:RunProtected("healerMana.roster","Healer mana display",Refresh) end,"healerMana")
end
local function RegisterEditMode()
  if not EventRegistry or not EventRegistry.RegisterCallback then return end
  for _,definition in ipairs({{event="EditMode.Enter",active=true},{event="EditMode.Exit",active=false}}) do
    if not callbacks[definition.event] then
      callbacks[definition.event]=pcall(EventRegistry.RegisterCallback,EventRegistry,definition.event,function()
        if Enabled() then preview=definition.active;Queue() end
      end,Mana)
    end
  end
end
local function Disable()
  events:UnregisterAllEvents();core:CancelDeferredOwner("healerMana");preview=false;Stop()
end
local function Apply()
  if not Enabled() then Disable();return end
  events:UnregisterAllEvents()
  for _,event in ipairs({"GROUP_ROSTER_UPDATE","PLAYER_ENTERING_WORLD","PLAYER_ROLES_ASSIGNED","LFG_ROLE_UPDATE","UNIT_CONNECTION","UNIT_NAME_UPDATE","ADDON_LOADED"}) do events:RegisterEvent(event) end
  RegisterEditMode()
  local _,editing=Method(_G.EditModeManagerFrame,"IsShown");if editing~=nil then preview=editing==true end
  Refresh()
end
events:SetScript("OnEvent",function(_,event,unit,powerToken)
  if not Enabled() then return end
  if event=="ADDON_LOADED" then if unit=="Blizzard_EditMode" then RegisterEditMode() end;return end
  if event=="UNIT_POWER_UPDATE" or event=="UNIT_DISPLAYPOWER" or event=="UNIT_MAXPOWER" then
    if IsSecret(unit) or IsSecret(powerToken) or type(unit)~="string" or not tracked[unit] then return end
    local mana=Enum and Enum.PowerType and Enum.PowerType.Mana or 0
    if powerToken~=nil and powerToken~="MANA" and powerToken~=mana then return end
    core:Defer("healerMana.power."..unit,0,function()
      if Enabled() and tracked[unit] then core:RunProtected("healerMana.power","Healer mana update",function() SetMana(tracked[unit]) end) end
    end,"healerMana")
  elseif event=="UNIT_CONNECTION" or event=="UNIT_NAME_UPDATE" then
    if not IsSecret(unit) and type(unit)=="string" and (unit=="player" or unit:match("^party%d+$") or unit:match("^raid%d+$")) then Queue() end
  else Queue() end
end)
domains:RegisterController("healerMana",{Initialize=Apply,Apply=Apply,Disable=Disable})
-- END FEATURE: WhatevrHealerMana.lua
  end
  InitializeFeature(...)
end
