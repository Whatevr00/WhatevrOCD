local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local H=dofile("tests/helpers/InventoryHarness.lua")
local originalCreateFrame=CreateFrame
CreateFrame=function(...)
  local frame=originalCreateFrame(...)
  function frame:GetFrameLevel() return 1 end
  function frame:SetVerticalScroll(value) self.scroll=value end
  function frame:SetDefaultText(text) self.defaultText=text end
  function frame:SetAlpha(value) self.alpha=value end
  function frame:GenerateMenu()
    self.choices={}
    local root={}
    function root:CreateButton() end
    function root:CreateRadio(label,selected,callback) frame.choices[#frame.choices+1]={label=label,callback=callback} end
    self.menu(self,root)
  end
  function frame:SetupMenu(callback) self.menu=callback;self:GenerateMenu() end
  return frame
end
local core={}
assert(loadfile("WhatevrSettings.lua"))("WhatevrOCD",core)
assert(loadfile("WhatevrSettings_pages.lua"))("WhatevrOCD",core)
assert(loadfile("WhatevrOCD.lua"))("WhatevrOCD",core)
local api,panel=core.SettingsAPI,core.SettingsPanel
core.rootCategory=api.RegisterVerticalLayoutCategory("WhatevrOCD")
local inventory=api.RegisterVerticalLayoutSubcategory(core.rootCategory,"Inventory Automation")
core.InventoryManager={GetSettingsCategory=function() return inventory end}
local values={itemLevelEnabled=true,itemLevelThreshold=100,itemLevelMaxQuality=4}
local writes=0
local junk={Rules={RefreshAll=function() end}}
core.AutoJunkLoot=junk
function junk:GetSetting(key) return values[key] end
function junk:SetSetting(key,value) values[key]=value;writes=writes+1 end
function junk:UpdateMerchantButton() end
assert(loadfile("WhatevrAutoJunkLoot_options.lua"))("WhatevrOCD",core)
assert(junk:RegisterSettings())
api.OpenToCategory("Inventory Manager")
local master,threshold,rarity
for _,row in ipairs(panel.categories[3].rows) do
  local id=row.data.setting and row.data.setting.id
  if id=="WHATEVROCD_JUNK_ITEM_LEVEL_ENABLED" then master=row end
  if id=="WHATEVROCD_JUNK_MAX_RARITY" then rarity=row end
  if row.data.label=="Include Below Item Level" then threshold=row end
end
local edit=threshold.frame.autoJunkNumberControls.edit
assert(threshold.parent==master and rarity.parent==master,"both controls must depend on the Mass Auto Include checkbox")
assert(edit:IsEnabled() and rarity.frame.control:IsEnabled(),"enabled rule must allow editing both controls")
edit:SetFocus();edit:SetText("999")
master.data.setting:SetValue(false)
assert(not edit:IsEnabled() and not edit:HasFocus() and not rarity.frame.control:IsEnabled(),"unchecking must disable both controls and release keyboard focus")
assert(threshold.frame.alpha==0.45 and rarity.frame.alpha==0.45 and threshold.frame.blocker:IsShown(),"disabled controls must be gray and block mouse input")
edit:Fire("OnEnterPressed")
assert(values.itemLevelThreshold==100 and values.itemLevelMaxQuality==4 and writes==1,"disabled fields must preserve their saved values")
master.data.setting:SetValue(true)
assert(edit:IsEnabled() and rarity.frame.control:IsEnabled() and not threshold.frame.blocker:IsShown(),"rechecking must restore editing immediately")
edit:SetText("125");edit:Fire("OnEnterPressed")
rarity.frame.control.choices[3].callback()
assert(values.itemLevelThreshold==125 and values.itemLevelMaxQuality==2,"enabled controls must continue updating their settings")
print("Mass Auto Include settings dependency tests passed")
