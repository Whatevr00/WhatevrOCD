local H = dofile("tests/helpers/InventoryHarness.lua")
local originalCreateFrame = CreateFrame
CreateFrame = function(kind, name, parent, template)
  local frame = originalCreateFrame(kind, name, parent, template)
  function frame:GetFrameLevel() return 1 end
  function frame:SetVerticalScroll(value) self.scroll=value end
  function frame:SetMinMaxValues(low, high) self.minimum,self.maximum=low,high end
  function frame:SetValueStep(step) self.step=step end
  function frame:SetObeyStepOnDrag() end
  function frame:SetValue(value) self.value=value; self:Fire("OnValueChanged",value) end
  function frame:GenerateMenu()
    self.choices={}
    local root = {}
    function root:CreateRadio(label, isSelected, callback)
      frame.choices[#frame.choices+1]={label=label,isSelected=isSelected,callback=callback}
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
print("Whatevr standalone settings panel tests passed")
