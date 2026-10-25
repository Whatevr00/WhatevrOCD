-- WhatevrAutoQuest.lua

local _, core = ...
core:RegisterDatabaseRootKey("account", "autoQuest")
local db
local toggleFrame
local eventFrame
local moduleEnabled = false
local editModeLoader
local ensureEditModeIntegration
local QUEST_EVENTS = {
  "GOSSIP_SHOW",
  "QUEST_DETAIL",
  "QUEST_PROGRESS",
  "QUEST_COMPLETE",
  "QUEST_ACCEPT_CONFIRM",
}
local SafeCall = assert(core.SafeCallValues, "WhatevrOCD safe value helpers must load first")
local SafeField = assert(core.SafeFieldValue, "WhatevrOCD safe value helpers must load first")

local function ParseNPCID(value)
  local id = tonumber(value)
  if id and id > 0 and id < math.huge and id % 1 == 0 then return id end
end

local function EnsureDatabase()
  WhatevrOCDDB = WhatevrOCDDB or {}
  if type(WhatevrOCDDB.autoQuest) ~= "table" then
    WhatevrOCDDB.autoQuest = { enabled=false, x=0, y=-180 }
  end
  db = WhatevrOCDDB.autoQuest
  local hadLegacyAnchors = db.point ~= nil or db.relativePoint ~= nil
  db.enabled = db.enabled == true
  db.x = hadLegacyAnchors and 0 or (tonumber(db.x) or 0)
  db.y = hadLegacyAnchors and -180 or (tonumber(db.y) or -180)
  db.point = nil
  db.relativePoint = nil
  local ignoredNPCs = {}
  for key, value in pairs(type(db.ignoredNPCs) == "table" and db.ignoredNPCs or {}) do
    local id = ParseNPCID(key)
    if id and (value == true or type(value) == "string") then ignoredNPCs[id] = value end
  end
  db.ignoredNPCs = ignoredNPCs
  core:PruneDatabaseTable(db, { enabled=true, x=true, y=true, ignoredNPCs=true })
end
local function GetDatabase()
  if not db then EnsureDatabase() end
  return db
end

local function GetUnitNPCID(unit)
  local guid = SafeCall(UnitGUID, unit)
  if type(guid) ~= "string" then return end
  local kind, id = guid:match("^(%a+)%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-")
  if kind == "Creature" or kind == "Vehicle" then return ParseNPCID(id) end
end

