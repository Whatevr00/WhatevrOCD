local LoadFile=dofile("tests/helpers/AddonSource.lua").LoadFile
local H=dofile("tests/helpers/InventoryHarness.lua")
local originalCreateFrame=CreateFrame
CreateFrame=function(...)
  local frame=originalCreateFrame(...)
  function frame:GetFrameLevel() return 1 end
  function frame:SetVerticalScroll(value) self.scroll=value end
  function frame:SetDefaultText(text) self.defaultText=text end
  function frame:SetHyperlinksEnabled(value) self.hyperlinksEnabled=value end
  local createTexture=frame.CreateTexture
  function frame:CreateTexture(...)
    local texture=createTexture(self,...)
    function texture:SetRotation(value) self.rotation=value end
    return texture
  end
  function frame:GenerateMenu()
    self.choices={}
    local root={}
    function root:CreateRadio(label,selected,callback) frame.choices[#frame.choices+1]={label=label,selected=selected(),callback=callback} end
    function root:CreateButton(label,callback) frame.choices[#frame.choices+1]={label=label,callback=callback} end
    self.menu(self,root)
  end
  function frame:SetupMenu(callback) self.menu=callback; self:GenerateMenu() end
  return frame
end
local specID=250
UnitClass=function() return "Death Knight","DEATHKNIGHT",6 end
C_SpecializationInfo={IsInitialized=function() return true end,GetSpecialization=function() return specID-249 end,
  GetSpecializationInfo=function(index) return index+249,({"Blood","Frost","Unholy"})[index] end,
  GetNumSpecializationsForClassID=function() return 3 end}
local cached=true
local function Link(id) return ("|cff0070dd|Hitem:%d::::::::|h[Game Flask %d]|h|r"):format(id,id) end
C_Item.GetItemInfo=function(id) if cached then return "Game Flask "..id,Link(id) end end
C_Item.GetItemIconByID=function() return 54321 end
C_Item.GetItemCount=function(id) return id==241324 and 8 or 0 end
local core={}
assert(LoadFile("WhatevrSettings.lua"))("WhatevrOCD",core)
assert(LoadFile("WhatevrSettings_pages.lua"))("WhatevrOCD",core)
assert(LoadFile("WhatevrOCD.lua"))("WhatevrOCD",core)
local api,panel=core.SettingsAPI,core.SettingsPanel
core.rootCategory=api.RegisterVerticalLayoutCategory("WhatevrOCD")
assert(LoadFile("WhatevrAutoFlask.lua"))("WhatevrOCD",core)
local flask=core.AutoFlask
flask.enabled=true
local updates,rebuilds=0,0
function flask:ScheduleMacroUpdate() updates=updates+1 end
function flask:ForceMacroRebuild() rebuilds=rebuilds+1 end
api.OpenToCategory(core.rootCategory:GetID())
assert(flask:RegisterSettings())
local foundNavigation=false
for _,button in ipairs(WhatevrOCD_Settings.navButtons) do
  if button:IsShown() and button.label:GetText()=="Auto Flask" then foundNavigation=true end
end
assert(foundNavigation,"enabling Auto Flask while settings are open must add its sidebar page immediately")
local source
for _,category in ipairs(panel.categories) do if category.name=="Auto Flask" then source=category;break end end
assert(source,"Auto Flask must register its source settings category")
api.OpenToCategory(source:GetID())
WhatevrOCD_Settings.content:SetWidth(880)
local page=panel.pageCache.autoFlask
assert(page and page.name=="Auto Flask" and panel:ResolveCategory(source)==page,"Auto Flask must have its own mapped sidebar page")
local editor,custom,copy,summary,header,first,rows
rows={}
for _,row in ipairs(page.rows) do
  local data=row.data
  if row.kind=="header" and data.text=="Macro Status" then header=row end
  if data.setting and data.setting.id=="WHATEVROCD_AUTO_FLASK_EDITOR" then editor=row end
  if data.setting and data.setting.id=="WHATEVROCD_AUTO_FLASK_CUSTOM" then custom=row end
  if data.leftText=="Copy Default" then copy=row end
  if row.frame and row.frame.flaskStatus then summary=row end
  if data.flaskItem then rows[#rows+1]=row end
end
first=rows[1]
assert(#rows==16 and #editor.frame.control.choices==4,"the editor must expose all known flask ranks and current-class specs")
assert(editor.data.setting:GetValue()==250 and not custom.data.setting:GetValue(),"the active spec must initially inherit Default")
assert(not first.frame.control:IsEnabled() and not first.frame.orderDown:IsEnabled() and not copy:IsEnabled(),"inherited item rows and copying must stay disabled")
assert(summary.frame.flaskStatus:GetText():find("Using Default",1,true) and summary.frame.hyperlinksEnabled,"status must explain inheritance and support item hyperlinks")
assert(first.frame.label:GetText():find("(0 In Bags)",1,true),"each row must display its carried count")
assert(first.frame.label:GetText():find("(Rank 2)",1,true),"quality rank must remain explicit when the cached game link omits it")
assert(header.sectionInset:GetWidth()==880 and header.layoutY<editor.layoutY,"macro status must span the page above the editor")
assert(updates==0,"opening settings must not change priorities or schedule macro writes")
editor.data.setting:SetValue(0)
assert(first.frame.control:IsEnabled() and not custom:IsEnabled(),"Default must be directly editable and have no spec-override toggle")
first.data.setting:SetValue(true)
assert(flask:IsItemEnabled(0,first.data.itemID) and updates==1,"item checkboxes must change the selected profile")
local second=rows[2]
second.frame.orderUp:Click()
assert(second.layoutY<first.layoutY and second.frame.label:GetText():sub(1,2)=="1.","reordering must update both row position and priority number")
for index=2,#rows do
  if rows[index]~=second then assert(rows[index].frame.point[2]==first.frame.point[2],"priority rows must remain in one vertical column at wide widths") end
end
assert(not second.frame.orderUp:IsEnabled() and first.frame.orderUp:IsEnabled(),"arrow boundaries must follow the edited order")
editor.data.setting:SetValue(251)
local before=updates
assert(flask:GetEditingSpecID()==251 and flask:GetActiveContext().specID==250 and updates==before,"switching the editor must never switch the runtime spec or schedule a macro update")
assert(not second.frame.control:IsEnabled(),"new spec views must inherit read-only Default rows")
custom.data.setting:SetValue(true)
assert(first.frame.control:IsEnabled() and copy:IsEnabled() and flask:IsItemEnabled(251,first.data.itemID),"enabling customization must copy Default before allowing edits")
first.data.setting:SetValue(false)
assert(not flask:IsItemEnabled(251,first.data.itemID) and flask:IsItemEnabled(0,first.data.itemID),"inactive spec edits must not change Default")
copy.frame.whatevrButtonRow.left:Click()
assert(flask:IsItemEnabled(251,first.data.itemID),"Copy Default must replace the selected custom profile")
custom.data.setting:SetValue(false)
assert(not first.frame.control:IsEnabled() and not copy:IsEnabled(),"turning customization off must restore inheritance and disable dependent controls")
local hovered,opened
GameTooltip.SetHyperlink=function(_,link) hovered=link end
SetItemRef=function(link) opened=link end
HandleModifiedItemClick=function() return false end
first.frame.hit:Fire("OnEnter")
assert(hovered==Link(first.data.itemID),"item hover must use the real cached game link")
first.frame.hit:Click()
assert(opened=="item:"..first.data.itemID.."::::::::","item-link clicks must remain available even when priority editing is inherited")
cached=false; panel:Layout()
assert(first.frame.label:GetText():find("|T54321:32:32:0:0|t",1,true) and first.frame.label:GetText():find("|Hitem:",1,true),"uncached items must retain an icon and valid link")
cached=true; WhatevrOCD_Settings:Fire("OnEvent","GET_ITEM_INFO_RECEIVED",first.data.itemID,true)
assert(first.frame.label:GetText():find(Link(first.data.itemID),1,true),"metadata arrival must refresh item labels")
header.frame.actionButton:Click(); assert(rebuilds==1,"Rebuild Macro must remain functional")
flask.enabled=false; flask:RefreshSettings()
assert(not editor.frame.control:IsEnabled() and not custom:IsEnabled() and not first.frame.orderDown:IsEnabled(),"disabling the module must disable all dependent editor controls")
WhatevrOCD_Settings.content:SetWidth(500)
assert(header.sectionInset:GetWidth()==500,"the page must fit narrow settings windows")
WhatevrOCD_Settings:Hide()
assert(not WhatevrOCD_Settings.events.GET_ITEM_INFO_RECEIVED,"closed settings must stop receiving item metadata events")
print("Auto Flask settings inheritance, editing, ordering, links, counts, and layout tests passed")
