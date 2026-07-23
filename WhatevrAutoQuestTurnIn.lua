local addonName, core = ...

local defaults = {
  enabled = false,
  point = "CENTER",
  relativePoint = "CENTER",
  x = 0,
  y = -180,
}

local function ensureDB()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.autoQuestTurnIn = WhatevrOCDDB.autoQuestTurnIn or {}

  local db = WhatevrOCDDB.autoQuestTurnIn
  for key, value in pairs(defaults) do
    if db[key] == nil then
      db[key] = value
    end
  end

  return db
end

local function isEnabled()
  return WhatevrOCDDB
    and WhatevrOCDDB.autoQuestTurnIn
    and WhatevrOCDDB.autoQuestTurnIn.enabled == true
end

local function createToggle()
  local db = ensureDB()
  local frame = CreateFrame("Frame", "WhatevrOCD_AutoQuestTurnInFrame", UIParent, "BackdropTemplate")
  frame:SetSize(205, 30)
  frame:SetPoint(db.point, UIParent, db.relativePoint, db.x, db.y)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:SetFrameStrata("MEDIUM")

  frame:SetBackdrop({
    bgFile = "Interface/Buttons/WHITE8X8",
    edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
    edgeSize = 12,
  })
  frame:SetBackdropColor(0.05, 0.05, 0.05, 0.85)
  frame:SetBackdropBorderColor(0.3, 0.65, 1, 1)
  frame:SetBackdropBorderColor(0, 0, 0, 0)
  frame:SetBackdropColor(0, 0, 0, 0)

  local check = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
  check:SetSize(26, 26)
  check:SetPoint("LEFT", 5, 0)
  check:SetChecked(db.enabled)
  check.Text:SetText("Auto Accept / Turn In")
  check.Text:ClearAllPoints()
  check.Text:SetPoint("BOTTOMLEFT", check, "BOTTOMRIGHT", 0, 6)
  check.Text:SetTextColor(1, 0.82, 0)
  check:SetHitRectInsets(0, -check.Text:GetStringWidth() - 6, 0, 0)
  check:SetScript("OnClick", function(self)
    db.enabled = self:GetChecked() == true
  end)

  local editMode = false
  local function setEditMode(active)
    editMode = active == true
    frame:EnableMouse(editMode)
    if editMode then
      frame:RegisterForDrag("LeftButton")
    else
      frame:RegisterForDrag()
    end
    check:EnableMouse(not editMode)
    frame:SetBackdropColor(0.05, 0.05, 0.05, editMode and 0.85 or 0)
    frame:SetBackdropBorderColor(0.3, 0.65, 1, editMode and 1 or 0)
  end

  frame:SetScript("OnDragStart", function(self)
    if editMode then
      self:StartMoving()
    end
  end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relativePoint, x, y = self:GetPoint(1)
    db.point = point
    db.relativePoint = relativePoint
    db.x = x
    db.y = y
  end)

  local editModeHooked = false
  local function hookEditMode()
    if editModeHooked or not EditModeManagerFrame then
      return
    end

    editModeHooked = true
    EditModeManagerFrame:HookScript("OnShow", function()
      setEditMode(true)
    end)
    EditModeManagerFrame:HookScript("OnHide", function()
      setEditMode(false)
    end)
    setEditMode(EditModeManagerFrame:IsShown())
  end

  hookEditMode()

  local editModeLoader = CreateFrame("Frame")
  editModeLoader:RegisterEvent("ADDON_LOADED")
  editModeLoader:SetScript("OnEvent", function(self, _, loadedAddon)
    if loadedAddon == "Blizzard_EditMode" then
      hookEditMode()
      self:UnregisterEvent("ADDON_LOADED")
    end
  end)

  return frame
end

local function enableAutoTurnIn()
  local eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("GOSSIP_SHOW")
  eventFrame:RegisterEvent("QUEST_DETAIL")
  eventFrame:RegisterEvent("QUEST_PROGRESS")
  eventFrame:RegisterEvent("QUEST_COMPLETE")
  eventFrame:SetScript("OnEvent", function(_, event)
    if not isEnabled() then
      return
    end

    if event == "GOSSIP_SHOW" then
      if not C_GossipInfo then
        return
      end

      for _, questInfo in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
        if questInfo.isComplete then
          C_GossipInfo.SelectActiveQuest(questInfo.questID)
          return
        end
      end

      local availableQuests = C_GossipInfo.GetAvailableQuests() or {}
      if availableQuests[1] then
        C_GossipInfo.SelectAvailableQuest(availableQuests[1].questID)
      end
    elseif event == "QUEST_DETAIL" then
      AcceptQuest()
    elseif event == "QUEST_PROGRESS" then
      if IsQuestCompletable() then
        CompleteQuest()
      end
    elseif GetNumQuestChoices() <= 1 then
      GetQuestReward(1)
    end
  end)
end

local module = {
  id = "autoQuestTurnIn",
  name = "Auto Accept / Turn In",
  description = "A movable checkbox that controls automatic quest acceptance and turn-in.",
  defaultEnabled = true,
}

function module:OnEnable()
  ensureDB()
  createToggle()
  enableAutoTurnIn()
end

if core and type(core.RegisterModule) == "function" then
  core:RegisterModule(module.id, module)
else
  local startup = CreateFrame("Frame")
  startup:RegisterEvent("ADDON_LOADED")
  startup:SetScript("OnEvent", function(_, _, loadedAddon)
    if loadedAddon == addonName then
      module:OnEnable()
    end
  end)
end