local function HandleSlash(message)
  local action, argument = message:match("^%s*%S+%s+(%S+)%s*(.-)%s*$")
  action = action and action:lower()
  if action == "status" then
    local enabled = GetDatabase().enabled == true
    local checked = toggleFrame and toggleFrame.CheckButton and toggleFrame.CheckButton:GetChecked() == true
    local listening = eventFrame and SafeCall(eventFrame.IsEventRegistered, eventFrame, "QUEST_DETAIL") == true
    core:Print(("Auto Quest: saved %s; floating checkbox %s; module %s; quest listener %s."):format(
      enabled and "on" or "off", checked and "on" or "off", moduleEnabled and "on" or "off", listening and "on" or "off"))
    if C_AddOns and SafeCall(C_AddOns.IsAddOnLoaded, "Leatrix_Plus") then
      local setting = type(LeaPlusDB) == "table" and LeaPlusDB.AutomateQuests
      core:Print("Leatrix Plus quest automation: " .. tostring(setting or "unknown") .. ".")
    end
    return
  end
  local ignoredNPCs = GetDatabase().ignoredNPCs
  if action == "list" then
    local ids = {}
    for id in pairs(ignoredNPCs) do ids[#ids + 1] = id end
    table.sort(ids)
    if #ids == 0 then core:Print("No NPCs are excluded from Auto Quest."); return end
    for _, id in ipairs(ids) do
      local name = ignoredNPCs[id]
      core:Print(("Auto Quest excludes NPC %d%s."):format(id, type(name) == "string" and (" (" .. name .. ")") or ""))
    end
  elseif action == "ignore" or action == "allow" then
    local useTarget = argument == ""
    local id = useTarget and GetUnitNPCID("target") or ParseNPCID(argument)
    if not id then core:Print("Target an NPC or enter a positive whole NPC ID."); return end
    if action == "ignore" then
      ignoredNPCs[id] = (useTarget and SafeCall(UnitName, "target")) or true
      core:Print(("Auto Quest now ignores NPC %d on all characters."):format(id))
    else
      ignoredNPCs[id] = nil
      core:Print(("NPC %d is no longer excluded from Auto Quest."):format(id))
    end
  else
    core:Print("Auto Quest: /what autoquest status, ignore [NPC ID], allow [NPC ID], or list. Omit the ID to use your target.")
  end
end

if type(core.RegisterSlashSubcommand) == "function" then
  core:RegisterSlashSubcommand("autoquest", HandleSlash)
end

local function ClampTogglePosition(frame, x, y)
  local parentWidth, parentHeight = UIParent:GetSize()
  local frameWidth, frameHeight = frame:GetSize()
  local maxX = math.max(0, (parentWidth - frameWidth) * 0.5)
  local maxY = math.max(0, (parentHeight - frameHeight) * 0.5)
  return math.max(-maxX, math.min(maxX, x)), math.max(-maxY, math.min(maxY, y))
end

local function SaveTogglePosition(frame)
  local frameX, frameY = frame:GetCenter()
  local parentX, parentY = UIParent:GetCenter()
  if not frameX or not frameY or not parentX or not parentY then return end
  db.x, db.y = ClampTogglePosition(frame, frameX - parentX, frameY - parentY)
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", db.x, db.y)
end

local function HandleQuestEvent(_, event)
  -- Unregistering events does not cancel callbacks already being dispatched.
  if not moduleEnabled or GetDatabase().enabled ~= true then return end
  local npcID = GetUnitNPCID("npc")
  if npcID and GetDatabase().ignoredNPCs[npcID] then return end
  if event == "GOSSIP_SHOW" then
    local activeQuests = SafeCall(C_GossipInfo and C_GossipInfo.GetActiveQuests)
    for _, questInfo in ipairs(type(activeQuests) == "table" and activeQuests or {}) do
      local questID = SafeField(questInfo, "questID")
      if SafeField(questInfo, "isComplete") == true and type(questID) == "number" then
        SafeCall(C_GossipInfo.SelectActiveQuest, questID)
        return
      end
    end
    local availableQuests = SafeCall(C_GossipInfo and C_GossipInfo.GetAvailableQuests)
    for _, questInfo in ipairs(type(availableQuests) == "table" and availableQuests or {}) do
      local questID = SafeField(questInfo, "questID")
      if SafeField(questInfo, "isIgnored") == false and type(questID) == "number" then
        SafeCall(C_GossipInfo.SelectAvailableQuest, questID)
        return
      end
    end
  elseif event == "QUEST_DETAIL" then
    if SafeCall(QuestGetAutoAccept) == true then
      SafeCall(AcknowledgeAutoAcceptQuest)
    else
      SafeCall(AcceptQuest)
    end
  elseif event == "QUEST_PROGRESS" then
    if SafeCall(IsQuestCompletable) == true then SafeCall(CompleteQuest) end
  elseif event == "QUEST_COMPLETE" then
    local choices = SafeCall(GetNumQuestChoices)
    if type(choices) == "number" and choices <= 1 then SafeCall(GetQuestReward, 1) end
  elseif event == "QUEST_ACCEPT_CONFIRM" then
    SafeCall(ConfirmAcceptQuest)
  end
end

local function SetEnabled(enabled)
  GetDatabase().enabled = enabled == true
  if toggleFrame and toggleFrame.CheckButton then
    toggleFrame.CheckButton:SetChecked(db.enabled)
  end
  if core.SettingsPanel then core.SettingsPanel:RefreshValues() end
  if not eventFrame then return end
  eventFrame:UnregisterAllEvents()
  if moduleEnabled and db.enabled then
    for _, event in ipairs(QUEST_EVENTS) do eventFrame:RegisterEvent(event) end
  end
end

local function CreateToggleFrame()
  if toggleFrame then
    if ensureEditModeIntegration then ensureEditModeIntegration() end
    return
  end
  local newFrame = CreateFrame("Frame", nil, UIParent)
  newFrame:Hide()
  newFrame:SetSize(108, 30)
  newFrame:SetPoint("CENTER", UIParent, "CENTER", db.x, db.y)
  newFrame:SetClampedToScreen(true)
  newFrame:SetMovable(true)
  newFrame:SetFrameStrata("MEDIUM")

  local left = newFrame:CreateTexture(nil, "BACKGROUND")
  left:SetTexture("Interface/Buttons/WHITE8X8")
  left:SetPoint("TOPLEFT", newFrame, "TOPLEFT", -10, 0)
  left:SetPoint("BOTTOMLEFT", newFrame, "BOTTOMLEFT", -10, 0)
  left:SetWidth(12)
  left:SetGradient("HORIZONTAL", CreateColor(0,0,0,0), CreateColor(0,0,0,0.6))
  local right = newFrame:CreateTexture(nil, "BACKGROUND")
  right:SetTexture("Interface/Buttons/WHITE8X8")
  right:SetPoint("TOPRIGHT", newFrame, "TOPRIGHT", 10, 0)
  right:SetPoint("BOTTOMRIGHT", newFrame, "BOTTOMRIGHT", 10, 0)
  right:SetWidth(12)
  right:SetGradient("HORIZONTAL", CreateColor(0,0,0,0.6), CreateColor(0,0,0,0))
  local center = newFrame:CreateTexture(nil, "BACKGROUND")
  center:SetColorTexture(0,0,0,0.6)
  center:SetPoint("TOPLEFT", left, "TOPRIGHT")
  center:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")

  local check = CreateFrame("CheckButton", nil, newFrame, "UICheckButtonTemplate")
  newFrame.CheckButton = check
  check:SetSize(26,26)
  check:SetPoint("LEFT",5,0)
  check.Text:SetFontObject(GameFontNormal)
  check.Text:SetText("Auto Quest")
  check.Text:ClearAllPoints()
  check.Text:SetPoint("BOTTOMLEFT",check,"BOTTOMRIGHT",0,6)
  check.Text:SetTextColor(1,0.82,0)
  newFrame:SetWidth(5+check:GetWidth()+check.Text:GetStringWidth()+6)
  check:SetHitRectInsets(0,-check.Text:GetStringWidth()-6,0,0)
  check:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  check:SetScript("OnClick",function(self, button)
    if button == "RightButton" then
      self:SetChecked(GetDatabase().enabled)
      HandleSlash("autoquest ignore")
    else
      SetEnabled(self:GetChecked())
      core:Print(GetDatabase().enabled and "Auto Quest enabled." or "Auto Quest disabled.")
    end
  end)

  local editMode = false
  local function SetEditMode(active)
    editMode = active == true
    newFrame:EnableMouse(editMode)
    if editMode then newFrame:RegisterForDrag("LeftButton") else newFrame:RegisterForDrag() end
    check:EnableMouse(not editMode)
  end
  newFrame:SetScript("OnDragStart",function(self) if editMode then self:StartMoving() end end)
  newFrame:SetScript("OnDragStop",function(self)
    self:StopMovingOrSizing()
    SaveTogglePosition(self)
  end)

  local function HookEditMode()
    if not EditModeManagerFrame or newFrame.editModeHooked then return false end
    local hooks = newFrame.editModeHooks
    if not hooks then hooks = {}; newFrame.editModeHooks = hooks end
    if not hooks.show and type(EditModeManagerFrame.HookScript) == "function" then
      hooks.show = pcall(EditModeManagerFrame.HookScript, EditModeManagerFrame, "OnShow", function() pcall(SetEditMode, true) end)
    end
    if not hooks.hide and type(EditModeManagerFrame.HookScript) == "function" then
      hooks.hide = pcall(EditModeManagerFrame.HookScript, EditModeManagerFrame, "OnHide", function() pcall(SetEditMode, false) end)
    end
    newFrame.editModeHooked = hooks.show and hooks.hide
    if not newFrame.editModeHooked then return false end
    local succeeded, shown = pcall(EditModeManagerFrame.IsShown, EditModeManagerFrame)
    if succeeded then pcall(SetEditMode, shown == true) end
    return newFrame.editModeHooked
  end
  ensureEditModeIntegration = function()
    if HookEditMode() then return end
    editModeLoader = editModeLoader or CreateFrame("Frame")
    editModeLoader:RegisterEvent("ADDON_LOADED")
    editModeLoader:SetScript("OnEvent",function(self,_,addon)
      core:RunProtected("autoQuest.editModeLoader", "Auto Quest Edit Mode loader", function()
        if addon == "Blizzard_EditMode" and HookEditMode() then self:UnregisterAllEvents() end
      end)
    end)
  end
  toggleFrame = newFrame
  ensureEditModeIntegration()
  return true
end

core:RegisterGeneralSetting({
  id="WHATEVROCD_AUTO_QUEST",
  label="Auto Quest",
  tooltip="Automatically accepts quests and turns in quests without multiple reward choices. To exclude an NPC on all characters, target it and use /what autoquest ignore. Use /what autoquest allow to remove an exclusion, or /what autoquest list to view exclusions.",
  default=false,
  order=10,
  settingsCategory="automation",
  settingsSection="Quests and NPC Interaction",
  get=function() return GetDatabase().enabled end,
  set=SetEnabled,
})

local module={id="autoQuest",name="Auto Quest",defaultEnabled=true,showInModules=false}
function module:OnEnable()
  EnsureDatabase()
  moduleEnabled = true
  eventFrame = eventFrame or CreateFrame("Frame")
  eventFrame:SetScript("OnEvent", function(frame, event)
    core:RunProtected("autoQuest.event." .. tostring(event), "Auto Quest event '" .. tostring(event) .. "'", function()
      HandleQuestEvent(frame, event)
    end)
  end)
  CreateToggleFrame()
  toggleFrame:Show()
  SetEnabled(db.enabled)
end
function module:OnDisable()
  moduleEnabled = false
  if eventFrame then
    eventFrame:UnregisterAllEvents()
    eventFrame:SetScript("OnEvent", nil)
  end
  if editModeLoader then editModeLoader:UnregisterAllEvents() end
  if toggleFrame then toggleFrame:Hide() end
end
core:RegisterModule(module.id,module)
