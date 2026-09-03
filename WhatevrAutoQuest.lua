-- WhatevrAutoQuest.lua

local _, core = ...
core:RegisterDatabaseRootKey("account", "autoQuest")
local db
local toggleFrame
local eventFrame
local QUEST_EVENTS = {
  "GOSSIP_SHOW",
  "QUEST_DETAIL",
  "QUEST_PROGRESS",
  "QUEST_COMPLETE",
  "QUEST_ACCEPT_CONFIRM",
}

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
    for _, questInfo in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
      if questInfo.isComplete then
        C_GossipInfo.SelectActiveQuest(questInfo.questID)
        return
      end
    end
    for _, questInfo in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
      if not questInfo.isIgnored then
        C_GossipInfo.SelectAvailableQuest(questInfo.questID)
        return
      end
    end
  elseif event == "QUEST_DETAIL" then
    if QuestGetAutoAccept and QuestGetAutoAccept() then
      AcknowledgeAutoAcceptQuest()
    else
      AcceptQuest()
    end
  elseif event == "QUEST_PROGRESS" then
    if IsQuestCompletable() then CompleteQuest() end
  elseif event == "QUEST_COMPLETE" and GetNumQuestChoices() <= 1 then
    GetQuestReward(1)
  elseif event == "QUEST_ACCEPT_CONFIRM" then
    ConfirmAcceptQuest()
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
  if toggleFrame then return end
  toggleFrame = CreateFrame("Frame", nil, UIParent)
  toggleFrame:SetSize(108, 30)
  toggleFrame:SetPoint("CENTER", UIParent, "CENTER", db.x, db.y)
  toggleFrame:SetClampedToScreen(true)
  toggleFrame:SetMovable(true)
  toggleFrame:SetFrameStrata("MEDIUM")

  local left = toggleFrame:CreateTexture(nil, "BACKGROUND")
  left:SetTexture("Interface/Buttons/WHITE8X8")
  left:SetPoint("TOPLEFT", toggleFrame, "TOPLEFT", -10, 0)
  left:SetPoint("BOTTOMLEFT", toggleFrame, "BOTTOMLEFT", -10, 0)
  left:SetWidth(12)
  left:SetGradient("HORIZONTAL", CreateColor(0,0,0,0), CreateColor(0,0,0,0.6))
  local right = toggleFrame:CreateTexture(nil, "BACKGROUND")
  right:SetTexture("Interface/Buttons/WHITE8X8")
  right:SetPoint("TOPRIGHT", toggleFrame, "TOPRIGHT", 10, 0)
  right:SetPoint("BOTTOMRIGHT", toggleFrame, "BOTTOMRIGHT", 10, 0)
  right:SetWidth(12)
  right:SetGradient("HORIZONTAL", CreateColor(0,0,0,0.6), CreateColor(0,0,0,0))
  local center = toggleFrame:CreateTexture(nil, "BACKGROUND")
  center:SetColorTexture(0,0,0,0.6)
  center:SetPoint("TOPLEFT", left, "TOPRIGHT")
  center:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")

  local check = CreateFrame("CheckButton", nil, toggleFrame, "UICheckButtonTemplate")
  toggleFrame.CheckButton = check
  check:SetSize(26,26)
  check:SetPoint("LEFT",5,0)
  check.Text:SetFontObject(GameFontNormal)
  check.Text:SetText("Auto Quest")
  check.Text:ClearAllPoints()
  check.Text:SetPoint("BOTTOMLEFT",check,"BOTTOMRIGHT",0,6)
  check.Text:SetTextColor(1,0.82,0)
  toggleFrame:SetWidth(5+check:GetWidth()+check.Text:GetStringWidth()+6)
  check:SetHitRectInsets(0,-check.Text:GetStringWidth()-6,0,0)
  check:SetScript("OnClick",function(self) SetEnabled(self:GetChecked()) end)

  local editMode = false
  local function SetEditMode(active)
    editMode = active == true
    toggleFrame:EnableMouse(editMode)
    if editMode then toggleFrame:RegisterForDrag("LeftButton") else toggleFrame:RegisterForDrag() end
    check:EnableMouse(not editMode)
  end
  toggleFrame:SetScript("OnDragStart",function(self) if editMode then self:StartMoving() end end)
  toggleFrame:SetScript("OnDragStop",function(self)
    self:StopMovingOrSizing()
    SaveTogglePosition(self)
  end)

  local function HookEditMode()
    if not EditModeManagerFrame or toggleFrame.editModeHooked then return false end
    toggleFrame.editModeHooked = true
    EditModeManagerFrame:HookScript("OnShow",function() SetEditMode(true) end)
    EditModeManagerFrame:HookScript("OnHide",function() SetEditMode(false) end)
    SetEditMode(EditModeManagerFrame:IsShown())
    return true
  end
  if not HookEditMode() then
    local loader = CreateFrame("Frame")
    loader:RegisterEvent("ADDON_LOADED")
    loader:SetScript("OnEvent",function(self,_,addon)
      if addon == "Blizzard_EditMode" and HookEditMode() then self:UnregisterAllEvents() end
    end)
  end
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
  eventFrame=CreateFrame("Frame")
  eventFrame:SetScript("OnEvent",HandleQuestEvent)
  CreateToggleFrame()
  SetEnabled(db.enabled)
end
core:RegisterModule(module.id,module)
