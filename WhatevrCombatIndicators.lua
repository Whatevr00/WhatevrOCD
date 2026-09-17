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
  failedInterruptEnabled = true,
  failedDispelEnabled = true,
  failedInterruptSound = "",
  failedDispelSound = "",
  alertScale = 1,
  alertAlpha = 1,
  alertFontName = "Friz Quadrata TT",
  alertFontSize = 20,
  alertFontFlags = "OUTLINE",
  preyProgressBar = false,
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
local mountFrame, cooldownFrame, alertFrame, preyFrame
local editMode = { active = false, registered = false, frames = {}, selected = nil }
local spellThrottle = {}
local alertToken = 0
local interruptToken = 0
local lastConfirmedInterrupt = 0
local dispelCooldownProbe
local ROUND_MASK_TEXTURE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

local VALID_POINTS = { TOPLEFT=true, TOP=true, TOPRIGHT=true, LEFT=true, CENTER=true, RIGHT=true, BOTTOMLEFT=true, BOTTOM=true, BOTTOMRIGHT=true }
local INTERRUPTS = {
  [1766]=true, [2139]=true, [6552]=true, [15487]=true, [19647]=true, [47528]=true, [57994]=true, [78675]=true,
  [89766]=true, [96231]=true, [97547]=true, [106839]=true, [115781]=true, [116705]=true, [119910]=true,
  [132409]=true, [147362]=true, [171138]=true, [183752]=true, [187707]=true, [212619]=true, [351338]=true,
}
local DISPELS = {
  [475]=true, [527]=true, [2782]=true, [4987]=true, [51886]=true, [77130]=true, [88423]=true, [115450]=true,
  [218164]=true, [213634]=true, [213644]=true, [360823]=true, [365585]=true, [374251]=true,
}
local IGNORED_COOLDOWN_SPELLS = { [1292641]=true, [372608]=true, [372610]=true }
local PREY_PERCENT = { [1]=0, [2]=33, [3]=66, [4]=100 }

local function Enabled(key)
  return domains:IsEnabled("combatIndicators", key)
end

local function AnyIndicatorEnabled()
  return Enabled("mountableIndicator") or Enabled("spellCooldownIndicator")
    or Enabled("failedActionAlerts") or Enabled("preyProgressBar")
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
  local button = CreateFrame("Button", nil, dialog, "UIPanelButtonTemplate")
  button:SetSize(width or 92, 22)
  button:SetPoint("TOPLEFT", x, y)
  button:SetText(label)
  button:SetScript("OnClick", callback)
  return button
end

