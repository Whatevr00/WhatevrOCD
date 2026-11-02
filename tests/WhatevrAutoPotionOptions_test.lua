local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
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
    local root={CreateButton=function() end}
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
assert(loadfile("WhatevrAutoPotion_data.lua"))("WhatevrOCD",core)
assert(loadfile("WhatevrAutoPotion_store.lua"))("WhatevrOCD",core)
local potion=core.AutoPotion
local disabled,changes,updates,rebuilds={},0,0,0
function potion:IsItemEnabled(id) return not disabled[id] end
function potion:SetItemEnabled(id,value) disabled[id]=not value;changes=changes+1;return true end
function potion:ScheduleMacroUpdate() updates=updates+1 end
function potion:ForceMacroRebuild() rebuilds=rebuilds+1 end
function potion:GetMacroStatuses()
  return {AutoHpot={state="ready",message="Health ready",selected={self.Catalog[1].items[1].name,self.Catalog[1].items[2].name}},
    AutoBpot={state="ready",message="Battle ready",selected={self.Catalog[2].items[1].name}}}
end
local cached=true
local function Link(id) return ("|cff0070dd|Hitem:%d::::::::|h[Game Item %d]|h|r"):format(id,id) end
C_Item.GetItemInfo=function(id)
  if not cached then return nil end
  return "Game Item "..id,Link(id),3,nil,nil,nil,nil,nil,nil,12345
