local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value,message) if not value then error(message,2) end end
local H=assert(loadfile("tests/helpers/InventoryHarness.lua"))()
local core,manager=H.core,H.core.InventoryManager
UnitName=function() return "Testmage" end
UnitClass=function() return "Mage", "MAGE" end
RAID_CLASS_COLORS={MAGE={r=0.25,g=0.75,b=1}}
core.AutoJunkLoot:AddItem(100,"warband")
core.AutoBankDeposit:AddItem(200,"personal")
core.Restocking:AddRule(300,5,"warband")
manager:Show("junk")
local frame=WhatevrOCD_InventoryManager
Check(frame and frame.pages.junk,"junk page must construct")
for _,id in ipairs({"deposits","restocking","gold","auctionmail"}) do
  Check(manager:SelectTab(id),id.." page must construct and refresh")
  Check(frame.pages[id],id.." page must exist")
end
local count=0; for _ in pairs(frame.tabs) do count=count+1 end
Check(count==5 and not frame.tabs.preview and not frame.tabs.bulk and not frame.tabs.overlaps,"only the five inventory tabs may be registered")
Check(core.InventoryPreview==nil and core.InventoryActions==nil and manager.ToggleSelection==nil,
  "removed preview and bulk systems must have no runtime model or selection state")
Check(H.mutations==0,"opening and refreshing pages must not transfer items or gold")
manager:SelectTab("junk")
local list=frame.pages.junk.lists.warband
local function Scroll(root)
  if root.view then return root end
  for _,child in ipairs(root.children) do local found=Scroll(child); if found then return found end end
end
local scroll=Scroll(list)
Check(scroll.rows[1].itemID==100,"shared list must render assigned items")
Check(scroll.rows[1].remove:GetText()=="Remove","junk assignments must use the quieter Remove action")
local display=manager:GetItemDisplay(100)
display.name="Example Item"; display.link="|cff0070dd|Hitem:100:0|h[Example Item]|h|r"
list:Refresh()
Check(scroll.rows[1].name:GetText()==display.link,"item names must retain the original colored hyperlink and brackets")
local inserted
ChatEdit_InsertLink=function(link) inserted=link end
IsShiftKeyDown=function() return true end
scroll.rows[1]:Click()
IsShiftKeyDown=function() return false end
Check(inserted==nil,"Inventory Manager must not insert item links on Shift-click")
scroll.rows[1].remove:Fire("OnEnter")
Check(GameTooltip.lines[2]=="Removes the junk assignment. Keeps the item.","Remove must explain that the item is kept")
local characterTitle
for _,child in ipairs(frame.pages.junk.lists.character.children) do
  if child:GetText()=="|cff40bfffTestmage|r Junk" then characterTitle=child end
