local _, core = ...
local Midnight = {
  name="Midnight",
  description="Midnight helpers: ST and AoE labels beside your four Corrosive Codex powers.",
  defaultEnabled=true,
}
core.Midnight = Midnight
local events = CreateFrame("Frame")
local hookedFrame
local labels = {}
local POWERS = {
  ["ophidian maw"] = "AoE",
  ["plague of corrosion"] = "AoE",
  ["insidious venom"] = "ST",
  ["ula'tek's gift"] = "ST",
}

local function Clean(text)
  if type(text) ~= "string" then return "" end
  return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|A.-|a", ""):gsub("|T.-|t", "")
    :gsub("’", "'"):gsub("‘", "'"):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function IsCodex(info)
  return type(info) == "table" and Clean(info.questionText):lower():find("corrosive codex", 1, true) ~= nil
end

local function HideLabels()
  for _, label in pairs(labels) do label:Hide() end
end

local function ShowLabel(button, container, name, text)
  local label = labels[button]
  if not label then
    label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetTextColor(0.75, 1, 0.15)
    labels[button] = label
  end
  -- Follow the actual column positions rather than response order.
  local buttonX = button:GetCenter()
  local containerX = container:GetCenter()
  local leftColumn = name == "ophidian maw"
  if buttonX and containerX then leftColumn = buttonX < containerX end
  label:ClearAllPoints()
  if leftColumn then
    label:SetPoint("RIGHT", button, "LEFT", -8, 0)
  else
    label:SetPoint("LEFT", button, "RIGHT", 8, 0)
  end
  label:SetText(text)
  label:Show()
end

local function UpdateButtons(container, option)
  if not container or not container.buttonFramePool or not option then return end
  local names = {}
  for _, buttonInfo in ipairs(option.buttons or {}) do
    names[buttonInfo.id] = Clean(buttonInfo.text):lower()
  end
  for buttonFrame in container.buttonFramePool:EnumerateActive() do
    local button = buttonFrame.Button
    if button and button:IsShown() then
      local name = names[button.buttonID]
      if POWERS[name] then ShowLabel(button, container, name, POWERS[name]) end
    end
  end
end

function Midnight:Refresh()
  HideLabels()
  local frame = _G.PlayerChoiceFrame
  local info = C_PlayerChoice and C_PlayerChoice.GetCurrentPlayerChoiceInfo()
  if not self.enabled or not frame or not frame:IsShown() or not IsCodex(info) then return end
  if frame.OptionButtonsContainer then
    for _, option in ipairs(info.options or {}) do
      if option.selected then UpdateButtons(frame.OptionButtonsContainer, option) end
    end
  end
  if frame.optionPools and frame.optionFrameTemplate then
    for card in frame.optionPools:EnumerateActiveByTemplate(frame.optionFrameTemplate) do
      if card:IsShown() then UpdateButtons(card.OptionButtonsContainer, card.optionInfo) end
    end
  end
end

local function QueueRefresh()
  if not Midnight.enabled then return end
  core:Defer("midnight.codex.refresh", 0, function() Midnight:Refresh() end, "midnight")
end

local function InstallHooks()
  local frame = _G.PlayerChoiceFrame
  if not frame or frame == hookedFrame then return end
  hookedFrame = frame
  frame:HookScript("OnShow", QueueRefresh)
  frame:HookScript("OnHide", HideLabels)
  hooksecurefunc(frame, "SetupOptions", QueueRefresh)
  hooksecurefunc(frame, "OnPageChanged", QueueRefresh)
end

local function OpenCodex()
  Midnight:Refresh()
  local frame = _G.PlayerChoiceFrame
  local info = C_PlayerChoice and C_PlayerChoice.GetCurrentPlayerChoiceInfo()
  if not frame or not frame:IsShown() or not IsCodex(info) then
    print("WhatevrOCD: Open the Corrosive Codex at the altar to see ST and AoE labels beside your powers.")
  end
end

events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_CHOICE_CLOSE" then
    core:CancelDeferredOwner("midnight")
    HideLabels()
  else
    InstallHooks()
    QueueRefresh()
  end
end)

function Midnight:OnEnable()
  self.enabled = true
  for _, event in ipairs({ "ADDON_LOADED", "PLAYER_CHOICE_UPDATE", "PLAYER_CHOICE_CLOSE" }) do events:RegisterEvent(event) end
  core:RegisterSlashSubcommand("codex", OpenCodex)
  InstallHooks()
  QueueRefresh()
end
function Midnight:OnDisable()
  self.enabled = false
  events:UnregisterAllEvents()
  core:CancelDeferredOwner("midnight")
  core:UnregisterSlashSubcommand("codex", OpenCodex)
  HideLabels()
end
core:RegisterModule("midnight", Midnight)
