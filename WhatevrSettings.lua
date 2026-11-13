-- Feature bundle. Sections keep independent local scopes and original load order.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrSettings.lua
local _, core = ...

-- Private settings registry. The feature pages keep their getters/setters, while
-- no longer depending on Blizzard_Settings or registering Blizzard categories.
local API = { VarType={ Boolean="boolean", Number="number", String="string" }, Default={ True=true, False=false } }
core.SettingsAPI = API
local Panel = { categories={}, callbacks={} }
core.SettingsPanel = Panel
local window, selected

local function TitleCaseLabel(text)
  if type(text)~="string" or text:find("|",1,true) or text:find("/%a") then return text end
  return (text:gsub("%a[%w']*",function(word) return word:sub(1,1):upper()..word:sub(2) end))
end
API.TitleCaseLabel=TitleCaseLabel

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
  local row = Initializer("header", { text=TitleCaseLabel(text) })
  category:AddInitializer(row)
  return row
end
function API.CreateText(category, text, description)
  local row = Initializer("text", { text=text, tooltip=description })
  category:AddInitializer(row)
  return row
end
function API.RegisterProxySetting(_, id, valueType, label, default, getter, setter)
  local setting = { id=id, label=TitleCaseLabel(label), default=default, valueType=valueType }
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

local function ChevronButton(parent,direction)
  local button=CreateFrame("Button",nil,parent)
  button:SetSize(20,20)
  button.chevrons={}
  for index=1,2 do
    local texture=button:CreateTexture(nil,"ARTWORK")
    texture:SetSize(9,2)
    texture:SetPoint("CENTER",index==1 and -3 or 3,0)
    texture:SetRotation((index==1 and 1 or -1)*direction*math.pi/4)
    button.chevrons[index]=texture
  end
  local function Color(hovered)
    local enabled=button:IsEnabled()
    for _,texture in ipairs(button.chevrons) do
      texture:SetColorTexture(enabled and 1 or 0.4,enabled and (hovered and 1 or 0.82) or 0.4,enabled and (hovered and 1 or 0) or 0.4,1)
    end
  end
  button:SetScript("OnEnter",function() Color(true) end)
  button:SetScript("OnLeave",function() Color(false) end)
  button:SetScript("OnEnable",function() Color(false) end)
  button:SetScript("OnDisable",function() Color(false) end)
  Color(false)
  return button
end

local function LayoutRow(row, width)
  local frame = row.frame
  frame:SetWidth(width)
  if row.kind == "header" or row.kind=="subheader" then
    frame.label:SetWidth(width-(row.data.action and 180 or 24))
    frame:SetHeight(math.max(row.kind=="subheader" and 32 or 40, frame.label:GetStringHeight()+(row.kind=="subheader" and 18 or 22)))
  elseif row.kind == "custom" then
    frame:SetHeight(row.GetExtent and row:GetExtent() or 40)
  else
    if row.data.getLabel then
      local label,link=row.data.getLabel()
      frame.label:SetText(label);frame.itemLink=link
    end
    local checkbox = row.kind == "checkbox"
    local inset = (checkbox or row.kind=="slider") and 36 or 8
    if row.kind=="slider" then inset=math.max(inset,frame.valueText:GetWidth()+6) end
    frame.label:ClearAllPoints();frame.label:SetPoint("TOPLEFT",inset,-8)
    local right=row.data.moveOrder and 36 or 12
    frame.label:SetWidth(width-inset-right)
    frame.description:SetWidth(width-inset-right)
    frame.description:ClearAllPoints()
    frame.description:SetPoint("TOPLEFT", inset, -12-frame.label:GetStringHeight())
    local textHeight = 18+frame.label:GetStringHeight()+(row.data.tooltip and frame.description:GetStringHeight() or 0)
    frame:SetHeight(textHeight+(row.kind=="text" and 0 or checkbox and 10 or 42))
    if row.data.moveOrder then frame:SetHeight(math.max(48,frame:GetHeight())) end
    if row.kind == "slider" then
      frame.control:ClearAllPoints()
      frame.control:SetPoint("TOPLEFT", inset+4, -textHeight-4)
      frame.control:SetWidth(math.max(80, width-inset-20))
      frame.valueText:ClearAllPoints()
      frame.valueText:SetPoint("TOPLEFT", 0, -8)
    elseif row.kind == "dropdown" then
      frame.control:ClearAllPoints()
      frame.control:SetPoint("TOPLEFT", 8, -textHeight)
      frame.control:SetWidth(math.min(width-24, 390))
    end
  end
end