local function CreateEditDialog()
  if editMode.dialog then return editMode.dialog end
  local dialog = CreateFrame("Frame", "WhatevrOCDEditModeControls", UIParent, "BackdropTemplate")
  dialog:SetSize(250, 155)
  dialog:SetPoint("CENTER", UIParent, "CENTER", 360, 0)
  dialog:SetFrameStrata("DIALOG")
  dialog:SetBackdrop({ bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border", edgeSize=12 })
  dialog:SetBackdropColor(0.03, 0.03, 0.03, 0.94)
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
  if not Enabled("spellCooldownIndicator") or not spellID or issecretvalue(spellID) or IGNORED_COOLDOWN_SPELLS[spellID] then return end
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
  elseif cooldown.startTime and cooldown.duration and not issecretvalue(cooldown.startTime) and not issecretvalue(cooldown.duration) then
    cooldownFrame.cooldown:SetCooldown(cooldown.startTime, cooldown.duration, issecretvalue(cooldown.modRate) and 1 or cooldown.modRate or 1)
  end
  cooldownFrame.fade:Play()
end

local function DispelStartedCooldown(spellID)
  if not C_Spell or not C_Spell.GetSpellCooldownDuration then return false end
  local duration = C_Spell.GetSpellCooldownDuration(spellID, true)
  if not duration then return false end
  if not dispelCooldownProbe then
    dispelCooldownProbe = CreateFrame("Cooldown", nil, UIParent, "CooldownFrameTemplate")
    dispelCooldownProbe:SetSize(1,1); dispelCooldownProbe:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",0,-100)
  end
  local succeeded = pcall(dispelCooldownProbe.SetCooldownFromDurationObject, dispelCooldownProbe, duration)
  return succeeded and dispelCooldownProbe:IsShown()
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
  RegisterEditableFrame(alertFrame, { id="alerts", label="Failed Action Alerts", enabledKey="failedActionAlerts", scaleKey="alertScale", alphaKey="alertAlpha", pointPrefix="alert" })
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
  if (unit ~= "player" and unit ~= "pet") or not spellID or issecretvalue(spellID) then return end
  if Enabled("spellCooldownIndicator") then spellThrottle[spellID] = GetTime() end
  if not Enabled("failedActionAlerts") then return end
  if domains:Get("combatIndicators", "failedInterruptEnabled") and IsTracked(INTERRUPTS, spellID) then
    if GetTime() - lastConfirmedInterrupt <= 0.25 then return end
    interruptToken = interruptToken + 1
    local token = interruptToken
    core:Defer("combatIndicators.interrupt", 0.1, function()
      if domains.active and interruptToken == token then interruptToken = 0; ShowAlert("INTERRUPT FAILED", domains:Get("combatIndicators", "failedInterruptSound")) end
    end, "combatIndicators")
  end
  if domains:Get("combatIndicators", "failedDispelEnabled") and IsTracked(DISPELS, spellID) then
    local attempts = 0
    local deferKey = "combatIndicators.dispel." .. tostring(spellID)
    local function VerifyDispel()
      if not domains.active or not Enabled("failedActionAlerts") then return end
      if DispelStartedCooldown(spellID) then return end
      attempts = attempts + 1
      if attempts < 3 then core:Defer(deferKey, 0.05, VerifyDispel, "combatIndicators"); return end
      ShowAlert("DISPEL FAILED", domains:Get("combatIndicators", "failedDispelSound"))
    end
    core:Defer(deferKey, 0.1, VerifyDispel, "combatIndicators")
  end
end

local function ConfirmInterrupt(interruptedBy)
  if issecretvalue(interruptedBy) or interruptedBy == UnitGUID("player") or interruptedBy == UnitGUID("pet") then
    lastConfirmedInterrupt = GetTime()
    interruptToken = 0
  end
end

local function CreatePreyFrame()
  if preyFrame then return end
  preyFrame = CreateFrame("Frame", "WhatevrOCDPreyProgress", UIParent, "BackdropTemplate")
  preyFrame:SetSize(160,24); preyFrame:SetBackdrop({ bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border", edgeSize=12 }); preyFrame:SetBackdropColor(0,0,0,0.62)
  preyFrame.fill = preyFrame:CreateTexture(nil,"ARTWORK"); preyFrame.fill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar"); preyFrame.fill:SetPoint("TOPLEFT",2,-2); preyFrame.fill:SetPoint("BOTTOMLEFT",2,2)
  preyFrame.ticks = {}
  for index, percent in ipairs({33,66}) do local tick=preyFrame:CreateTexture(nil,"OVERLAY"); tick:SetColorTexture(1,1,1,0.55); tick:SetSize(1,20); tick:SetPoint("BOTTOMLEFT",2 + math.floor(156*percent/100),2); preyFrame.ticks[index]=tick end
  preyFrame.text=preyFrame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall"); preyFrame.text:SetPoint("CENTER"); preyFrame:Hide()
end

local ScanPreyWidgets
local preyVisibilityHooks = setmetatable({}, { __mode = "k" })

local function SetPreyStage(stage)
  CreatePreyFrame()
  local anchor = _G.UIWidgetPowerBarContainerFrame
  if anchor and not preyVisibilityHooks[anchor] then
    preyVisibilityHooks[anchor] = true
    anchor:HookScript("OnHide",function() if preyFrame then preyFrame:Hide() end end)
    anchor:HookScript("OnShow",function()
      core:Defer("combatIndicators.preyScan", 0, function()
        if domains.active and ScanPreyWidgets then ScanPreyWidgets() end
      end, "combatIndicators")
    end)
  end
  if not Enabled("preyProgressBar") or not stage or not anchor or not anchor:IsShown() then preyFrame:Hide(); return end
  local percent = PREY_PERCENT[stage]
  if percent == nil then preyFrame:Hide(); return end
  preyFrame:ClearAllPoints(); preyFrame:SetPoint("TOP",anchor,"BOTTOM",0,-8)
  preyFrame.fill:SetWidth(math.max(0, math.floor(156*percent/100))); preyFrame.fill:SetShown(percent>0); preyFrame.text:SetText(percent.."%"); preyFrame:Show()
  if stage >= 4 then preyFrame.fill:SetVertexColor(0.95,0.03,0.03,0.95)
  elseif stage >= 3 then preyFrame.fill:SetVertexColor(0.90,0.06,0.06,0.95)
  else preyFrame.fill:SetVertexColor(0.85,0.12,0.12,0.95) end
end

local function ReadPreyWidget(widgetID)
  if not widgetID or issecretvalue(widgetID) or not C_UIWidgetManager or not C_UIWidgetManager.GetPreyHuntProgressWidgetVisualizationInfo then return end
  local info=C_UIWidgetManager.GetPreyHuntProgressWidgetVisualizationInfo(widgetID)
  local shown = Enum and Enum.WidgetShownState and Enum.WidgetShownState.Shown or 1
  if not info or issecretvalue(info.shownState) or (info.shownState~=nil and info.shownState~=shown) or issecretvalue(info.progressState) then return end
  local state=tonumber(info.progressState); if not state then return end
  return math.max(1,math.min(4,math.floor(state)+1))
end

ScanPreyWidgets = function(widgetInfo)
  if not Enabled("preyProgressBar") or not C_UIWidgetManager then SetPreyStage(nil); return end
  local preyType=Enum and Enum.UIWidgetVisualizationType and Enum.UIWidgetVisualizationType.PreyHuntProgress
  if not preyType then SetPreyStage(nil); return end
  if widgetInfo then
    if issecretvalue(widgetInfo.widgetType) or widgetInfo.widgetType~=preyType then return end
    SetPreyStage(ReadPreyWidget(widgetInfo.widgetID)); return
  end
  local setID=C_UIWidgetManager.GetPowerBarWidgetSetID and C_UIWidgetManager.GetPowerBarWidgetSetID()
  local widgets=setID and C_UIWidgetManager.GetAllWidgetsBySetID and C_UIWidgetManager.GetAllWidgetsBySetID(setID) or {}
  for _,widget in pairs(widgets) do if not issecretvalue(widget.widgetType) and widget.widgetType==preyType then local stage=ReadPreyWidget(widget.widgetID); if stage then SetPreyStage(stage); return end end end
  SetPreyStage(nil)
end

local function ApplyAll()
  if AnyIndicatorEnabled() then RegisterEditModeCallbacks() end
  if Enabled("mountableIndicator") then CreateMountFrame() end
  if Enabled("spellCooldownIndicator") then CreateCooldownFrame() end
  if Enabled("failedActionAlerts") then CreateAlertFrame() end
  if Enabled("preyProgressBar") then CreatePreyFrame() end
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
  if preyFrame or Enabled("preyProgressBar") then ScanPreyWidgets() end
  if editMode.active then SetEditMode(true) end
  if not editMode.active then
    if cooldownFrame and not cooldownFrame.pulseActive then cooldownFrame:Hide() end
    if alertFrame and not Enabled("failedActionAlerts") then alertFrame:Hide() end
    if mountFrame and not Enabled("mountableIndicator") then mountFrame:Hide() end
    if preyFrame and not Enabled("preyProgressBar") then preyFrame:Hide() end
  end
end

local function DispatchEvent(_, event, ...)
  if not domains.active then return end
  if event=="UNIT_SPELLCAST_FAILED" then local unit,_,spellID=...; if unit=="player" then ShowCooldown(spellID) end
  elseif event=="UNIT_SPELLCAST_SUCCEEDED" then local unit,_,spellID=...; HandleSuccessfulCast(unit,spellID)
  elseif event=="UNIT_SPELLCAST_INTERRUPTED" or event=="UNIT_SPELLCAST_CHANNEL_STOP" then local _,_,_,interruptedBy=...; ConfirmInterrupt(interruptedBy)
  elseif event=="UPDATE_UI_WIDGET" then ScanPreyWidgets(...)
  elseif event=="UPDATE_ALL_UI_WIDGETS" then ScanPreyWidgets()
  elseif event=="ADDON_LOADED" then local addon=...; if addon=="Blizzard_EditMode" then RegisterEditModeCallbacks() end
  else RefreshMount() end
end

eventFrame:SetScript("OnEvent",function(frame,event,...)
  local arguments={ n=select("#",...), ... }
  core:RunProtected("combatIndicators.event." .. tostring(event), "Combat Indicators event '" .. tostring(event) .. "'",function()
    DispatchEvent(frame,event,Unpack(arguments,1,arguments.n))
  end)
end)

local castUnits={"player","pet","target","focus","mouseover","boss1","boss2","boss3","boss4","boss5","arena1","arena2","arena3","arena4","arena5"}

local function RefreshEvents()
  eventFrame:UnregisterAllEvents()
  if not domains.active then return end
  local cooldownEnabled=Enabled("spellCooldownIndicator")
  local alertsEnabled=Enabled("failedActionAlerts")
  local mountEnabled=Enabled("mountableIndicator")
  local preyEnabled=Enabled("preyProgressBar")
  if cooldownEnabled then eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED","player") end
  if cooldownEnabled or alertsEnabled then eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED","player","pet") end
  if alertsEnabled then
    eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED",unpack(castUnits))
    eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP",unpack(castUnits))
  end
  if mountEnabled then
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED","MOUNT_JOURNAL_USABILITY_CHANGED","PLAYER_MOUNT_DISPLAY_CHANGED","UPDATE_SHAPESHIFT_FORM"}) do
      eventFrame:RegisterEvent(event)
    end
  end
  if preyEnabled then
    eventFrame:RegisterEvent("UPDATE_UI_WIDGET")
    eventFrame:RegisterEvent("UPDATE_ALL_UI_WIDGETS")
  end
  if cooldownEnabled or alertsEnabled or mountEnabled or preyEnabled then eventFrame:RegisterEvent("ADDON_LOADED") end
end

domains:RegisterController("combatIndicators",{
  Initialize=function() RefreshEvents(); ApplyAll() end,
  Apply=function() RefreshEvents(); ApplyAll() end,
  Disable=function() core:CancelDeferredOwner("combatIndicators"); eventFrame:UnregisterAllEvents(); interruptToken=0; alertToken=alertToken+1; if mountFrame then mountFrame:Hide() end; if cooldownFrame then cooldownFrame.fade:Stop(); cooldownFrame:Hide() end; if alertFrame then alertFrame.fade:Stop(); alertFrame:Hide() end; if preyFrame then preyFrame:Hide() end end,
})
