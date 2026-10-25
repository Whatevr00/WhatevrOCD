local _, core = ...

-- Private settings registry. The feature pages keep their getters/setters, while
-- no longer depending on Blizzard_Settings or registering Blizzard categories.
local API = { VarType={ Boolean="boolean", Number="number", String="string" }, Default={ True=true, False=false } }
core.SettingsAPI = API
local Panel = { categories={}, callbacks={} }
core.SettingsPanel = Panel
local window, selected

local function Initializer(kind, data)
  local row = { kind=kind, data=data or {} }
  function row:GetData() return self.data end
  function row:SetParentInitializer(parent, predicate) self.parent, self.predicate = parent, predicate end
  function row:IsEnabled()
    return (not self.parent or self.parent:IsEnabled()) and (not self.predicate or self.predicate())
  end
  return row
end

local function Category(parent, name)
  for _, category in ipairs(Panel.categories) do
    if category.parent == parent and category.name == name then return category end
  end
  local category = { name=name, parent=parent, rows={}, id=#Panel.categories+1 }
  function category:GetID() return self.id end
  function category:AddInitializer(row) self.rows[#self.rows+1] = row end
  Panel.categories[#Panel.categories+1] = category
  return category
end

function API.RegisterVerticalLayoutCategory(name) return Category(nil, name) end
function API.RegisterVerticalLayoutSubcategory(parent, name) return Category(parent, name) end
function API.RegisterAddOnCategory() end
function Panel:GetLayout(category) return category end
function API.CreateHeader(category, text)
  local row = Initializer("header", { text=text })
  category:AddInitializer(row)
  return row
end
function API.RegisterProxySetting(_, id, valueType, label, default, getter, setter)
  local setting = { id=id, label=label, default=default, valueType=valueType }
  function setting:GetValue() return getter() end
  function setting:SetValue(value)
    setter(value)
    if Panel.callbacks[id] then Panel.callbacks[id](self, getter()) end
    Panel:RefreshValues()
  end
  return setting
end
function API.RegisterAddOnSetting(category, id, key, storage, valueType, label, default)
  return API.RegisterProxySetting(category, id, valueType, label, default,
    function() return storage[key] end, function(value) storage[key] = value end)
end
function API.SetOnValueChangedCallback(id, callback) Panel.callbacks[id] = callback end
local function Control(category, kind, setting, tooltip, options)
  local row = Initializer(kind, { setting=setting, tooltip=tooltip, options=options })
  category:AddInitializer(row)
  return row
end
function API.CreateCheckbox(category, setting, tooltip) return Control(category, "checkbox", setting, tooltip) end
function API.CreateSlider(category, setting, options, tooltip) return Control(category, "slider", setting, tooltip, options) end
function API.CreateDropdown(category, setting, options, tooltip) return Control(category, "dropdown", setting, tooltip, options) end
function API.CreateSliderOptions(minimum, maximum, step)
  local options = { minimum=minimum, maximum=maximum, step=step }
  function options:SetLabelFormatter(_, formatter) self.formatter=formatter end
  return options
end
function API.CreateControlTextContainer()
  local container = { values={} }
  function container:Add(value, label) self.values[#self.values+1]={ value=value, label=label } end
  function container:GetData() return self.values end
  return container
end
function API.CreateElementInitializer(_, data) return Initializer("custom", data) end
function API.CreateCallbackHandleContainer() return {} end

local function Text(parent, font, text, x, y, width)
  local label = parent:CreateFontString(nil, "ARTWORK", font)
  label:SetPoint("TOPLEFT", x, y)
  label:SetWidth(width)
  label:SetJustifyH("LEFT")
  label:SetWordWrap(true)
  label:SetText(text or "")
  return label
end

local function MakeScroll(parent, left, top, right, bottom)
  local scroll = CreateFrame("ScrollFrame", nil, parent)
  scroll:SetPoint("TOPLEFT", left, top)
  scroll:SetPoint("BOTTOMRIGHT", right, bottom)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(1, 1)
  scroll:SetScrollChild(content)
  local bar = CreateFrame("EventFrame", nil, scroll, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 5, 0)
  bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 5, 0)
  ScrollUtil.InitScrollFrameWithScrollBar(scroll, bar)
  scroll:HookScript("OnSizeChanged", function(self, width) content:SetWidth(width) end)
  return scroll, content
end

local function CreateRow(row, parent, width)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetWidth(width)
  row.frame = frame
  local data = row.data
  if row.kind == "header" then
    Text(frame, "GameFontNormalLarge", data.text, 8, -10, width-16)
    frame:SetHeight(40)
  elseif row.kind == "custom" then
    frame.Title = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame:SetHeight(row.GetExtent and row:GetExtent() or 40)
    frame.blocker = CreateFrame("Frame", nil, frame)
    frame.blocker:SetAllPoints(); frame.blocker:SetFrameLevel(frame:GetFrameLevel()+20)
    frame.blocker:EnableMouse(true); frame.blocker:Hide()
  else
    local checkbox = row.kind == "checkbox"
    local label = Text(frame, "GameFontHighlight", data.setting.label, checkbox and 36 or 8, -8, width-(checkbox and 48 or 20))
    label:SetTextColor(1, 1, 1)
    local description = Text(frame, "GameFontHighlightSmall", data.tooltip, checkbox and 36 or 8, -12-label:GetStringHeight(), width-(checkbox and 48 or 20))
    description:SetTextColor(0.6, 0.6, 0.6)
    local textHeight = 18+label:GetStringHeight()+(data.tooltip and description:GetStringHeight() or 0)
    frame:SetHeight(textHeight+(checkbox and 10 or 42))
    if checkbox then
      local check = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
      check:SetSize(30, 30); check:SetPoint("TOPLEFT", 0, -2)
      check:SetScript("OnClick", function(self) data.setting:SetValue(self:GetChecked() == true) end)
      -- The whole label and description are clickable, like Blizzard's options.
      local hit = CreateFrame("Button", nil, frame)
      hit:SetPoint("TOPLEFT", 34, 0); hit:SetPoint("BOTTOMRIGHT")
      hit:SetScript("OnClick", function() if row:IsEnabled() then data.setting:SetValue(not data.setting:GetValue()) end end)
      frame.control = check
    elseif row.kind == "slider" then
      local slider = CreateFrame("Slider", nil, frame, "MinimalSliderTemplate")
      slider:SetPoint("TOPLEFT", 12, -textHeight-4); slider:SetSize(width-100, 17)
      slider:SetMinMaxValues(data.options.minimum, data.options.maximum)
      slider:SetValueStep(data.options.step); slider:SetObeyStepOnDrag(true)
      slider.Low = slider:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
      slider.Low:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, 0)
      slider.Low:SetText(tostring(data.options.minimum))
      slider.High = slider:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
      slider.High:SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT", 0, 0)
      slider.High:SetText(tostring(data.options.maximum))
      local valueText = Text(frame, "GameFontHighlightSmall", "", width-72, -textHeight-6, 65)
      slider:SetScript("OnValueChanged", function(_, value)
        if frame.refreshing then return end
        local step = data.options.step
        value = math.max(data.options.minimum, math.min(data.options.maximum,
          data.options.minimum + math.floor((value-data.options.minimum)/step+0.5)*step))
        data.setting:SetValue(value)
      end)
      frame.control, frame.valueText = slider, valueText
    else
      local dropdown = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
      dropdown:SetPoint("TOPLEFT", 8, -textHeight); dropdown:SetWidth(math.min(width-24, 390))
      dropdown:SetupMenu(function(_, root)
        for _, option in ipairs(data.options()) do
          root:CreateRadio(option.label, function() return data.setting:GetValue() == option.value end,
            function() data.setting:SetValue(option.value) end)
        end
      end)
      frame.control = dropdown
    end
  end
  return frame
end

function Panel:RefreshValues()
  if not window or not window:IsShown() or not selected then return end
  for _, row in ipairs(selected.rows) do
    local frame, data = row.frame, row.data
    if frame and frame:IsShown() then
      local enabled = row:IsEnabled() and true or false
      frame:SetAlpha(enabled and 1 or 0.45)
      if frame.control then
        frame.control:SetEnabled(enabled)
        frame.refreshing = true
        if row.kind == "checkbox" then frame.control:SetChecked(data.setting:GetValue())
        elseif row.kind == "slider" then
          local value = data.setting:GetValue()
          frame.control:SetValue(value)
          frame.valueText:SetText(data.options.formatter and data.options.formatter(value) or string.format("%.2f", value):gsub("%.?0+$", ""))
        else frame.control:GenerateMenu() end
        frame.refreshing = false
      elseif row.kind == "custom" and row.InitFrame then
        row:InitFrame(frame)
        frame.blocker:SetShown(not enabled)
      end
    end
  end
end

function Panel:Select(category)
  selected = category
  if not window then return end
  window.heading:SetText(category.parent and category.name or "Modules")
  for _, entry in ipairs(self.categories) do
    for _, row in ipairs(entry.rows) do if row.frame then row.frame:Hide() end end
  end
  local y = 0
  for _, row in ipairs(category.rows) do
    local frame = row.frame or CreateRow(row, window.content, window.content:GetWidth())
    frame:ClearAllPoints(); frame:SetPoint("TOPLEFT", 0, -y); frame:Show()
    y = y + frame:GetHeight()+4
  end
  window.content:SetHeight(math.max(1, y))
  window.scroll:SetVerticalScroll(0)
  self:RefreshNavigation()
  self:RefreshValues()
end

function Panel:RefreshNavigation()
  for _, button in ipairs(window.navButtons) do button:Hide() end
  local y, count = 0, 0
  local function Add(category, depth)
    count = count+1
    local button = window.navButtons[count]
    if not button then
      button = CreateFrame("Button", nil, window.navigation, "BackdropTemplate")
      button:SetBackdrop({ bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", tile=false, edgeSize=1, insets={left=1,right=1,top=1,bottom=1} })
      button.label = Text(button, "GameFontHighlight", "", 10, -8, 180)
      button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      window.navButtons[count] = button
    end
    button:SetPoint("TOPLEFT", depth*12, -y); button:SetSize(220-depth*12, 32)
    button.label:SetWidth(200-depth*12)
    button.label:SetText(category.parent and category.name or "Modules")
    local active = selected == category
    button:SetBackdropColor(0.13, 0.12, 0.10, 1)
    button:SetBackdropBorderColor(active and 1 or 0.4, active and 0.82 or 0.37, active and 0 or 0.30)
    button.label:SetTextColor((depth == 0 or active) and 1 or 0.92, (depth == 0 or active) and 0.82 or 0.92, (depth == 0 or active) and 0 or 0.92)
    button:SetScript("OnClick", function() Panel:Select(category) end)
    button:Show(); y=y+34
  end
  local function AddCategory(category, depth)
    Add(category, depth)
    local expanded = selected == category
    local ancestor = selected and selected.parent
    while ancestor do if ancestor == category then expanded=true end; ancestor=ancestor.parent end
    if expanded then
      if category.parent then
        -- Only separately registered pages belong in navigation. Section headers
        -- stay within their category's single scrolling page.
        for _, child in ipairs(self.categories) do if child.parent == category then AddCategory(child, depth+1) end end
      end
    end
  end
  -- The registry root is the Modules page; its immediate children are top-level categories.
  for _, category in ipairs(self.categories) do
    if not category.parent or not category.parent.parent then AddCategory(category, 0) end
  end
  window.navigation:SetHeight(math.max(1, y))
end

local function CreateWindow()
  local frame = CreateFrame("Frame", "WhatevrOCD_Settings", UIParent, "ButtonFrameTemplate")
  frame:Hide(); frame:SetSize(1000, 720); frame:SetPoint("CENTER"); frame:SetTitle("WhatevrOCD Settings")
  frame:SetToplevel(true); frame:SetClampedToScreen(true); frame:SetMovable(true); frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving); frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(frame) end
  if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(frame) end
  if frame.Inset then frame.Inset:Hide() end
  local left = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
  left:SetPoint("TOPLEFT", 8, -32); left:SetPoint("BOTTOMLEFT", 8, 30); left:SetWidth(260)
  local right = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 5, 0); right:SetPoint("BOTTOMRIGHT", -8, 30)
  frame.navScroll, frame.navigation = MakeScroll(left, 8, -8, -30, 8)
  frame.navigation:SetWidth(220)
  frame.heading = Text(right, "GameFontNormalLarge", "", 16, -14, 650)
  frame.scroll, frame.content = MakeScroll(right, 10, -44, -30, 10)
  frame.content:SetWidth(670)
  frame.navButtons = {}
  Text(frame, "GameFontHighlightSmall", "Changes apply immediately.    /what settings", 18, -697, 950):SetTextColor(0.6, 0.6, 0.6)
  frame:SetScript("OnShow", function() if selected then Panel:Select(selected) end end)
  UISpecialFrames[#UISpecialFrames+1] = "WhatevrOCD_Settings"
  window = frame
  return frame
end

function Panel:Show(id)
  local category
  for _, entry in ipairs(self.categories) do if entry.id == id or entry.name == id then category=entry; break end end
  category = category or selected or self.categories[1]
  if not category then return end
  local frame = window or CreateWindow()
  selected = category
  frame:Show()
  self:Select(category)
  frame:Raise()
end
function API.OpenToCategory(id) Panel:Show(id) end
