local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
dofile("tests/helpers/InventoryHarness.lua")
local originalCreateFrame=CreateFrame
CreateFrame=function(...)
  local frame=originalCreateFrame(...)
  function frame:GetFrameLevel() return 1 end
  function frame:SetVerticalScroll(value) self.scroll=value end
  function frame:SetDefaultText(text) self.defaultText=text end
  function frame:SetMinMaxValues() end
  function frame:SetValueStep() end
  function frame:SetObeyStepOnDrag() end
  function frame:SetValue(value) self.value=value;self:Fire("OnValueChanged",value) end
  function frame:GenerateMenu() self.menu(self,{CreateButton=function() end}) end
  function frame:SetupMenu(callback) self.menu=callback;self:GenerateMenu() end
  return frame
end
local core={}
assert(loadfile("WhatevrSettings.lua"))("WhatevrOCD",core)
assert(loadfile("WhatevrSettings_pages.lua"))("WhatevrOCD",core)
assert(loadfile("WhatevrOCD.lua"))("WhatevrOCD",core)
local api,panel=core.SettingsAPI,core.SettingsPanel
core.rootCategory=api.RegisterVerticalLayoutCategory("WhatevrOCD")
local values={intensity=0.18}
for _,key in ipairs({"unitFrames","raidFrames","damageMeter","objectiveTracker","auras","classResources","cooldownManager","tooltips","minimap"}) do values[key]=true end
local applied={}
core.DarkMode={DEFAULTS=values,db=values,Controller={RequestApply=function(_,key) applied[#applied+1]=key or "all" end}}
assert(loadfile("WhatevrDarkMode_options.lua"))("WhatevrOCD",core)
assert(core.DarkMode.Options:Register())
local source=panel.categories[2]
assert(#source.rows==11 and source.rows[1].data.text=="Dark Mode" and source.rows[2].kind=="slider",
  "Dark Mode must have its own heading, Brightness first, and nine checkboxes")
local labels={"Aura Borders","Class Resources","Cooldown Manager Buff Bars","Damage Meter Headers","Minimap",
  "Objective Tracker Headers","Party And Raid Borders","Tooltips","Unit Frames"}
for index,label in ipairs(labels) do assert(source.rows[index+2].data.setting.label==label,"checkboxes must be alphabetized") end
api.OpenToCategory(source:GetID());WhatevrOCD_Settings.content:SetWidth(880)
local page=panel.pageCache.appearance
local header=page.rows[1]
assert(#page.blocks==1 and header.sectionInset:GetWidth()==880,"all Dark Mode settings must share one full-width inset")
local brightness=source.rows[2]
assert(brightness.frame.point[2]==8 and brightness.layoutY<source.rows[3].layoutY,"Brightness must stay at the upper left")
assert(source.rows[6].frame.point[2]==8 and source.rows[7].frame.point[2]>400,"alphabetized options must read down the left column then the right")
assert(source.rows[7].layoutY==brightness.layoutY,"right column must start beside Brightness")
assert(#applied==0,"opening settings must not apply changes or alter saved settings")
source.rows[3].data.setting:SetValue(false)
assert(not values.auras and applied[1]=="auras","alphabetizing must retain the correct checkbox binding")
brightness.data.setting:SetValue(0.4)
assert(values.intensity==0.4 and applied[2]=="all","Brightness must keep updating the existing intensity setting")
WhatevrOCD_Settings.content:SetWidth(500)
for index=3,#source.rows do
  assert(source.rows[index].frame.point[2]==8 and source.rows[index].layoutY>source.rows[index-1].layoutY,
    "narrow layout must retain alphabetical order in one column")
end
print("Dark Mode settings organization tests passed")
