-- WhatevrAutoQuest.lua

local _, core = ...
core:RegisterDatabaseRootKey("account", "autoQuest")
local db
local toggleFrame
local eventFrame
local editModeLoader
local ensureEditModeIntegration
local QUEST_EVENTS = {
  "GOSSIP_SHOW",
  "QUEST_DETAIL",
  "QUEST_PROGRESS",
  "QUEST_COMPLETE",
  "QUEST_ACCEPT_CONFIRM",
}
local IsSecretValue = issecretvalue or function() return false end
local function SafeCall(func, ...)
  if type(func) ~= "function" then return nil end
  local succeeded, first, second, third, fourth = pcall(func, ...)
  if not succeeded or IsSecretValue(first) or IsSecretValue(second)
    or IsSecretValue(third) or IsSecretValue(fourth) then return nil end
  return first, second, third, fourth
end
local function SafeField(value, key)
  if type(value) ~= "table" or IsSecretValue(value) then return nil end
  local succeeded, field = pcall(function() return value[key] end)
  return succeeded and not IsSecretValue(field) and field or nil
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
  core:PruneDatabaseTable(db, { enabled=true, x=true, y=true })
end
local function GetDatabase() if not db then EnsureDatabase() end; return db end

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
  if not eventFrame then return end
  eventFrame:UnregisterAllEvents()
  if db.enabled then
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
  check:SetScript("OnClick",function(self) SetEnabled(self:GetChecked()) end)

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
      if addon == "Blizzard_EditMode" and HookEditMode() then self:UnregisterAllEvents() end
    end)
  end
  toggleFrame = newFrame
  ensureEditModeIntegration()
  return true
end

core:RegisterGeneralSetting({
  id="WHATEVROCD_AUTO_QUEST",
  label="Auto Quest",
  tooltip="Automatically accepts quests and turns in quests without multiple reward choices.",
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
  eventFrame=eventFrame or CreateFrame("Frame")
  eventFrame:SetScript("OnEvent",function(frame, event)
    core:RunProtected("autoQuest.event." .. tostring(event), "Auto Quest event '" .. tostring(event) .. "'", function()
      HandleQuestEvent(frame, event)
    end)
  end)
  CreateToggleFrame()
  toggleFrame:Show()
  SetEnabled(db.enabled)
end
function module:OnDisable()
  if eventFrame then eventFrame:UnregisterAllEvents(); eventFrame:SetScript("OnEvent", nil) end
  if editModeLoader then editModeLoader:UnregisterAllEvents() end
  if toggleFrame then toggleFrame:Hide() end
end
core:RegisterModule(module.id,module)