local function CreateRow(row, parent, width)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetWidth(width)
  row.frame = frame
  local data = row.data
  if row.kind == "header" or row.kind=="subheader" then
    frame.label = Text(frame, row.kind=="subheader" and "GameFontNormal" or "GameFontNormalLarge", data.text, 12, -10, width-24)
    local divider = frame:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0.6, 0.49, 0.25, 0.5)
    divider:SetPoint("BOTTOMLEFT", 12, 2); divider:SetPoint("BOTTOMRIGHT", -12, 2); divider:SetHeight(1)
    frame:SetHeight(40)
    if data.action then
      frame.actionButton=CreateFrame("Button",nil,frame,"SharedButtonTemplate")
      frame.actionButton:SetSize(148,26);frame.actionButton:SetPoint("TOPRIGHT",-12,-4)
      frame.actionButton:SetText(data.action.label)
      frame.actionButton:SetScript("OnClick",data.action.callback)
    end
  elseif row.kind == "custom" then
    frame.Title = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame:SetHeight(row.GetExtent and row:GetExtent() or 40)
    frame.blocker = CreateFrame("Frame", nil, frame)
    frame.blocker:SetAllPoints(); frame.blocker:SetFrameLevel(frame:GetFrameLevel()+20)
    frame.blocker:EnableMouse(true); frame.blocker:Hide()
  else
    local checkbox = row.kind == "checkbox"
    local inset = (checkbox or row.kind=="slider") and 36 or 8
    local label = Text(frame, "GameFontHighlight", row.kind=="text" and data.text or data.setting.label, inset, -8, width-inset-12)
    label:SetTextColor(1, 1, 1)
    local description = Text(frame, "GameFontHighlightSmall", data.tooltip, inset, -12-label:GetStringHeight(), width-inset-12)
    frame.label, frame.description = label, description
    description:SetTextColor(0.6, 0.6, 0.6)
    local textHeight = 18+label:GetStringHeight()+(data.tooltip and description:GetStringHeight() or 0)
    frame:SetHeight(textHeight+(row.kind=="text" and 0 or checkbox and 10 or 42))
    if checkbox then
      local check = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
      check:SetSize(30, 30); check:SetPoint("TOPLEFT", 0, -2)
      check:SetScript("OnClick", function(self) data.setting:SetValue(self:GetChecked() == true) end)
      -- The whole label and description are clickable, like Blizzard's options.
      local hit = CreateFrame("Button", nil, frame)
      hit:SetPoint("TOPLEFT", 34, 0); hit:SetPoint("BOTTOMRIGHT",data.moveOrder and -32 or 0,0)
      hit:SetScript("OnClick", function(self,button)
        if data.itemID then
          local link=frame.itemLink or "item:"..data.itemID
          if HandleModifiedItemClick and HandleModifiedItemClick(link) then return end
          if SetItemRef then SetItemRef(link:match("|H(.-)|h") or link,data.setting.label,button or "LeftButton",self) end
        elseif row:IsEnabled() then data.setting:SetValue(not data.setting:GetValue()) end
      end)
      if data.itemID then
        hit:SetScript("OnEnter",function(self)
          GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
          GameTooltip:SetHyperlink(frame.itemLink or "item:"..data.itemID)
          GameTooltip:Show()
        end)
        hit:SetScript("OnLeave",GameTooltip_Hide)
      end
      frame.hit=hit
      if data.moveOrder then
        frame.orderUp=ChevronButton(frame,1)
        frame.orderDown=ChevronButton(frame,-1)
        frame.orderUp:SetSize(20,20);frame.orderUp:SetPoint("TOPRIGHT",-4,-2)
        frame.orderDown:SetSize(20,20);frame.orderDown:SetPoint("TOPRIGHT",-4,-24)
        frame.orderUp:SetScript("OnClick",function() if row:IsEnabled() and data.canMoveOrder(-1) then data.moveOrder(-1) end end)
        frame.orderDown:SetScript("OnClick",function() if row:IsEnabled() and data.canMoveOrder(1) then data.moveOrder(1) end end)
      end
      frame.control = check
    elseif row.kind == "slider" then
      local slider = CreateFrame("Slider", nil, frame, "MinimalSliderTemplate")
      slider:SetPoint("TOPLEFT", 40, -textHeight-4); slider:SetSize(width-56, 17)
      slider:SetMinMaxValues(data.options.minimum, data.options.maximum)
      slider:SetValueStep(data.options.step); slider:SetObeyStepOnDrag(true)
      slider.Low = slider:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
      slider.Low:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, 0)
      slider.Low:SetText(tostring(data.options.minimum))
      slider.High = slider:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
      slider.High:SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT", 0, 0)
      slider.High:SetText(tostring(data.options.maximum))
      local valueText = Text(frame, "GameFontHighlightLarge", "", 0, -8, 30)
      valueText:SetJustifyH("CENTER")
      slider:SetScript("OnValueChanged", function(_, value)
        if frame.refreshing then return end
        local step = data.options.step
        value = math.max(data.options.minimum, math.min(data.options.maximum,
          data.options.minimum + math.floor((value-data.options.minimum)/step+0.5)*step))
        data.setting:SetValue(value)
      end)
      frame.control, frame.valueText = slider, valueText
    elseif row.kind == "dropdown" then
      local dropdown = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
      dropdown:SetPoint("TOPLEFT", 8, -textHeight); dropdown:SetWidth(math.min(width-24, 390))
      dropdown:SetupMenu(function(_, root)
        for _, option in ipairs(data.options()) do
          root:CreateRadio(TitleCaseLabel(option.label), function() return data.setting:GetValue() == option.value end,
            function() data.setting:SetValue(option.value) end)
        end
      end)
      frame.control = dropdown
    end
  end
  LayoutRow(row, width)
  return frame
end

local function SetControlEnabled(control,enabled)
  if not control.IsEnabled or control:IsEnabled()~=enabled then control:SetEnabled(enabled) end
