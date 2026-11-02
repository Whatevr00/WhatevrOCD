local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value,message) if not value then error(message,2) end end
local H=assert(loadfile("tests/helpers/InventoryHarness.lua"))()
local core,manager=H.core,H.core.InventoryManager
UnitName=function() return "Testmage" end
UnitClass=function() return "Mage","MAGE" end
RAID_CLASS_COLORS={MAGE={r=0.25,g=0.78,b=0.92}}
manager:Show("gold")
local page=WhatevrOCD_InventoryManager.pages.gold
local account,current=core.Gold:GetSettings()
local function Label(value)
  for _,frame in ipairs(H.frames) do if frame.kind=="FontString" and frame.text==value then return frame end end
  error("Label not found: "..value)
end
local function CheckBox(value,checked)
  local button=Label(value).parent
  button:SetChecked(checked); button:Fire("OnClick"); H:Flush()
end
local shared=Label("Default for all characters").parent
local character=Label("|cff40c7ebTestmage|r Rules").parent
local function Editor(card,scope)
  for _,frame in ipairs(H.frames) do if frame.kind=="EditBox" and frame.parent.parent==card and frame.parent.scope==scope then return frame,frame.parent end end
  error("Missing target editor")
end
local edit,editor=Editor(shared,"account")
local overrideEdit,overrideEditor=Editor(character,"character")
Check(not overrideEditor:IsShown(),"character amount must stay hidden until an override is enabled")
for _,widget in ipairs(H.frames) do
  Check(widget:GetText()~="Enable Automatic Gold Balancing" and widget:GetText()~="Top up from the bank when below target",
    "gold automation toggles must move out of the manager")
end
Check(shared.height==430 and shared.point[5]==-52,"main gold insets must fill the removed settings area")
edit:SetText("25000")
Check(account.target==15000 and H:Button("Save",editor):IsEnabled(),"typing must keep a draft until explicitly saved")
core.Gold:SetSetting("enabled",true)
H:OpenBank(true); H:Flush()
Check(edit:GetText()=="25000","money/bank refresh must preserve unsaved text")
H:Button("Save",editor):Click()
local confirmation=Label("|cff80ff80Target saved.|r")
H:Flush(H.now+1)
Check(confirmation:GetText()=="|cff80ff80Target saved.|r","save confirmation must remain briefly")
H:Flush(H.now+1.1)
Check(confirmation:GetText()=="","save confirmation must clear after two seconds")
Check(account.target==25000 and not H:Button("Save",editor):IsEnabled(),"Save must commit a valid default target")
CheckBox("Use a different target",true)
Check(overrideEditor:IsShown() and current.target==25000,"character override must reveal an editor initialized to the default")
overrideEdit:SetText("12345"); overrideEdit:Fire("OnEnterPressed"); H:Flush()
Check(current.target==12345 and account.target==25000,"Enter must save only the character override")
CheckBox("Use a different target",false)
Check(not overrideEditor:IsShown() and current.target==nil,"disabling override must return to the shared target")
edit:SetText("not a number"); H:Button("Save",editor):Click(); H:Flush()
Check(account.target==25000 and edit:GetText()=="not a number","invalid text must remain editable without changing saved gold")
edit:Fire("OnEscapePressed"); H:Flush()
Check(edit:GetText()=="25000" and not H:Button("Save",editor):IsEnabled(),"Escape must discard a draft")
CheckBox("Disable for this character",true)
Label("|cffffcc00Disabled|r")
CheckBox("Disable for this character",false)
for _,frame in ipairs(H.frames) do
  Check(frame.kind~="Button" or (frame.text~="Balance now" and frame.text~="Deposit to Warband" and frame.text~="Withdraw to target"),"Gold must not create manual transfer buttons")
end
local before=H.mutations
core.BankCoordinator:StartCycle(); H:Flush()
page:Refresh()
Check(H.money==250000000 and H.mutations==before+1,"automatic bank balancing must still use the protected gold transfer path")
Label("25,000 g")
edit:SetText("30000")
manager:SelectTab("junk"); manager:SelectTab("gold")
Check(edit:GetText()=="25000" and not editor.dirty,"leaving the tab must discard unsaved drafts")
manager:SelectTab("junk")
Check(not next(page.events),"hidden gold pages must release their balance/combat events")
-- The right-hand roster edits account exclusions and stays in sync with Pause.
account.characters.alt={name="Alt",realm="Other realm"}
core.Gold:SetCharacterExcluded("alt",true)
manager:SelectTab("gold"); H:Flush()
local ignored=Label("Ignored characters").parent
local roster
for _,frame in ipairs(H.frames) do if frame.parent==ignored and frame.view then roster=frame end end
Check(roster and #roster.entries==2 and roster.rows[2].check:GetChecked(),"known characters must appear in a scrollable checked-exclusion list")
Check(roster.rows[1].cap:GetText()=="Target: 25,000 g" and roster.rows[2].cap:GetText()=="|cffffcc00Disabled|r","excluded characters must show Disabled instead of their target")
Check(roster.rows[1].currentDivider:IsShown() and not roster.rows[2].currentDivider:IsShown(),"only the current-character row must show a divider")
local mutations=H.mutations
roster.rows[2].check:SetChecked(false); roster.rows[2].check:Fire("OnClick"); H:Flush()
Check(not account.excludedCharacters.alt,"unchecking an alt must update the shared exclusion")
Check(roster.rows[2].cap:GetText()=="Target: 25,000 g","reenabling an alt must restore its target")
roster.rows[1]:Click(); H:Flush()
Check(current.excluded and Label("Disable for this character").parent:GetChecked(),"roster and current-character pause must stay synchronized")
Check(roster.rows[1].cap:GetText()=="|cffffcc00Disabled|r","disabling the current character in the roster must hide its target")
Check(H.mutations==mutations,"editing ignored characters must not transfer gold")
manager:SelectTab("junk")
local oldHelpers,oldAPI=core.SettingsHelpers,core.SettingsAPI
local parentCategory={}
local oldGetCategory=manager.GetSettingsCategory
manager.GetSettingsCategory=function() return parentCategory end
local definitions={}
core.SettingsAPI={
  RegisterVerticalLayoutSubcategory=function(parent,name)
    Check(parent==parentCategory and name=="Gold","gold settings must live under Inventory Automation")
    return {name=name}
  end,
  RegisterAddOnCategory=function() end,
}
core.SettingsHelpers={
  CanRegister=function() return true end,
  AddHeader=function() end,
  AddCheckbox=function(_,category,id,label,default,get,set)
    local row={label=label,default=default,get=get,set=set}
    function row:SetParentInitializer(parent,predicate) self.parent,self.predicate=parent,predicate end
    definitions[id]=row
    return row
  end,
}
Check(core.Gold:RegisterSettings(),"gold settings must register")
local auto=definitions.WHATEVROCD_GOLD_ENABLED
local topup=definitions.WHATEVROCD_GOLD_WITHDRAW
Check(auto and topup and auto.default==false and topup.default==true,"moved settings must retain their defaults")
auto.set(false); Check(not account.enabled and not auto.get(),"settings checkbox must update existing account automation")
Check(topup.parent==auto and not topup.predicate(),"top-up setting must disable when gold balancing is off")
auto.set(true);Check(topup.predicate(),"top-up setting must re-enable with gold balancing")
topup.set(false); Check(not account.withdraw and not topup.get(),"top-up checkbox must update the existing withdrawal preference")
core.SettingsHelpers,core.SettingsAPI=oldHelpers,oldAPI
manager.GetSettingsCategory=oldGetCategory
print("Whatevr gold UI tests passed")