end
Check(characterTitle,"character heading must use the character name and class color")
scroll.rows[1]:Fire("OnEnter")
Check(#GameTooltip.lines==0 and manager.AddOwnershipTooltip==nil,"item hover must not append managed-by details")
scroll.rows[1]:Click(); H:Flush()
Check(core.AutoJunkLoot:GetList("warband")[100],"ordinary row clicks must preserve assignments")
Check(manager.SetSearchText==nil and manager.ShowImport==nil,"search and direct imports must be removed")
Check(core.AutoJunkLoot.ImportItems==nil and core.AutoBankDeposit.ImportItems==nil and core.Restocking.ImportRules==nil,
  "removed import parsers must not remain in the stores")
-- Styling must preserve single-item editing and restocking target handling.
local input
for _,child in ipairs(list.children) do if child.kind=="EditBox" then input=child end end
local add=H:Button("Add Item",list)
Check(not add:IsEnabled(),"an empty input must disable Add Item")
input:SetText("   "); Check(not add:IsEnabled(),"whitespace must not enable Add Item")
input:SetText("123"); Check(add:IsEnabled(),"item text must enable Add Item")
add:Click()
local feedback
for _,child in ipairs(list.children) do
  if child:GetText():find("Item marked as junk",1,true) then feedback=child end
end
Check(feedback,"adding junk must show confirmation immediately")
H:Flush(H.now+1)
Check(feedback:GetText():find("Item marked as junk",1,true),"confirmation must remain visible briefly")
-- A repeated action must restart the timer, rather than expire with the first one.
input:SetText("123"); add:Click()
H:Flush(H.now+1.1)
Check(feedback:GetText():find("already on this list",1,true),"new confirmation must receive its own two seconds")
H:Flush(H.now+1)
Check(feedback:GetText()=="","confirmation must clear after two seconds without a drag hint")
Check(not add:IsEnabled(),"successful assignment must clear and disable the input")
Check(core.AutoJunkLoot:GetList("warband")[123],"redesigned junk panel must add individual items")
for _,row in ipairs(scroll.rows) do if row.itemID==123 then row.remove:Click(); break end end
H:Flush()
Check(not core.AutoJunkLoot:GetList("warband")[123],"redesigned junk panel must remove individual items")
manager:SelectTab("deposits")
local deposits=frame.pages.deposits.lists.personal
local depositScroll=Scroll(deposits)
Check(depositScroll.rows[1].itemID==200,"personal deposits must keep their destination")
Check(depositScroll.rows[1].remove:GetText()=="Remove","deposits must share the quieter action")
depositScroll.rows[1].remove:Fire("OnEnter")
Check(GameTooltip.lines[2]=="Removes the deposit assignment. Keeps the item.","deposit tooltip must describe deposit assignment removal")
local depositInput,depositTitle
for _,child in ipairs(deposits.children) do
  if child.kind=="EditBox" then depositInput=child end
  if child:GetText()=="|cff40bfffTestmage|r Deposits" then depositTitle=child end
end
Check(depositTitle,"deposits heading must share class-colored character naming")
local depositAdd=H:Button("Add Item",deposits)
Check(not depositAdd:IsEnabled(),"empty deposit input must disable Add Item")
depositInput:SetText("201"); depositAdd:Click()
local depositFeedback
for _,child in ipairs(deposits.children) do
  if child:GetText()=="|cff80ff80Item assigned.|r" then depositFeedback=child end
end
Check(depositFeedback,"deposit assignment must display confirmation")
H:Flush(H.now+2.1)
Check(depositFeedback:GetText()=="","deposit confirmation must clear without a drag hint")
Check(core.AutoBankDeposit:GetItemSet("personal")[201] and not core.AutoBankDeposit:GetItemSet("warband")[201],
  "adding personal deposits must preserve bank routing")
for _,row in ipairs(depositScroll.rows) do if row.itemID==201 then row.remove:Click(); break end end
H:Flush()
Check(not core.AutoBankDeposit:GetItemSet("personal")[201],"Remove must remove the deposit assignment")
manager:SelectTab("restocking")
local rules=Scroll(frame.pages.restocking)
local restockingTitle
for _,child in ipairs(frame.pages.restocking.children) do
  Check(child:GetText()~="Export Rules","restocking must not offer Export Rules")
  if child:GetText()=="Restocking" then restockingTitle=child end
end
Check(restockingTitle,"restocking must have a main header")
local rule=rules.rows[1]
Check(rule and rule.itemID==300,"restocking table must render the saved rule")
Check(rule.carried:GetText()=="|cff9999990|r","zero carried items must use grey")
Check(not rule.remove.scripts.OnEnter and not rule.target.scripts.OnEnter,"restocking controls must not add tooltips")
local stockInput,stockPlaceholder,stockSubtitle
for _,child in ipairs(frame.pages.restocking.children) do
  if child.kind=="EditBox" then stockInput=child end
  if child:GetText():find("Rules are Character-Specific.",1,true) then stockSubtitle=child end
  Check(not child:GetText():find("Bank selects where",1,true),"old restocking footer must be removed")
end
Check(stockSubtitle,"character-specific explanation must appear at the top")
for _,child in ipairs(stockInput.children) do
  if child:GetText()=="Item ID or item link" then stockPlaceholder=child end
end
Check(stockPlaceholder and stockPlaceholder:IsShown(),"restocking must show the input placeholder")
local stockAdd=H:Button("Add Item",frame.pages.restocking)
Check(not stockAdd:IsEnabled(),"empty restocking input must disable Add Item")
stockInput:SetText("   "); Check(not stockAdd:IsEnabled(),"whitespace must keep restocking Add Item disabled")
stockInput:SetText("301"); stockAdd:Click()
local stockFeedback
for _,child in ipairs(frame.pages.restocking.children) do
  if child:GetText()=="|cff80ff80Rule added with target 1.|r" then stockFeedback=child end
end
Check(stockFeedback and core.Restocking:HasRule(301),"restocking Add Item must add a rule and show confirmation")
H:Flush(H.now+2.1)
Check(stockFeedback:GetText()=="","restocking confirmations must clear after two seconds")
for _,row in ipairs(rules.rows) do if row.itemID==301 then row.remove:Click(); break end end
H:Flush(); Check(not core.Restocking:HasRule(301),"quiet Remove must still remove restocking rules")
local buildCounts=core.Restocking.BuildCounts
core.Restocking.BuildCounts=function() return {[300]=2} end
frame.pages.restocking:Refresh()
Check(rules.rows[1].carried:GetText()=="|cffffcc002|r","below-target carried count must use amber")
core.Restocking.BuildCounts=function() return {[300]=5} end
frame.pages.restocking:Refresh()
Check(rules.rows[1].carried:GetText()=="|cff80ff805|r","stocked carried count must use green")
core.Restocking.BuildCounts=buildCounts
frame.pages.restocking:Refresh(); rule=rules.rows[1]
rule.target:SetText("9"); rule.target:Fire("OnEscapePressed"); H:Flush()
Check(core.Restocking:GetRules()[300].target==5,"Escape must discard an unsaved target before focus-loss handling")
rule.target:SetText("9"); rule.target:Fire("OnEnterPressed"); H:Flush()
Check(core.Restocking:GetRules()[300].target==9,"Enter must save the target")
rule=rules.rows[1]
H:Choose(rule.bankDropdown,"Personal"); H:Flush()
Check(core.Restocking:GetRules()[300].bank=="personal","redesigned bank selector must update the existing rule")
rule=rules.rows[1]; rule:Fire("OnEnter")
Check(#GameTooltip.lines==0,"restocking hover must also omit managed-by details")
core.AutoJunkLoot:ShowExport("character")
local dialog=WhatevrOCD_InventoryTransfer
Check(dialog and dialog:IsShown() and not dialog.action,"exports must work without an import action")
core.AutoBankDeposit:ShowExport("warband")
Check(core.Restocking.ShowExport==nil and core.Restocking.ExportRules==nil,"restocking exports must be removed")
manager:SelectTab("gold")
Check(frame.pages.gold.events.PLAYER_MONEY,"visible gold page must listen for balance changes")
core.modules.inventoryAutomation:OnDisable()
Check(not frame:IsShown() and not dialog:IsShown(),"disabling the manager must close its windows")
Check(not next(frame.pages.gold.events),"disabled pages must release events")
Check(H.mutations==0,"manager edits must avoid inventory and money APIs")
print("Whatevr inventory page tests passed")