end
function Panel:RefreshValues()
  if not window or not window:IsShown() or not selected then return end
  local relayout=false
  for _, row in ipairs(selected.rows) do
    local frame, data = row.frame, row.data
    if frame and frame:IsShown() then
      local enabled = row:IsEnabled() and true or false
      local alpha=enabled and 1 or 0.45
      if not frame.GetAlpha or frame:GetAlpha()~=alpha then frame:SetAlpha(alpha) end
      if frame.orderUp then
        SetControlEnabled(frame.orderUp,enabled and data.canMoveOrder(-1) and true or false)
        SetControlEnabled(frame.orderDown,enabled and data.canMoveOrder(1) and true or false)
      end
      if frame.control then
        SetControlEnabled(frame.control,enabled)
        frame.refreshing = true
        if row.kind == "checkbox" then
          local value=data.setting:GetValue()
          if not frame.control.GetChecked or frame.control:GetChecked()~=value then frame.control:SetChecked(value) end
        elseif row.kind == "slider" then
          local value = data.setting:GetValue()
          if not frame.control.GetValue or frame.control:GetValue()~=value then frame.control:SetValue(value) end
          local text=data.options.formatter and data.options.formatter(value) or string.format("%.2f",value):gsub("%.?0+$","")
          if frame.valueText:GetText()~=text then frame.valueText:SetText(text) end
          local textWidth=frame.valueText.GetUnboundedStringWidth and frame.valueText:GetUnboundedStringWidth() or #frame.valueText:GetText()*10
          local valueWidth=math.max(30,math.ceil(textWidth)+4)
          if frame.valueText:GetWidth()~=valueWidth then frame.valueText:SetWidth(valueWidth);relayout=true end
        else frame.control:GenerateMenu() end
        frame.refreshing = false
      elseif row.kind == "custom" and row.InitFrame then
        local oldHeight = data.dynamicHeight and frame:GetHeight()
        row:InitFrame(frame)
        if oldHeight and frame:GetHeight() ~= oldHeight then relayout = true end
        frame.blocker:SetShown(not enabled)
      end
    end
  end
  if relayout then self:Layout() end
end

local function NewOptionsInset()
  local inset=CreateFrame("Frame",nil,window.content,"InsetFrameTemplate")
  inset:SetFrameLevel(window.content:GetFrameLevel())
  if inset.Bg then inset.Bg:Hide() end
  inset.fill=inset:CreateTexture(nil,"BACKGROUND",nil,1)
  inset.fill:SetPoint("TOPLEFT",4,-4)
  inset.fill:SetPoint("BOTTOMRIGHT",-4,4)
  inset.fill:SetColorTexture(0.12,0.115,0.10,1)
  return inset
end

local function StyleMasterHeader(frame)
  frame.label:SetFontObject("GameFontNormalLarge")
  frame.label:SetTextColor(1,0.82,0)
  if not frame.headerDivider then
    frame.headerDivider=frame:CreateTexture(nil,"ARTWORK")
    frame.headerDivider:SetColorTexture(0.6,0.49,0.25,0.6)
    frame.headerDivider:SetPoint("BOTTOMLEFT",0,-8)
    frame.headerDivider:SetPoint("BOTTOMRIGHT",0,-8)
    frame.headerDivider:SetHeight(1)
  end
end

