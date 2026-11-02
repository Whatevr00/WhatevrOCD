local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local H={frames={},timers={},messages={},bags={},addons={},domains={},now=0,money=200000000,warbandMoney=500000000,mutations=0}
local function W(kind,name,parent)
  local f={kind=kind,name=name,parent=parent,shown=true,enabled=true,scripts={},hooks={},events={},children={},text="",width=800,height=500}
  if parent and parent.children then parent.children[#parent.children+1]=f end
  H.frames[#H.frames+1]=f; if name then _G[name]=f end
  function f:Fire(event,...) if self.scripts[event] then self.scripts[event](self,...) end; for _,cb in ipairs(self.hooks[event] or {}) do cb(self,...) end end
  function f:SetScript(event,cb) self.scripts[event]=cb end
  function f:HookScript(event,cb) self.hooks[event]=self.hooks[event] or {}; table.insert(self.hooks[event],cb) end
  function f:Signal(event) self:Fire(event); for _,child in ipairs(self.children) do if child.shown then child:Signal(event) end end end
  function f:Show() if not self.shown then self.shown=true; self:Signal("OnShow") end end
  function f:Hide() if self.shown then self:Signal("OnHide"); self.shown=false end end
  function f:IsShown() return self.shown end
  function f:SetShown(value) if value then self:Show() else self:Hide() end end
  function f:RegisterEvent(event) self.events[event]=true end
  f.RegisterUnitEvent=f.RegisterEvent
  function f:UnregisterEvent(event) self.events[event]=nil end
  function f:UnregisterAllEvents() self.events={} end
  function f:SetSize(width,height) self.width,self.height=width,height end
  function f:SetWidth(width) self.width=width; self:Fire("OnSizeChanged",width,self.height) end
  function f:SetHeight(height) self.height=height end
  function f:GetWidth() return self.width end
  function f:GetHeight() return self.height end
  function f:GetStringHeight() return math.max(14,math.ceil(#self.text/70)*14) end
  function f:SetPoint(...) self.point={...} end
  function f:GetPoint() return unpack(self.point or {"CENTER",UIParent,"CENTER",0,0}) end
  function f:GetName() return self.name end
  function f:GetParent() return self.parent end
  function f:SetText(text) self.text=tostring(text or ""); self:Fire("OnTextChanged",false) end
  function f:GetText() return self.text end
  function f:SetChecked(value) self.checked=value==true end
  function f:GetChecked() return self.checked==true end
  function f:Enable() self.enabled=true end
  function f:Disable() self.enabled=false end
  function f:SetEnabled(value) self.enabled=value==true end
  function f:IsEnabled() return self.enabled end
  function f:HasFocus() return self.focused==true end
  function f:SetFocus() if not self.focused then self.focused=true; self:Fire("OnEditFocusGained") end end
  function f:ClearFocus() self.focused=false; self:Fire("OnEditFocusLost") end
  function f:Click() if self.enabled then self:Fire("OnClick","LeftButton") end end
  function f:CreateFontString() return W("FontString",nil,self) end
  function f:CreateTexture() return W("Texture",nil,self) end
  function f:SetScrollChild(child) self.scrollChild=child end
  function f:GetFont() return "test.ttf",12,"" end
  function f:SetDataProvider(entries)
    self.entries=entries; self.rows={}
    for index=1,math.min(#entries,12) do
      local row=W("Button",nil,self); self.view.initializer(row,entries[index]); self.rows[#self.rows+1]=row
    end
  end
  for _,method in ipairs({"ClearAllPoints","SetAllPoints","SetToplevel","SetClampedToScreen","SetMovable","EnableMouse","RegisterForDrag","SetTitle","Raise",
    "SetFontString","SetJustifyV","SetJustifyH","SetWordWrap","SetAutoFocus","SetMaxLetters","SetTextInsets","SetNumeric","SetMultiLine","SetFontObject","HighlightText","SetTexture",
    "SetTexCoord","SetColorTexture","SetTextColor","SetShadowColor","SetShadowOffset","SetFont","RegisterForClicks","SetHighlightAtlas","SetHighlightTexture",
    "SetNormalTexture","SetAlpha","SetFrameLevel","SetFrameStrata","SetBackdrop","SetBackdropColor","SetBackdropBorderColor","StartMoving","StopMovingOrSizing"}) do
    f[method]=function() end
  end
  return f
end
wipe=function(t) for key in pairs(t) do t[key]=nil end end
UIParent=W("Frame","UIParent")
UISpecialFrames,SlashCmdList={},{}
ChatFontNormal={}
issecretvalue=function(value) return type(value)=="table" and value.secret==true end
CreateFrame=function(kind,name,parent,template)
  local frame=W(kind,name,parent)
  if template=="WowStyle1DropdownTemplate" then
    function frame:GenerateMenu()
      H.menuItems={}
      local root={}
      function root:CreateRadio(label,isSelected,callback)
        H.menuItems[#H.menuItems+1]={text=label,func=callback,checked=isSelected()}
      end
      self.menu(self,root)
    end
    function frame:SetupMenu(callback) self.menu=callback; self:GenerateMenu() end
  end
  if template=="ButtonFrameTemplate" then frame.CloseButton=W("Button",nil,frame); frame.Inset=W("Frame",nil,frame) end
  if template=="InputScrollFrameTemplate" then frame.EditBox=W("EditBox",nil,frame); frame.CharCount=W("FontString",nil,frame) end
  return frame
end
CreateDataProvider=function(entries) return entries end
CreateScrollBoxListLinearView=function()
  return {SetElementExtent=function() end,SetElementInitializer=function(self,_,callback) self.initializer=callback end}
end
ScrollUtil={InitScrollBoxListWithScrollBar=function(scroll,_,view) scroll.view=view end,
  InitScrollFrameWithScrollBar=function(scroll,bar) scroll.ScrollBar=bar end,
  AddManagedScrollBarVisibilityBehavior=function() end}
PanelTemplates_TabResize=function() end
PanelTemplates_SelectTab=function(tab) tab.selected=true end
PanelTemplates_DeselectTab=function(tab) tab.selected=false end
UIDropDownMenu_SetWidth=function() end
UIDropDownMenu_SetSelectedValue=function(menu,value) menu.selected=value end
UIDropDownMenu_SetText=function(menu,value) menu.label=value end
UIDropDownMenu_Initialize=function(menu,callback) menu.initialize=callback end
UIDropDownMenu_CreateInfo=function() return {} end
UIDropDownMenu_AddButton=function(info) H.menuItems[#H.menuItems+1]=info end
GameTooltip={SetOwner=function(self,owner) self.owner=owner; self.lines={} end,GetOwner=function(self) return self.owner end,
  SetHyperlink=function() end,SetItemByID=function() end,SetText=function() end,Show=function() end,Hide=function() end,
  AddLine=function(self,text) self.lines[#self.lines+1]=text end,AddDoubleLine=function(self,a,b) self.lines[#self.lines+1]=a..": "..b end}
GameTooltip_Hide=function() GameTooltip:Hide() end
geterrorhandler=function() return function(message) error(message) end end
GetTime=function() return H.now end
InCombatLockdown=function() return H.combat==true end
GetCursorInfo=function() return nil end
ClearCursor=function() H.mutations=H.mutations+1 end
IsShiftKeyDown=function() return false end
IsAltKeyDown=function() return false end
GetMoney=function() return H.money end
GetMoneyString=function(amount) return amount.." copper" end
UnitGUID=function() return "test-player" end
UnitLevel=function() return 90 end
GetExpansionLevel=function() return 11 end
GetMaxLevelForPlayerExpansion=function() return 90 end
C_Timer={After=function(delay,callback) H.timers[#H.timers+1]={at=H.now+delay,callback=callback} end}
C_AddOns={IsAddOnLoaded=function(name) return H.addons[name]==true end,GetAddOnInfo=function(name) if H.addons[name]~=nil then return name end end}
Enum={BankType={Character=1,Account=2},BagIndex={ReagentBag=5,CharacterBankTab_1=6,AccountBankTab_1=12},ItemQuality={Poor=0,Uncommon=2},
  ItemClass={Weapon=2,Armor=4,Profession=19,Gem=3},ItemGemSubclass={Artifactrelic=11}}
Constants={InventoryConstants={NumCharacterBankSlots=1,NumAccountBankSlots=1}}
ItemLocation={CreateFromBagAndSlot=function(_,bag,slot) return {bag=bag,slot=slot,IsValid=function() return true end} end}
C_Container={
  GetContainerNumSlots=function(bag) return (bag==0 or bag==6 or bag==12) and 4 or 0 end,
  GetContainerItemInfo=function(bag,slot) return H.bags[bag] and H.bags[bag][slot] end,
  GetContainerNumFreeSlots=function(bag) local n=0; for slot=1,4 do if not (H.bags[bag] and H.bags[bag][slot]) then n=n+1 end end; return n,0 end,
  UseContainerItem=function() H.mutations=H.mutations+1; error("Mutating inventory API in a read-only test") end,
  SplitContainerItem=function() H.mutations=H.mutations+1; error("Mutating inventory API in a read-only test") end,
  PickupContainerItem=function() H.mutations=H.mutations+1; error("Mutating inventory API in a read-only test") end,
}
C_Item={GetItemInfo=function(value)
    local id=type(value)=="number" and value or tonumber(value:match("item:(%d+)"))
    return "Item "..id,"item:"..id..":0:0:0:0:0",3,650,90,"Armor","Plate",100,"INVTYPE_CHEST",123,10,4,4,1,11,0,false
  end,GetItemIconByID=function() return 123 end,RequestLoadItemDataByID=function() end,
  GetItemMaxStackSizeByID=function() return 100 end,GetItemFamily=function() return 0 end,
  CanBeRefunded=function() return false end,GetDetailedItemLevelInfo=function() return 650 end,
  GetItemStats=function() return {} end,
}
C_Bank={CanViewBank=function() return H.bankOpen==true end,CanUseBank=function() return H.bankOpen==true end,FetchBankLockedReason=function() end,
  IsItemAllowedInBankType=function() return true end,DoesBankTypeSupportMoneyTransfer=function() return true end,
  CanDepositMoney=function() return true end,CanWithdrawMoney=function() return true end,FetchDepositedMoney=function() return H.warbandMoney end,
  DepositMoney=function(_,amount) H.mutations=H.mutations+1; H.money=H.money-amount; H.warbandMoney=H.warbandMoney+amount end,
  WithdrawMoney=function(_,amount) H.mutations=H.mutations+1; H.money=H.money+amount; H.warbandMoney=H.warbandMoney-amount end}
MerchantFrame=W("Frame","MerchantFrame")
WhatevrOCDDB,WhatevrOCDCharDB={},{}
H.core={}
function H:Load(path) assert(loadfile(path))("WhatevrOCD",self.core) end
H:Load("WhatevrOCD.lua")
function H.core:Print(message) H.messages[#H.messages+1]=message end
H:Load("WhatevrCache.lua")
for _,file in ipairs({"WhatevrBankCoordinator.lua","WhatevrItemOwnership.lua","WhatevrGold.lua","WhatevrAuctionMail.lua","WhatevrInventoryManager.lua","WhatevrGold_ui.lua","WhatevrAuctionMail_ui.lua",
  "WhatevrAutoBankDeposit_store.lua","WhatevrAutoBankDeposit_ui.lua","WhatevrAutoBankDeposit.lua","WhatevrRestocking_store.lua","WhatevrRestocking_model.lua",
  "WhatevrRestocking_engine.lua","WhatevrRestocking_ui.lua","WhatevrAutoJunkLoot_store.lua","WhatevrAutoJunkLoot_rules.lua",
  "WhatevrMerchantRepair.lua","WhatevrAutoJunkLoot_seller.lua","WhatevrAutoJunkLoot_ui.lua","WhatevrAutoJunkLoot.lua",
  "WhatevrFeatureOverlaps.lua"}) do H:Load(file) end
H.core.FeatureDomains={IsEnabled=function(_,domain,key) return H.domains[domain] and H.domains[domain][key] or false end}
H.core.modules.inventoryAutomation:OnEnable()
function H:Flush(target)
  target=target or self.now+10
  local steps=0
  while true do
    local nextIndex,at
    for index,timer in ipairs(self.timers) do if timer.at<=target and (not at or timer.at<at) then nextIndex,at=index,timer.at end end
    if not nextIndex then break end
    steps=steps+1; assert(steps<20000,"unbounded timer chain")
    self.now=at; table.remove(self.timers,nextIndex).callback()
  end
  self.now=target
end
function H:OpenBank(open)
  self.bankOpen=open
  for _,frame in ipairs(self.frames) do
    local event=open and "BANKFRAME_OPENED" or "BANKFRAME_CLOSED"
    if frame.events[event] then frame:Fire("OnEvent",event) end
  end
  self.core:CancelDeferred("bankCoordinator.start")
end
function H:Button(label,parent)
  for index=#self.frames,1,-1 do
    local frame=self.frames[index]
    if frame.kind=="Button" and frame.text==label then
      local ancestor=frame.parent
      while ancestor and ancestor~=parent do ancestor=ancestor.parent end
      if not parent or ancestor==parent then return frame end
    end
  end
  error("Button not found: "..label)
end
function H:Choose(menu,label)
  self.menuItems={}; menu:GenerateMenu()
  for _,item in ipairs(self.menuItems) do if item.text==label then item.func(); return end end
  error("Menu choice not found: "..label)
end
return H
