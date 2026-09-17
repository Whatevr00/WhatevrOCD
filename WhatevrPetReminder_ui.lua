local _, core = ...
local reminder = core.PetReminder
if not reminder then return end

local frame
local icon
local text
local renderedKey
local renderedIcon
local renderedText
local renderedColor

local function colorKey(color)
  return color and table.concat(color, ":") or "class"
end

local function createFrame()
  if frame then return frame end
  local candidate = CreateFrame("Frame", "WhatevrOCDPetReminderFrame", UIParent)
  candidate:SetSize(45, 145)
  candidate:SetPoint("CENTER", UIParent, "CENTER", 0, 300)
  candidate:Hide()

  local newIcon = candidate:CreateTexture(nil, "OVERLAY")
  newIcon:SetSize(54, 54)
  newIcon:SetPoint("CENTER", 0, 20)

  local newText = candidate:CreateFontString(nil, "OVERLAY")
  newText:SetPoint("CENTER", 0, -40)
  newText:SetFont("Fonts\\FRIZQT__.TTF", 32, "OUTLINE")
  newText:SetShadowOffset(1, -1)
  newText:SetShadowColor(0, 0, 0, 1)
  frame,icon,text=candidate,newIcon,newText
  return frame
end

local function setClassColor()
  local color = C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(reminder.playerClass)
  if color then text:SetTextColor(color.r, color.g, color.b) else text:SetTextColor(1, 0, 0) end
end

function reminder:RenderState(state)
  local display = createFrame()
  if not state or state.key == "hidden" then
    if display:IsShown() then display:Hide() end
    renderedKey = "hidden"
    renderedIcon, renderedText, renderedColor = nil, nil, nil
    return
  end

  local nextColor = colorKey(state.color)
  local changed = renderedKey ~= state.key
    or renderedIcon ~= state.icon
    or renderedText ~= state.text
    or renderedColor ~= nextColor
  if changed then
    icon:SetTexture(state.icon)
    text:SetText(state.text)
    if state.color then text:SetTextColor(state.color[1], state.color[2], state.color[3]) else setClassColor() end
    renderedKey = state.key
    renderedIcon = state.icon
    renderedText = state.text
    renderedColor = nextColor
  end
  if not display:IsShown() then display:Show() end
end

function reminder:HideReminder()
  if frame and frame:IsShown() then frame:Hide() end
end

function reminder:InitializeUI()
  createFrame()
end