-- One bordered inset contains the master header and options down each column.
local function LayoutOptionsInset(category, width, columns)
  local inset=window.optionsInset
  if not inset then
    inset=NewOptionsInset()
    window.optionsInset=inset
  end
  local gap,padding=16,12
  local cellWidth=(width-padding*2-gap*(columns-1))/columns
  local function Place(row,x,y,rowWidth)
    local frame=row.frame or CreateRow(row,window.content,rowWidth)
    LayoutRow(row,rowWidth)
    row.layoutY=y
    frame:ClearAllPoints();frame:SetPoint("TOPLEFT",x,-y);frame:Show()
    return frame:GetHeight()
  end
  local top=0
  if category.rows[1] then
    local row=category.rows[1]
    local frame=row.frame or CreateRow(row,window.content,width-24)
    StyleMasterHeader(frame)
    top=Place(category.rows[1],12,8,width-24)+24
  end
  inset:ClearAllPoints();inset:SetPoint("TOPLEFT",0,0);inset:SetWidth(width)
  local perColumn=math.max(1,math.ceil((#category.rows-1)/columns))
  local bottom=top+padding
  for column=1,columns do
      local x=padding+(column-1)*(cellWidth+gap)
      local y=top+padding
      for index=2+(column-1)*perColumn,math.min(1+column*perColumn,#category.rows) do
        y=y+Place(category.rows[index],x,y,cellWidth)+10
      end
      bottom=math.max(bottom,y-10)
  end
  local height=bottom+padding
  inset:SetHeight(height);inset:Show()
  window.content:SetHeight(height)
  window.sections={};window.sectionMenu:Hide()
end

-- Keep sections intact in columns. Large forms and custom editors use the full
-- page; their ordinary controls can share rows, while custom controls span both.
function Panel:Layout()
  if not window or not selected or self.layingOut then return end
  self.layingOut = true
  local width = math.max(280, window.content:GetWidth())
  local gap, padding = 16, 8
  local columns = width >= 740 and 2 or 1
  local columnWidth = (width-gap*(columns-1))/columns
  if selected.layout=="optionsInset" then
    LayoutOptionsInset(selected,width,columns)
    self.layingOut=false
    return
  end
  local sections, section = {}, nil
  for _, row in ipairs(selected.rows) do
    if row.kind == "header" or not section then
      section = {rows={}, header=row.kind=="header" and row or nil}
      sections[#sections+1] = section
    end
    if row.kind ~= "header" then section.rows[#section.rows+1] = row end
    if row.kind == "custom" then section.custom = true end
  end
  for index=#sections,1,-1 do
    if #sections[index].rows==0 then
      local header=sections[index].header
      if header and header.frame then header.frame:Hide() end
      table.remove(sections,index)
    end
  end
  window.sections=sections
  local bottoms = {0, 0}
  local measurements
  local function Measure(row,rowWidth)
    -- Dependencies affect width and indentation, but measuring never moves rows.
    local alignment=row.alignWith or row
    local indent=alignment.parent and (alignment.kind=="slider" and 0 or alignment.kind=="checkbox" and 16 or 28) or 0
    rowWidth=rowWidth-indent
    local frame=row.frame or CreateRow(row,window.content,rowWidth)
    local measured=measurements and measurements[row]
    if measured and measured.width==rowWidth then return frame,measured.height,indent end
    LayoutRow(row,rowWidth)
    local height=frame:GetHeight()
    if measurements then measurements[row]={width=rowWidth,height=height} end
    return frame,height,indent
  end
  local function Place(row,x,y,rowWidth)
    local frame,height,indent=Measure(row,rowWidth)
    row.layoutY=y
    frame:ClearAllPoints();frame:SetPoint("TOPLEFT",x+indent,-y);frame:Show()
    return height
  end
  for _, block in ipairs(sections) do
    measurements=block.header and block.header.layoutBalancedColumns and {} or nil
    local first=block.rows[1]
    local master=#block.rows>1 and first.kind=="checkbox" and first.sectionMaster and first or nil
    if first.kind=="checkbox" and not master then
      local dependent,onlyDependents=false,true
      for index=2,#block.rows do
        local child=block.rows[index]
        if child.kind~="custom" then
          local parent=child.parent
          while parent and parent~=first do parent=parent.parent end
          if parent==first then dependent=true else onlyDependents=false end
        end
      end
      if dependent and onlyDependents then master=first end
    end
    if first.keepSectionHeader then master=nil end
    block.master=master
    local preferred = block.header and block.header.layoutColumn
    local pinned = columns==2 and (preferred==1 or preferred==2)
    local full = columns==1 or block.header and block.header.layoutFullWidth
      or not pinned and (#sections==1 or not (block.header and block.header.layoutCompact) and (block.custom or #block.rows>=12))
    local lane = pinned and preferred or not full and bottoms[2]<bottoms[1] and 2 or 1
    local x = (lane-1)*(columnWidth+gap)
    local y = full and math.max(bottoms[1],bottoms[2]) or bottoms[lane]
    local start, blockWidth = y, full and width or columnWidth
    if full then x=0 end
    local anchor=block.header or first
    local inset=anchor.sectionInset
    if not inset then inset=NewOptionsInset();anchor.sectionInset=inset end
    inset:ClearAllPoints();inset:SetPoint("TOPLEFT",x,-start);inset:SetWidth(blockWidth);inset:Show()
    y=y+8
    if master then
      local frame=master.frame or CreateRow(master,window.content,blockWidth-padding*2)
      StyleMasterHeader(frame)
      if block.header then
        block.header.layoutY=y
        if block.header.frame then block.header.frame:Hide() end
      end
      y=y+Place(master,x+padding,y,blockWidth-padding*2)+16
    elseif block.header then y=y+Place(block.header,x+4,y,blockWidth-8)+8 end
    local innerWidth = blockWidth-padding*2
    local paired = full and columns==2 and not (block.header and block.header.layoutSingleColumn)
    local cellWidth = paired and (innerWidth-gap)/2 or innerWidth
    local pending, pendingHeight
    -- A toggle and its dependent fields belong in the same column. Treat them
    -- as a single group when pairing controls in a wide section.
    local groups, membership = {}, {}
    for _, row in ipairs(block.rows) do
      if row~=master then
        local group = row.kind~="custom" and ((row.alignWith and membership[row.alignWith]) or (row.parent and membership[row.parent]))
        if not group then group={}; groups[#groups+1]=group end
        group[#group+1]=row; membership[row]=group
      end
    end
    local function PlaceGroup(group, groupX, groupY, groupWidth)
      local height=0
      for _, row in ipairs(group) do height=height+Place(row,groupX,groupY+height,groupWidth)+6 end
      return height
    end
    if (master or block.header and block.header.layoutColumnFlow) and paired and not block.custom then
      local perColumn=math.max(1,math.ceil(#groups/2))
      if block.header and block.header.layoutBalancedColumns and #groups>1 then
        local heights,total={},0
        for index,group in ipairs(groups) do
          local height=0
          for _,row in ipairs(group) do
            local _,rowHeight=Measure(row,cellWidth)
            height=height+rowHeight+6
          end
          heights[index]=height
          total=total+heights[index]
        end
        local left,best=0,math.huge
        for index=1,#groups-1 do
          left=left+heights[index]
          local difference=math.abs(total-2*left)
          if difference<best then perColumn=index;best=difference end
        end
      end
      local bottom=y
      for column=1,2 do
        local groupY=y
        for index=column==1 and 1 or perColumn+1,column==1 and perColumn or #groups do
          groupY=groupY+PlaceGroup(groups[index],x+padding+(column-1)*(cellWidth+gap),groupY,cellWidth)
        end
        bottom=math.max(bottom,groupY)
      end
      y=bottom
    else
      for _, group in ipairs(groups) do
        if group[1].kind == "custom" then
          if pending then y=y+pendingHeight; pending=nil end
          y=y+PlaceGroup(group,x+padding,y,innerWidth)
        elseif paired then
          if not pending then
            pendingHeight=PlaceGroup(group,x+padding,y,cellWidth); pending=true
          else
            y=y+math.max(pendingHeight,PlaceGroup(group,x+padding+cellWidth+gap,y,cellWidth))
            pending=nil
          end
        else y=y+PlaceGroup(group,x+padding,y,innerWidth) end
      end
      if pending then y=y+pendingHeight end
    end
    y=y+padding
    inset:SetHeight(y-start)
    if full then bottoms[1],bottoms[2]=y+gap,y+gap else bottoms[lane]=y+gap end
  end
  window.content:SetHeight(math.max(1, math.max(bottoms[1],bottoms[2])-gap))
  if window.sectionMenu then
    window.sectionMenu:SetShown(#sections>=3)
    window.sectionMenu:GenerateMenu()
  end
  self.layingOut = false
end

function Panel:Select(category)
  local target
  if self.ResolveCategory then category,target=self:ResolveCategory(category) end
  selected = category
  if not window then return end
  if window.optionsInset then window.optionsInset:Hide() end
  window.heading:SetText(category.parent and category.name or "Modules")
  for _, entry in ipairs(self.categories) do
    for _, row in ipairs(entry.rows) do
      if row.frame then row.frame:Hide() end
      if row.sectionInset then row.sectionInset:Hide() end
    end
  end
  for _,page in pairs(self.pageCache or {}) do
    for _,header in pairs(page.headers) do
      if header.frame then header.frame:Hide() end
      if header.sectionInset then header.sectionInset:Hide() end
    end
  end
  self:Layout()
  window:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
  for _,row in ipairs(category.rows) do
    if row.data.itemID then window:RegisterEvent("GET_ITEM_INFO_RECEIVED");break end
  end
  local maximum=math.max(0,window.content:GetHeight()-window.scroll:GetHeight())
  window.scroll:SetVerticalScroll(target and math.min(target.layoutY or 0,maximum) or 0)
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
      button.label = Text(button, "GameFontHighlight", "", 10, -8, 170)
      button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      window.navButtons[count] = button
    end
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", depth*12, -y); button:SetSize(190-depth*12, 32)
    button.label:SetWidth(170-depth*12)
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
        -- Section headings stay on the page; only registered pages belong here.
        local children = {}
        for _, child in ipairs(self.categories) do if child.parent == category then children[#children+1]=child end end
        table.sort(children,function(a,b) return a.name<b.name end)
        for _, child in ipairs(children) do AddCategory(child, depth+1) end
      end
    end
  end
  if self.GetDisplayPages then
    for _,page in ipairs(self:GetDisplayPages()) do
      y=y+(page.navigationGap or 0)
      Add(page,0)
    end
    window.navigation:SetHeight(math.max(1,y))
    return
  end
  -- The registry root is the Modules page; its immediate children are top-level categories.
  local top = {}
  for _, category in ipairs(self.categories) do
    if not category.parent then AddCategory(category,0)
    elseif not category.parent.parent then top[#top+1]=category end
  end
  table.sort(top,function(a,b) return a.name<b.name end)
  for _, category in ipairs(top) do AddCategory(category,0) end
  window.navigation:SetHeight(math.max(1, y))
end

local function CreateWindow()
  local frame = CreateFrame("Frame", "WhatevrOCD_Settings", UIParent, "ButtonFrameTemplate")
  local width = math.min(1180, math.max(600, UIParent:GetWidth()-32))
  local height = math.min(780, math.max(400, UIParent:GetHeight()-48))
  frame:Hide(); frame:SetSize(width, height); frame:SetPoint("CENTER"); frame:SetTitle("WhatevrOCD Settings")
  frame:SetToplevel(true); frame:SetClampedToScreen(true); frame:SetMovable(true); frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving); frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(frame) end
  if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(frame) end
  if frame.Inset then frame.Inset:Hide() end
  local left = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
  left:SetPoint("TOPLEFT", 8, -32); left:SetPoint("BOTTOMLEFT", 8, 30); left:SetWidth(230)
  local right = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 5, 0); right:SetPoint("BOTTOMRIGHT", -8, 30)
  frame.navScroll, frame.navigation = MakeScroll(left, 8, -8, -30, 8)
  frame.navigation:SetWidth(190)
  frame.heading = Text(right, "GameFontNormalLarge", "", 16, -14, width-530)
  frame.sectionMenu = CreateFrame("DropdownButton",nil,right,"WowStyle1DropdownTemplate")
  frame.sectionMenu:SetPoint("TOPRIGHT",-12,-8); frame.sectionMenu:SetWidth(190)
  frame.sectionMenu:SetDefaultText("Jump To Section")
  frame.sectionMenu:SetupMenu(function(_,menu)
    for _,block in ipairs(frame.sections or {}) do
      if block.header then
        local header=block.header
        menu:CreateButton(header.data.text,function()
          local maximum=math.max(0,frame.content:GetHeight()-frame.scroll:GetHeight())
          frame.scroll:SetVerticalScroll(math.min(header.layoutY or 0,maximum))
        end)
      end
    end
  end)
  frame.scroll, frame.content = MakeScroll(right, 10, -44, -30, 10)
  frame.content:SetWidth(width-293)
  frame.layoutWidth=frame.content:GetWidth()
  frame.content:HookScript("OnSizeChanged", function(_,newWidth)
    if newWidth==frame.layoutWidth then return end
    frame.layoutWidth=newWidth
    if window and window:IsShown() then Panel:Layout(); Panel:RefreshValues() end
  end)
  frame.navButtons = {}
  local footer=Text(frame, "GameFontHighlightSmall", "Changes apply immediately.    /what settings", 18, 0, width-36)
  footer:ClearAllPoints(); footer:SetPoint("BOTTOMLEFT",18,12)
  footer:SetTextColor(0.6, 0.6, 0.6)
  frame:SetScript("OnShow", function() if selected then Panel:Select(selected) end end)
  frame:SetScript("OnHide",function() frame:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end)
  frame:SetScript("OnEvent",function(_,event,itemID,success)
    if event~="GET_ITEM_INFO_RECEIVED" or not success or not selected then return end
    for _,row in ipairs(selected.rows) do
      if row.data.itemID==itemID then Panel:Layout();Panel:RefreshValues();break end
    end
  end)
  UISpecialFrames[#UISpecialFrames+1] = "WhatevrOCD_Settings"
  window = frame
  return frame
end

function Panel:Show(id)
  local category
  if self.GetDisplayPages then
    for _,page in ipairs(self:GetDisplayPages()) do if page.id==id or page.name==id then category=page;break end end
  end
  if not category then
    for _, entry in ipairs(self.categories) do if entry.id == id or entry.name == id then category=entry; break end end
  end
  category = category or selected or self.categories[1]
  if not category then return end
  local frame = window or CreateWindow()
  selected = category
  frame:Show()
  self:Select(category)
  frame:Raise()
end
function API.OpenToCategory(id) Panel:Show(id) end
-- END FEATURE: WhatevrSettings.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrSettings_pages.lua
local _,core=...
local panel=assert(core.SettingsPanel)

-- Feature-owned categories keep their IDs and setters. The sidebar presents
-- their sections together by task, including links from older feature pages.
local definitions={
  {"general","General"},{"actionBars","Action Bars"},{"appearance","Appearance"},
  {"audio","Audio & Sounds"},{"combat","Combat & HUD"},{"tooltips","Tooltips"},
  {"autoPotion","Auto Potion",true},{"autoFlask","Auto Flask"},{"currency","Currency"},{"inventory","Inventory Manager"},{"professions","Professions"},{"stackTracker","Stack Tracker"},
  {"compatibility","Compatibility Checks",true},{"commands","/Commands"},
}
local sources={
  General={"general",10},["Blizzard UI"]={"general",20},Automation={"general",30},
  ["Feature Overlaps"]={"compatibility",10},["/Commands"]={"commands",10},["Action Bars"]={"actionBars",10},
  Appearance={"appearance",10},["Character Sheet"]={"general",40},
  ["Dressing Room"]={"general",50},["Dark Mode"]={"appearance",20},
  ["HUD Indicators"]={"combat",10},["Damage Meter"]={"general",70},
  ["Stack Tracker"]={"stackTracker",10},["Pet Reminder"]={"combat",40},
  ["Inventory Automation"]={"inventory",10},Junk={"inventory",20},
  Deposits={"inventory",30},Gold={"inventory",40},["Auction Mail"]={"inventory",50},
  ["Auto Potion"]={"autoPotion",10},["Auto Flask"]={"autoFlask",10},Currency={"currency",10},Map={"general",60},Professions={"professions",10},
  Integrations={"combat",60},Tooltips={"tooltips",10},Audio={"audio",10},
}

local function Route(source,heading,row)
  local name=source.name
  local key,order=unpack(sources[name])
  local title=heading or name
  local section=heading and heading:lower()
  if name=="Blizzard UI" then
    if section=="bags and micro menu" then title="Bag Buttons"
    elseif section=="tooltips and messages" then
      title="Notifications"
    elseif section=="settings shortcuts" then title="Slash Commands" end
  elseif name=="Automation" then
    if section=="loot" or section=="automations" then title="Automations"
    elseif section=="instances" then key="combat";title="Instance Automation"
    elseif section=="groups" then title="Group Invitations"
    elseif section=="quests and npc interaction" then title="Quest Automation" end
  elseif name=="Integrations" then
    title="BigWigs Integration"
  elseif name=="HUD Indicators" and section=="mountable area indicator" then key="general"
  elseif name=="Tooltips" and section=="group finder" then key="general";title="Group Finder"
  elseif name=="Appearance" then title="Transformations"
  elseif name=="Character Sheet" then
    title=not heading and "Character Sheet" or "Character Sheet: "..title
  elseif name=="Dressing Room" then title="Dressing Room"
  elseif name=="Map" and section=="minimap" then title="Minimap"
  elseif name=="Stack Tracker" then title=heading and "Stack Tracker: "..title or "Stack Tracker"
  elseif name=="Inventory Automation" then title="Inventory Manager"
  elseif name=="Junk" or name=="Deposits" then title=name..": "..title
  elseif name=="Currency" and section=="general" then title="Currency Display"
  elseif name=="General" and section=="features" then title="General Features"
  elseif name=="Feature Overlaps" then title="Compatibility Checks" end
  return key,title,order
end

-- Keep the reference available even when optional command owners are disabled.
local commandSections={
  {"General",{
    {"/what","List the currently registered /what commands in chat. Feature commands require their module or setting to be enabled. [Brackets] mark optional arguments; <angle brackets> mark required values."},
    {"/what settings","Open the WhatevrOCD settings panel."},
    {"/what overlaps","Open Compatibility Checks to review overlapping addon features."},
    {"/what scale","Open the temporary UI scale panel."},
    {"/what codex","Refresh the ST and AoE labels on the Corrosive Codex while it is open at the altar."},
    {"/what contacts","Open the Favorite Contacts manager."},
  }},
  {"Settings Shortcuts",{
    {"/what editmode  |  /em  |  /edit  |  /editmode","Toggle Blizzard Edit Mode outside combat."},
    {"/what keybind  |  /kb","Toggle Blizzard Quick Keybind Mode outside combat."},
    {"/what cdm  |  /cdm  |  /wa","Toggle Blizzard Cooldown Manager settings outside combat. /wa is available only when WeakAuras is not loaded."},
    {"/what reload  |  /rl","Reload the UI."},
    {"/what pull [seconds]  |  /pull [seconds]","Start a pull countdown outside combat. Omit seconds to use the configured duration; use 0 to cancel. Shortcut aliases are registered only when another addon has not claimed them."},
  }},
  {"Waypoints",{
    {"/what way [zone or mapID] <x> <y> [title]","Place and track a waypoint, using the current zone when omitted. Aliases: /zway and /way with the same arguments. /way is available when unclaimed. Uses Zygor when that integration is enabled."},
    {"/what clearway  |  /cway  |  /clearway","Clear the active waypoint, or Zygor waypoints when preferred. /clearway is available when unclaimed."},
  }},
  {"Inventory Manager",{
    {"/what inventory","Toggle Inventory Manager."},
    {"/what junk","Toggle Inventory Manager on its Junk tab."},
    {"/what warbank","Toggle Inventory Manager on its Deposits tab."},
    {"/what restock","Toggle Inventory Manager on its Restocking tab."},
    {"/what gold","Toggle Inventory Manager on its Gold tab."},
    {"/what auctionmail","Toggle Inventory Manager on its Auction Mail tab."},
  }},
  {"Auto Quest",{
    {"/what autoquest","Print Auto Quest command help."},
    {"/what autoquest status","Report Auto Quest's saved setting, floating checkbox, module and quest listener status."},
    {"/what autoquest list","List NPCs excluded from Auto Quest."},
    {"/what autoquest ignore [NPC ID]","Exclude an NPC from Auto Quest on all characters. Omit the ID to use your target."},
    {"/what autoquest allow [NPC ID]","Remove an NPC's Auto Quest exclusion. Omit the ID to use your target."},
  }},
  {"Currency",{
    {"/what currency","Open Currency settings."},
    {"/what currency show","Show the currency display until your resting state changes."},
    {"/what currency hide","Hide the currency display until your resting state changes."},
    {"/what currency toggle","Toggle the currency display until your resting state changes."},
    {"/what currency auto","Return the currency display to automatic visibility."},
  }},
  {"Action Bar Profiles",{
    {"/what barprofiles","Print Action Bar Profiles status and any issues."},
    {"/what barprofiles enable","Enable Action Bar Profiles."},
    {"/what barprofiles disable","Disable Action Bar Profiles."},
    {"/what barprofiles main","Assign this character as the main source for the current specialization."},
    {"/what barprofiles save","Save the current main's action bars, keybinds and macros now."},
    {"/what barprofiles apply","Request application of the configured main setup, with confirmation when required."},
    {"/what barprofiles recover","Recreate missing macros from the current saved main profile."},
    {"/what barprofiles recoverprevious","Recreate missing macros from the previous saved main profile."},
    {"/what barprofiles previous","Restore the previous saved version on the main and save it as the current version."},
  }},
  {"Interface Sync",{
    {"/what interfacesync","Print Interface Sync status and any issues."},
    {"/what interfacesync apply","Apply shared interface settings to this character."},
    {"/what interfacesync save","Capture eligible interface settings from this character."},
    {"/what interfacesync camera","Capture Whutevr's camera settings on Tichondrius and apply shared settings. Requires a safe state outside combat, vehicles, flight and pet battles."},
  }},
  {"Professions",{
    {"/profs  |  /whatevrprofs  |  /what profs","Open Professions settings. Use any of these prefixes with the profession commands below. The Professions module must be enabled."},
    {"/profs help","Print profession command help."},
    {"/profs <item>","Add a usable item button. Supply an item ID or shift-click an item link."},
    {"/profs <item> glow <count>","Set the glow threshold for one usable item button."},
    {"/profs remove <item>","Remove one usable item button."},
    {"/profs status","List usable item buttons, their counts and glow thresholds, and the empty-button setting."},
    {"/profs clear","Remove all usable item buttons."},
    {"/profs show  |  /profs hide","Enable usable item buttons while resting, or hide them."},
    {"/profs show empty  |  /profs hide empty","Show or hide usable item buttons whose item count is zero."},
    {"/profs reagents","Toggle the reagent tracker window."},
    {"/profs open","Toggle all profession tracker windows."},
    {"/profs concentration","Open the Concentration tracker."},
    {"/profs dundun","Open the Shard of Dundun tracker."},
    {"/profs fused","Open the Fused Vitality tracker."},
    {"/profs launcher show","Enable the floating profession launcher while resting."},
    {"/profs launcher hide","Hide the floating profession launcher."},
    {"/profs scan","Save the current character's profession snapshot and refresh visible trackers."},
    {"/profs reset","Clear saved profession tracker snapshots."},
    {"/profs unhide","Restore hidden profession tracker rows."},
  }},
  {"Stack Tracker",{
    {"/stacktrack [help]","Print Stack Tracker command help. Requires the Stack Tracker module."},
    {"/stacktrack <item>","Track an item by item ID or shift-clicked item link."},
    {"/stacktrack status","Print the tracked item, its count and the count scope."},
    {"/stacktrack clear","Stop tracking the current item."},
    {"/stacktrack show  |  /stacktrack hide","Show or hide the tracked-item button."},
    {"/stacktrack settings","Open Stack Tracker settings."},
  }},
}

local function CreateCommandsCategory(root)
  local api=core.SettingsAPI
  local category=api.RegisterVerticalLayoutSubcategory(root,"/Commands")
  for _,section in ipairs(commandSections) do
    local header=api.CreateHeader(category,section[1])
    header.layoutColumnFlow=true
    for _,command in ipairs(section[2]) do api.CreateText(category,command[1],command[2]) end
  end
  return category
end

function panel:GetDisplayPages()
  self.pageCache=self.pageCache or {}
  local pages,root,unknown={},nil,{}
  for _,category in ipairs(self.categories) do
    if not category.parent then root=category end
  end
  if root and not self.commandsCategory then self.commandsCategory=CreateCommandsCategory(root) end
  for _,definition in ipairs(definitions) do
    local key,name=unpack(definition)
    local page=self.pageCache[key]
    if not page then
      page={id="page:"..key,name=name,parent=root,isSettingsPage=true,headers={}}
      function page:GetID() return self.id end
      self.pageCache[key]=page
    end
    page.navigationGap=definition[3] and 8 or 0
    page.rows,page.blocks,page.sourceSections={},{},{}
  end
  for _,source in ipairs(self.categories) do
    if source.parent then
      if not sources[source.name] then unknown[#unknown+1]=source
      else
        local heading,originalHeader,index=nil,nil,0
        local blocks={}
        for _,row in ipairs(source.rows) do
          if row.kind=="header" then
            heading,originalHeader,index=row.data.text,row,index+1
          else
            local key,title,order=Route(source,heading,row)
            local page=self.pageCache[key]
            local grouped=source.name=="Junk" or source.name=="Deposits"
            local token=source.id..":"..(grouped and "group" or index)..":"..key
            local block=blocks[token]
            if not block then
              local header=page.headers[token]
              if not header then header=core.SettingsAPI.CreateElementInitializer(nil,{});header.kind="header";page.headers[token]=header end
              header.data.text=core.SettingsAPI.TitleCaseLabel(grouped and source.name or title)
              header.data.action=originalHeader and originalHeader.data.action
              header.layoutColumn=originalHeader and originalHeader.layoutColumn
              header.layoutFullWidth=originalHeader and originalHeader.layoutFullWidth
              header.layoutColumnFlow=originalHeader and originalHeader.layoutColumnFlow
              header.layoutBalancedColumns=originalHeader and originalHeader.layoutBalancedColumns
              header.layoutSingleColumn=originalHeader and originalHeader.layoutSingleColumn
              if key=="inventory" then
                if source.name=="Inventory Automation" then header.layoutFullWidth=true end
                header.layoutCompact=source.name~="Inventory Automation"
              end
              block={header=header,rows={},order=order,source=source,index=index}
              blocks[token]=block;page.blocks[#page.blocks+1]=block
            end
            if grouped and block.lastSection~=index then
              if heading and heading~="General" then
                local subToken=token..":section:"..index
                local subheader=page.headers[subToken]
                if not subheader then
                  subheader=core.SettingsAPI.CreateElementInitializer(nil,{text=heading})
                  subheader.kind="subheader";page.headers[subToken]=subheader
                end
                block.rows[#block.rows+1]=subheader
              end
              block.lastSection=index
            end
            block.rows[#block.rows+1]=row
          end
        end
      end
    end
  end
  for _,definition in ipairs(definitions) do
    local page=self.pageCache[definition[1]]
    table.sort(page.blocks,function(a,b)
      if definition[1]=="general" then
        local left,right=a.header.data.text:lower(),b.header.data.text:lower()
        if left~=right then return left<right end
      end
      if a.order~=b.order then return a.order<b.order end
      if a.source.id~=b.source.id then return a.source.id<b.source.id end
      return a.index<b.index
    end)
    for _,block in ipairs(page.blocks) do
      page.rows[#page.rows+1]=block.header
      page.sourceSections[block.source.id]=page.sourceSections[block.source.id] or block.header
      for _,row in ipairs(block.rows) do page.rows[#page.rows+1]=row end
    end
    if #page.rows>0 then pages[#pages+1]=page end
  end
  for _,source in ipairs(unknown) do pages[#pages+1]=source end
  if root then pages[#pages+1]=root end
  return pages
end

function panel:ResolveCategory(category)
  self:GetDisplayPages()
  if not category or category.isSettingsPage or not category.parent then return category end
  local definition=sources[category.name]
  if not definition then return category end
  local page=self.pageCache[definition[1]]
  if not page.sourceSections[category.id] then
    for _,candidate in pairs(self.pageCache) do
      if candidate.sourceSections[category.id] then page=candidate;break end
    end
  end
  return page,page.sourceSections[category.id]
end
-- END FEATURE: WhatevrSettings_pages.lua
  end
  InitializeFeature(...)
end
