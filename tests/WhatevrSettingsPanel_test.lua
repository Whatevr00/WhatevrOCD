local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local H = dofile("tests/helpers/InventoryHarness.lua")
local originalCreateFrame = CreateFrame
CreateFrame = function(kind, name, parent, template)
  local frame = originalCreateFrame(kind, name, parent, template)
  function frame:GetFrameLevel() return 1 end
  function frame:SetVerticalScroll(value) self.scroll=value end
  function frame:SetMinMaxValues(low, high) self.minimum,self.maximum=low,high end
  function frame:SetValueStep(step) self.step=step end
  function frame:SetObeyStepOnDrag() end
  function frame:SetDefaultText(text) self.defaultText=text end
  local createFontString=frame.CreateFontString
  function frame:CreateFontString(...)
    local label=createFontString(self,...)
    function label:SetFontObject(font) self.fontObject=font end
    function label:SetTextColor(...) self.color={...} end
    return label
  end
  function frame:SetValue(value) self.value=value; self:Fire("OnValueChanged",value) end
  function frame:GenerateMenu()
    self.choices={}
    local root = {}
    function root:CreateRadio(label, isSelected, callback)
      frame.choices[#frame.choices+1]={label=label,isSelected=isSelected,callback=callback}
    end
    function root:CreateButton(label, callback)
      frame.choices[#frame.choices+1]={label=label,callback=callback}
    end
    self.menu(self,root)
  end
  function frame:SetupMenu(callback) self.menu=callback; self:GenerateMenu() end
  if template == "OptionsSliderTemplate" then
    frame.Low=originalCreateFrame("FontString",nil,frame)
    frame.High=originalCreateFrame("FontString",nil,frame)
  end
  return frame
end

-- Load in production order, without Blizzard Settings globals or XML templates.
local core = {}
assert(loadfile("WhatevrSettings.lua"))("WhatevrOCD",core)
assert(loadfile("WhatevrOCD.lua"))("WhatevrOCD",core)
local API, Panel = core.SettingsAPI, core.SettingsPanel
local root = API.RegisterVerticalLayoutCategory("WhatevrOCD")
core.rootCategory=root
local category = API.RegisterVerticalLayoutSubcategory(root,"Automation")
local inventory = API.RegisterVerticalLayoutSubcategory(root,"Inventory Automation")
local deposits = API.RegisterVerticalLayoutSubcategory(inventory,"Deposits")
assert(API.RegisterVerticalLayoutSubcategory(root,"Automation")==category,"retry must reuse categories")
core.SettingsHelpers:AddHeader(category,"Groups")
local enabled, amount, choice, writes = true, 5, "a", 0
local parent = core.SettingsHelpers:AddCheckbox(category,"TEST_ENABLED","Enable automation",true,
  function() return enabled end,function(value) enabled=value; writes=writes+1 end,"Accepts group invitations.")
local slider = core.SettingsHelpers:AddSlider(category,"TEST_AMOUNT","Amount",5,
  function() return amount end,function(value) amount=value; writes=writes+1 end,0,10,1,"Target amount.")
slider:SetParentInitializer(parent,function() return enabled end)
local setting = API.RegisterProxySetting(category,"TEST_CHOICE","string","Mode","a",
  function() return choice end,function(value) choice=value; writes=writes+1 end)
local dropdown=API.CreateDropdown(category,setting,function() return {{value="a",label="One"},{value="b",label="Two"}} end,"Choose a mode.")
local section=API.CreateHeader(category,"Other")
local custom=API.CreateElementInitializer("ignored",{})
function custom:GetExtent() return 40 end
function custom:InitFrame(frame) self.initialized=frame end
custom:SetParentInitializer(parent,function() return enabled end)
category:AddInitializer(custom)
core:AddSettingsSummary(category,"Changes apply immediately.")

API.OpenToCategory(category:GetID())
assert(writes==0,"opening settings must not mutate stored values")
assert(parent.frame.control:GetChecked(),"checkbox reads saved state")
assert(slider.frame.control:IsEnabled(),"dependent slider initially enabled")
parent.frame.control:SetChecked(false); parent.frame.control:Click()
assert(not enabled and not slider.frame.control:IsEnabled(),"parent changes disable dependents immediately")
assert(custom.frame.blocker:IsShown(),"disabled custom rows must block input")
parent.frame.control:SetChecked(true); parent.frame.control:Click()
slider.frame.control:Fire("OnValueChanged",7.4)
assert(amount==7,"slider values must use the configured step")
dropdown.frame.control.choices[2].callback()
assert(choice=="b" and dropdown.frame.control.choices[2].isSelected(),"dropdown selection must persist and refresh")
local storage={mode="a"}
local bound=API.RegisterAddOnSetting(category,"BOUND","mode",storage,"string","Bound mode","a")
local callbacks=0
API.SetOnValueChangedCallback("BOUND",function() callbacks=callbacks+1 end)
bound:SetValue("b")
assert(storage.mode=="b" and callbacks==1,"bound settings must update storage and invoke callbacks")
Panel:Select(category)
assert(parent.frame:IsShown() and section.frame:IsShown() and custom.frame:IsShown(),"all sections must stay together on the category page")
for _,frame in ipairs(H.frames) do
  if frame.kind=="Button" and frame.label and frame:IsShown() then
    assert(frame.label:GetText()~="Groups" and frame.label:GetText()~="Other","section headers must not appear as sidebar subcategories")
  end
end
API.OpenToCategory(deposits:GetID())
local visible={}
for _,frame in ipairs(H.frames) do
  if frame.kind=="Button" and frame.label and frame:IsShown() then
    local label=frame.label:GetText()
    assert(not visible[label],"navigation must not duplicate "..label)
    visible[label]=true
  end
end
assert(visible.Deposits and visible["Inventory Automation"] and visible.Automation,"nested categories remain reachable")
local count=#Panel.categories
API.OpenToCategory(category:GetID())
assert(#Panel.categories==count,"reopening must not register duplicate pages")
assert(WhatevrOCD_Settings:IsShown() and UISpecialFrames[#UISpecialFrames]=="WhatevrOCD_Settings","standalone window supports Escape")

-- Related sections share the page width without splitting custom editors.
local layout=API.RegisterVerticalLayoutSubcategory(root,"Layout checks")
local first=API.CreateHeader(layout,"Display")
local left=API.CreateCheckbox(layout,setting,"Display settings.")
local second=API.CreateHeader(layout,"Behavior")
local right=API.CreateCheckbox(layout,setting,"Behavior settings.")
local editorHeader=API.CreateHeader(layout,"Item editor")
local editor=API.CreateElementInitializer("ignored",{})
function editor:GetExtent() return 108 end
layout:AddInitializer(editor)
API.OpenToCategory(layout:GetID())
local content=WhatevrOCD_Settings.content
content:SetWidth(880)
assert(first.sectionInset.point[2]==0 and second.sectionInset.point[2]>400,"independent sections must use both columns")
assert(first.frame.point[3]==second.frame.point[3],"first two sections should align at the top")
assert(left.frame:GetWidth()<440 and right.frame:GetWidth()==left.frame:GetWidth(),"column controls must fit their section")
assert(editor.frame:GetWidth()==864 and editor.frame.point[2]==8,"custom editors must span the page")
assert(editorHeader.frame.point[3]<left.frame.point[3],"wide sections must clear both columns")
assert(WhatevrOCD_Settings.sectionMenu:IsShown() and #WhatevrOCD_Settings.sectionMenu.choices==3,"long pages should offer section shortcuts")
WhatevrOCD_Settings.sectionMenu.choices[3].callback()
assert(WhatevrOCD_Settings.scroll.scroll>=0,"section shortcuts must clamp to the scroll range")
local frameCount=#H.frames
content:SetWidth(500)
assert(first.sectionInset.point[2]==0 and second.sectionInset.point[2]==0,"narrow pages must fall back to a single column")
assert(second.frame.point[3]<left.frame.point[3],"stacked sections must not overlap controls")
assert(left.frame:GetWidth()==484,"controls must resize with their column")
content:SetWidth(880)
assert(#H.frames==frameCount,"reflow must reuse controls")

local form=API.RegisterVerticalLayoutSubcategory(root,"Form checks")
API.CreateHeader(form,"Appearance")
local font=API.CreateDropdown(form,setting,function() return {{value="b",label="Two"}} end,"Font face.")
local size=API.CreateSlider(form,slider.data.setting,slider.data.options,"Font size.")
API.OpenToCategory(form:GetID())
assert(not WhatevrOCD_Settings.sectionMenu:IsShown(),"short pages should not show an unnecessary section menu")
assert(font.frame.point[3]==size.frame.point[3] and size.frame.point[2]>font.frame.point[2],"single-section forms should pair ordinary controls")
assert(size.frame.control:GetWidth()<=size.frame:GetWidth()-56,"slider must fit beneath its title")
content:SetWidth(500)
assert(size.frame.point[3]<font.frame.point[3],"paired controls must stack when narrow")
assert(content:GetHeight()>=-size.frame.point[3]+size.frame:GetHeight(),"scroll extent must include the last control")
assert(writes==4,"opening and reflowing pages must not change saved settings")

-- The actual macro-size control stays under its toggle, aligned to its label.
local actionDB={showMacroNames=true,macroFontSize=12,barDimMode={}}
local actionBars={}
for index=1,8 do actionBars[index]={key="bar"..index,label="Bar "..index} end
core.ActionBarTweaksShared={barDefinitions=actionBars,modeDark="dark",modeClear="clear",defaultMacroFontSize=12,
  NormalizeDimMode=function(value) return value end,NormalizeMacroFontSize=function(value) return value end,
  EnsureDatabase=function() return actionDB end}
assert(loadfile("WhatevrActionBarTweaks_options.lua"))("WhatevrOCD",core)
assert(core.ActionBarTweaksShared.CreateSettings())
local action,macroToggle,macroSize
for _,page in ipairs(Panel.categories) do if page.name=="Action Bars" then action=page end end
for _,row in ipairs(action.rows) do
  local id=row.data.setting and row.data.setting.id
  if id=="WHATEVROCD_ACTION_BAR_SHOW_MACRO_NAMES" then macroToggle=row end
  if id=="WHATEVROCD_ACTION_BAR_MACRO_FONT_SIZE" then macroSize=row end
end
API.OpenToCategory(action:GetID())
for _,width in ipairs({880,500}) do
  content:SetWidth(width)
  assert(macroSize.parent==macroToggle,"macro size must depend on macro-text visibility")
  assert(macroSize.frame.point[2]+macroSize.frame.label.point[2]==macroToggle.frame.point[2]+36,"dependent slider label must align with its toggle label")
  assert(macroSize.layoutY>=macroToggle.layoutY+macroToggle.frame:GetHeight(),"dependent slider must sit below its toggle")
  assert(macroSize.frame.valueText.point[2]+macroSize.frame.valueText:GetWidth()<macroSize.frame.control.point[2],
    "current value must precede the slider bar without overlapping it at either page width")
  assert(macroSize.frame.valueText:GetText()=="12","leading value must show the saved slider value")
  assert(macroSize.frame.point[2]+macroSize.frame.valueText.point[2]==macroToggle.frame.point[2]+macroToggle.frame.control.point[2],
    "current value must occupy the checkbox column")
  assert(macroSize.frame.valueText.point[3]==macroSize.frame.label.point[3],"current value must align vertically with the title")
end
macroToggle.data.setting:SetValue(false)
assert(not macroSize.frame.control:IsEnabled(),"macro size must disable when macro text is hidden")
macroToggle.data.setting:SetValue(true)
assert(macroSize.frame.control:IsEnabled() and actionDB.macroFontSize==12,"reenabling must preserve macro size")

content:SetWidth(880)
local general,modes,clickThrough,firstBar,lastBar,sectionCount
sectionCount=0
for _,row in ipairs(action.rows) do
  if row.kind=="header" then
    sectionCount=sectionCount+1
    if row.data.text=="General" then general=row end
    if row.data.text=="Action Bars On Cooldown Mode" then modes=row end
  elseif row.data.setting and row.data.setting.id=="WHATEVROCD_ACTION_BAR_EXTRA_ACTION_CLICK_THROUGH" then
    clickThrough=row
  elseif row.kind=="dropdown" then firstBar=firstBar or row;lastBar=row end
end
assert(general.layoutY==8 and modes.layoutY>general.layoutY and general.sectionInset:GetWidth()==880 and modes.sectionInset:GetWidth()==880,
  "General and cooldown modes must stack as full-width horizontal insets")
assert(sectionCount==2,"Action Bars must contain only General and cooldown-mode sections")
assert(clickThrough.layoutY<modes.layoutY,
  "click-through setting must remain inside General above cooldown modes")
assert(firstBar.frame.point[2]<lastBar.frame.point[2],
  "per-bar dropdowns must use both columns inside their inset")
content:SetWidth(500)
assert(modes.sectionInset.point[2]==0 and modes.layoutY>clickThrough.layoutY,
  "explicit columns must fall back to stacked sections on narrow pages")

-- On a wide form, keep the entire dependency group in one column.
API.OpenToCategory(form:GetID());content:SetWidth(880)
size:SetParentInitializer(font,function() return true end)
Panel:Layout()
assert(size.layoutY>=font.layoutY+font.frame:GetHeight() and size.frame.point[2]==font.frame.point[2],
  "paired forms must not split a dependent field into the adjacent column")

-- Appearance: master header and option columns share one surrounding inset.
local appearance=API.RegisterVerticalLayoutSubcategory(root,"Inset checks")
appearance.layout="optionsInset"
local master=API.CreateCheckbox(appearance,parent.data.setting,"Remove selected transformations.")
local options={}
for index=1,10 do
  options[index]=API.CreateCheckbox(appearance,parent.data.setting,"Transformation "..index)
  options[index]:SetParentInitializer(master,function() return enabled end)
end
API.OpenToCategory(appearance:GetID());content:SetWidth(880)
local inset=WhatevrOCD_Settings.optionsInset
assert(inset:IsShown() and inset.point[3]==0 and master.layoutY>=4,"inset must include the master checkbox")
assert(options[1].layoutY>=master.layoutY+master.frame:GetHeight()+16,"options must remain below the textured master header")
assert(options[1].frame.point[2]==options[5].frame.point[2] and options[6].frame.point[2]>options[1].frame.point[2],
  "options must read down the left column before the right column")
assert(options[1].layoutY==options[6].layoutY,"inset columns must align at the top")
assert(options[10].layoutY+options[10].frame:GetHeight()<=-inset.point[3]+inset:GetHeight(),
  "inset border must contain the last option")
local lastBottom=math.max(options[5].layoutY+options[5].frame:GetHeight(),options[10].layoutY+options[10].frame:GetHeight())
assert(-inset.point[3]+inset:GetHeight()==lastBottom+12,"inset must fit the options rather than fill the viewport")
local insetHeight=inset:GetHeight()
WhatevrOCD_Settings.scroll:SetHeight(1200);Panel:Layout()
assert(inset:GetHeight()==insetHeight,"extra viewport space must not stretch the options inset")
assert(inset.fill.point[1]=="BOTTOMRIGHT" and inset.fill.point[2]==-4 and inset.fill.point[3]==4,
  "one continuous background must reach the inset's inner border")
master.data.setting:SetValue(false)
assert(not options[1].frame.control:IsEnabled() and not options[10].frame.control:IsEnabled(),"master must disable both columns")
master.data.setting:SetValue(true)
content:SetWidth(500)
assert(options[1].frame.point[2]==options[10].frame.point[2] and options[10].layoutY>options[1].layoutY,
  "inset options must stack on narrow pages")
assert(inset.fill:IsShown(),"continuous inset background must remain visible in narrow layouts")
API.OpenToCategory(form:GetID())
assert(not inset:IsShown(),"Appearance inset must not remain visible on other pages")

-- The same model applies automatically to sections with a real master toggle.
local grouped=API.RegisterVerticalLayoutSubcategory(root,"Shared model checks")
local groupHeader=API.CreateHeader(grouped,"Feature")
local groupMaster=API.CreateCheckbox(grouped,parent.data.setting,"Enable feature.")
local children={}
for index=1,4 do
  children[index]=API.CreateCheckbox(grouped,parent.data.setting,"Feature option "..index)
  children[index]:SetParentInitializer(groupMaster,function() return enabled end)
end
API.OpenToCategory(grouped:GetID());content:SetWidth(880)
assert(groupHeader.sectionInset:IsShown() and not (groupHeader.frame and groupHeader.frame:IsShown()),
  "master checkbox must replace a redundant section heading within the inset")
assert(groupMaster.frame.label.fontObject=="GameFontNormalLarge" and groupMaster.frame.label.color[2]==0.82,
  "master checkbox must use the large yellow header style")
assert(groupMaster.frame.headerDivider and groupHeader.layoutY==groupMaster.layoutY,
  "master must retain a divider and a working section jump target")
assert(children[1].frame.point[2]==children[2].frame.point[2] and children[3].frame.point[2]>children[1].frame.point[2],
  "master sections must read down each column")
assert(children[1].layoutY>=groupMaster.layoutY+groupMaster.frame:GetHeight()+16,
  "dependent options must clear the large master header")
content:SetWidth(500)
assert(children[1].frame.point[2]==children[4].frame.point[2],"shared inset model must stack when narrow")
API.OpenToCategory(action:GetID())
assert(not groupHeader.sectionInset:IsShown(),"section insets must hide when switching pages")
assert(general.sectionInset:IsShown() and modes.sectionInset:IsShown(),"Action Bars must use matching section insets")
assert(macroToggle.frame.label.fontObject~="GameFontNormalLarge", "an ordinary toggle must not become a header just because it has one dependent")
local single=API.RegisterVerticalLayoutSubcategory(root,"Single toggle checks")
local singleHeader=API.CreateHeader(single,"Dungeon Journal")
local singleOption=API.CreateCheckbox(single,parent.data.setting,"Show loot icons.")
singleOption.sectionMaster=true
API.OpenToCategory(single:GetID())
assert(singleHeader.frame:IsShown() and not singleOption.frame.headerDivider,
  "a setting with no children must retain a normal section heading instead of an empty master header")
local waypoints=API.RegisterVerticalLayoutSubcategory(root,"Waypoint header checks")
local waypointHeader=API.CreateHeader(waypoints,"Waypoints")
local commands=API.CreateCheckbox(waypoints,parent.data.setting,"Waypoint Commands")
commands.keepSectionHeader=true
local zygor=API.CreateCheckbox(waypoints,parent.data.setting,"Prefer Zygor Waypoints")
zygor:SetParentInitializer(commands,function() return enabled end)
API.OpenToCategory(waypoints:GetID())
assert(waypointHeader.frame:IsShown() and not commands.frame.headerDivider,
  "Waypoints must remain the header above ordinary parent and child checkboxes")
assert(commands.frame.label.fontObject~="GameFontNormalLarge","Waypoint Commands must use normal checkbox styling")
local aligned=API.RegisterVerticalLayoutSubcategory(root,"Aligned controls")
local alignedMaster=API.CreateCheckbox(aligned,parent.data.setting,"Enhance display.")
local alignedCheck=API.CreateCheckbox(aligned,parent.data.setting,"Item buttons.")
local alignedSlider=API.CreateSlider(aligned,slider.data.setting,slider.data.options,"Zoom speed.")
alignedCheck:SetParentInitializer(alignedMaster,function() return true end)
alignedSlider:SetParentInitializer(alignedMaster,function() return true end)
alignedSlider.alignWith=alignedCheck
API.OpenToCategory(aligned:GetID())
for _,width in ipairs({880,500}) do
  content:SetWidth(width)
  assert(alignedSlider.frame.point[2]+alignedSlider.frame.label.point[2]==alignedCheck.frame.point[2]+alignedCheck.frame.label.point[2],
    "aligned sibling slider and checkbox labels must share a left edge")
  assert(alignedSlider.frame.point[2]+alignedSlider.frame.valueText.point[2]==alignedCheck.frame.point[2]+alignedCheck.frame.control.point[2],
    "slider value must align with the sibling checkbox position")
end
print("Whatevr standalone settings panel tests passed")

local balanced=API.RegisterVerticalLayoutSubcategory(root,"Balanced column checks")
local balancedHeader=API.CreateHeader(balanced,"Balanced options")
balancedHeader.layoutFullWidth=true;balancedHeader.layoutColumnFlow=true;balancedHeader.layoutBalancedColumns=true
local singles={}
for index=1,3 do singles[index]=API.CreateCheckbox(balanced,parent.data.setting,"Option") end
local bundle=API.CreateCheckbox(balanced,parent.data.setting,"Group")
local dependents={}
for index=1,3 do
  dependents[index]=API.CreateCheckbox(balanced,parent.data.setting,"Child")
  dependents[index]:SetParentInitializer(bundle,function() return true end)
end
API.OpenToCategory(balanced:GetID());content:SetWidth(880)
assert(singles[1].frame.point[2]==singles[3].frame.point[2] and bundle.frame.point[2]>singles[3].frame.point[2],
  "balanced columns must split by group height rather than group count")
assert(dependents[3].frame.point[2]>=bundle.frame.point[2],"dependent controls must remain with their parent")

local measuredRows={singles[1],singles[2],singles[3],bundle,dependents[1],dependents[2],dependents[3]}
for _,row in ipairs(measuredRows) do
  local frame=row.frame
  local original=frame.SetPoint
  frame.placements=0
  frame.SetPoint=function(self,...) self.placements=self.placements+1;return original(self,...) end
end
Panel:Layout()
for _,row in ipairs(measuredRows) do
  assert(row.frame.placements==1,"balancing must measure first and position each row only once")
end

-- Keep dynamic menus/custom rows live without rewriting unchanged widgets.
API.OpenToCategory(category:GetID())
local widgetWrites=0
local function Watch(object,method)
  local original=object[method]
  object[method]=function(self,value,...)
    widgetWrites=widgetWrites+1
    if method=="SetAlpha" then self.alpha=value end
    return original(self,value,...)
  end
end
for _,row in ipairs({parent,slider}) do
  function row.frame:GetAlpha() return self.alpha or 1 end
  Watch(row.frame,"SetAlpha");Watch(row.frame.control,"SetEnabled")
end
function slider.frame.control:GetValue() return self.value end
Watch(parent.frame.control,"SetChecked");Watch(slider.frame.control,"SetValue");Watch(slider.frame.valueText,"SetText")
local menuRefreshes,customRefreshes=0,0
local originalMenu=dropdown.frame.control.GenerateMenu
dropdown.frame.control.GenerateMenu=function(self,...) menuRefreshes=menuRefreshes+1;return originalMenu(self,...) end
local originalInit=custom.InitFrame
custom.InitFrame=function(self,...) customRefreshes=customRefreshes+1;return originalInit(self,...) end
Panel:RefreshValues();widgetWrites=0
menuRefreshes,customRefreshes=0,0
for index=1,20 do Panel:RefreshValues() end
assert(menuRefreshes==20 and customRefreshes==20,"dynamic dropdown options and custom rows must continue refreshing")
assert(widgetWrites==0,"unchanged settings must not produce redundant native widget writes")
local savedWrites=writes
parent.frame.control.checked=not parent.data.setting:GetValue()
slider.frame.control.value=-999
slider.frame.control.enabled=not slider:IsEnabled()
parent.frame.alpha=0.2
Panel:RefreshValues()
assert(parent.frame.control:GetChecked()==parent.data.setting:GetValue() and slider.frame.control:GetValue()==slider.data.setting:GetValue(),
  "externally changed widget state must still be restored")
assert(slider.frame.control:IsEnabled()==(slider:IsEnabled() and true or false) and writes==savedWrites,
  "visual refreshes must preserve enable state without writing saved values")

-- Spec selections share a row, grey out with their parent, and gate only
-- the backup button while the status text continues to refresh in place.
do
  local page=API.RegisterVerticalLayoutSubcategory(root,"Action Bars")
  local mainEnabled=false
  local chosen={[250]=false,[251]=true,[252]=false}
  local master=core.SettingsHelpers:AddCheckbox(page,"TEST_MAIN_SPECS","Use This Character as Main for Specs",false,
    function() return mainEnabled end,function(value) mainEnabled=value end)
  local entries={}
  for index,name in ipairs({"Blood","Frost","Unholy"}) do
    local specID=249+index
    entries[#entries+1]={id="TEST_SPEC_"..specID,label=name,get=function() return chosen[specID] end,
      set=function(value) chosen[specID]=value end}
  end
  local specs=core.SettingsHelpers:AddCheckboxRow(page,entries)
  specs:SetParentInitializer(master,function() return mainEnabled end)
  local status="Blood: manual apply; last backup: Nov 07 14:35."
  local inline=core:AddSettingsSummary(page,function() return status end)
  local backups=0
  local actions=core.SettingsHelpers:AddButtonRow(page,{leftText="Backup This Spec",leftEnabled=function() return mainEnabled and chosen[250] end,
    leftCallback=function() backups=backups+1 end,rightText="Apply This Spec's Backup",rightEnabled=function() return true end,rightCallback=function() end})
  API.OpenToCategory(page:GetID())
  local checks=specs.frame.whatevrCheckboxRow
  local controls=actions.frame.whatevrButtonRow
  assert(#checks==3 and specs.frame.blocker:IsShown() and not checks[1]:IsEnabled() and not checks[2].hit:IsEnabled(),
    "spec checkboxes and their labels must be disabled while the main parent is unchecked")
  assert(not controls.left:IsEnabled() and controls.right:IsEnabled(),"backup enablement must not disable the neighboring apply button")
  controls.left:Click();assert(backups==0,"a greyed-out backup button must ignore clicks")
  assert(checks[1].point[3]==checks[2].point[3] and checks[2].point[3]==checks[3].point[3]
    and checks[1].point[2]<checks[2].point[2] and checks[2].point[2]<checks[3].point[2],"spec choices must share a horizontal row when space permits")
  master.frame.control:SetChecked(true);master.frame.control:Click()
  assert(checks[1]:IsEnabled() and checks[2]:GetChecked() and not specs.frame.blocker:IsShown(),"enabling the parent must preserve selections and enable the whole spec row")
  checks[1]:SetChecked(true);checks[1]:Click();checks[2].hit:Click()
  assert(chosen[250] and not chosen[251] and not chosen[252] and controls.left:IsEnabled(),"spec controls must update their own independent values and refresh backup enablement")
  controls.left:Click();assert(backups==1,"enabled backup actions must retain their callback")
  status="Frost: main; last backup: Nov 07 14:36.\nA longer live status message can wrap without overlapping the controls below it."
  Panel:RefreshValues()
  assert(inline.frame.Title:GetText()==status and inline.frame:GetHeight()>=36,"inline status must refresh and resize without a status button")
  master.frame.control:SetChecked(false);master.frame.control:Click()
  checks[1].hit:Click()
  assert(chosen[250] and not checks[1]:IsEnabled() and not controls.left:IsEnabled(),"disabling main mode must retain checked choices while blocking edits and backup clicks")
  specs.frame:SetWidth(300);specs:InitFrame(specs.frame)
  assert(specs:GetExtent()==114 and checks[2].point[3]<checks[1].point[3],"narrow settings panes must wrap the spec choices instead of clipping them")
end