end
C_Item.GetItemIconByID=function() return 54321 end
local hovered,opened,modified
GameTooltip.SetHyperlink=function(_,link) hovered=link end
SetItemRef=function(payload) opened=payload end
HandleModifiedItemClick=function(link) modified=link;return false end
assert(loadfile("WhatevrAutoPotion_options.lua"))("WhatevrOCD",core)
assert(potion:RegisterSettings())
local source=panel.categories[2]
api.OpenToCategory(source:GetID())
WhatevrOCD_Settings.content:SetWidth(880)
local page=panel.pageCache.autoPotion
local status,health,battle,firstHealth,firstBattle
local healthRows,battleRows={},{}
for _,row in ipairs(page.rows) do
  if row.kind=="header" then
    if row.data.text=="Macro Status" then status=row end
    if row.data.text=="Auto Health Potion" then health=row end
    if row.data.text=="Auto Battle Potion" then battle=row end
  elseif row.data.itemID then
    if row.data.setting.id:find("AUTOHPOT",1,true) then healthRows[#healthRows+1]=row
    else battleRows[#battleRows+1]=row end
  end
end
firstHealth,firstBattle=healthRows[1],battleRows[1]
assert(status.sectionInset:GetWidth()==880 and status.layoutY<health.layoutY,"status must span the top of the page")
assert(status.frame.actionButton and status.frame.actionButton.point[1]=="TOPRIGHT","Rebuild Macros must sit in the section header")
local statusBody
for _,frame in ipairs(H.frames) do if frame.autoPotionStatusControls then statusBody=frame end end
assert(statusBody.hyperlinksEnabled and statusBody.autoPotionStatusControls.health:GetText():find(Link(potion.Catalog[1].items[1].id),1,true)
  and statusBody.autoPotionStatusControls.health:GetText():find(Link(potion.Catalog[1].items[2].id),1,true),
  "health status must show clickable item links for both sequence items")
assert(statusBody.autoPotionStatusControls.battle:GetText():find(Link(potion.Catalog[2].items[1].id),1,true),"battle status must show the selected potion link")
assert(health.layoutY==battle.layoutY and health.sectionInset.point[2]==0 and battle.sectionInset.point[2]>400,
  "health must be left and battle right below status")
for _,rows in ipairs({healthRows,battleRows}) do
  for index,row in ipairs(rows) do
    assert(row.frame.label:GetText():find(index..". |T12345:32:32:0:0|t ",1,true),"larger item icon and priority must be displayed")
    assert(not row.data.tooltip and row.frame.description:GetText()=="","item rows must omit the repeated gray description")
    assert(row.frame.label:GetText():find(Link(row.data.itemID),1,true),"label must contain the actual cached game item link")
    if index>1 then assert(row.layoutY>rows[index-1].layoutY,"priority order must remain vertical") end
  end
end
assert(changes==0 and rebuilds==0,"opening settings must not change item choices or rebuild macros")
firstHealth.frame.hit:Fire("OnEnter")
assert(hovered==Link(firstHealth.data.itemID),"hovering the item must show its tooltip")
firstHealth.frame.hit:Click()
assert(opened=="item:"..firstHealth.data.itemID.."::::::::" and modified==Link(firstHealth.data.itemID),"clicks must use standard item-link behavior")
assert(changes==0,"clicking an item link must not toggle its checkbox")
statusBody:Fire("OnHyperlinkClick","item:245898",Link(245898),"LeftButton")
assert(opened=="item:245898","status hyperlinks must open the actual item")
firstHealth.frame.control:SetChecked(false);firstHealth.frame.control:Click()
assert(disabled[firstHealth.data.itemID] and updates==1,"checkbox must still control macro selection")
HandleModifiedItemClick=function() return true end
opened=nil;firstHealth.frame.hit:Click()
assert(opened==nil,"handled modified clicks must not also open the item window")
cached=false;panel:Layout()
assert(firstHealth.frame.label:GetText():find("|T54321:32:32:0:0|t",1,true) and firstHealth.frame.label:GetText():find("|Hitem:",1,true),
  "uncached items must retain an icon and valid fallback link")
cached=true;WhatevrOCD_Settings:Fire("OnEvent","GET_ITEM_INFO_RECEIVED",firstHealth.data.itemID,true)
assert(firstHealth.frame.label:GetText():find(Link(firstHealth.data.itemID),1,true),"loaded item data must refresh the displayed link")
status.frame.actionButton:Click()
assert(rebuilds==1,"Rebuild Macros button must remain functional")
assert(not firstBattle.frame.orderUp:IsEnabled() and not battleRows[#battleRows].frame.orderDown:IsEnabled(),
  "first up and last down arrows must be disabled")
assert(#firstBattle.frame.orderUp.chevrons==2 and firstBattle.frame.orderUp.chevrons[1].rotation>0
  and firstBattle.frame.orderDown.chevrons[1].rotation<0,"reordering must use simple opposing chevrons")
local secondBattle=battleRows[2]
secondBattle.frame.orderUp:Click()
assert(secondBattle.layoutY<firstBattle.layoutY and secondBattle.frame.label:GetText():sub(1,2)=="1.",
  "moving up must reposition the item and update its priority number")
assert(not secondBattle.frame.orderUp:IsEnabled() and firstBattle.frame.orderUp:IsEnabled(),
  "arrow limits must follow the new order")
assert(updates==2 and changes==1,"moving an item must schedule a macro update without changing checkboxes")
assert(potion:GetItemPriority("AutoHpot",firstHealth.data.itemID)==1,"battle reordering must leave the health list alone")
assert(WhatevrOCDDB.potionMacros.itemOrder.AutoBpot[1]==secondBattle.data.itemID,"arrow changes must persist")
secondBattle.frame.orderDown:Click()
assert(firstBattle.layoutY<secondBattle.layoutY and firstBattle.frame.label:GetText():sub(1,2)=="1.","down arrow must restore the order")
WhatevrOCD_Settings.content:SetWidth(500)
assert(battle.layoutY>health.layoutY and battle.sectionInset.point[2]==0,"narrow pages must stack potion groups")
WhatevrOCD_Settings:Hide()
assert(not WhatevrOCD_Settings.events.GET_ITEM_INFO_RECEIVED,"closed settings must stop listening for item metadata")
print("Auto Potion settings layout and item-link tests passed")
