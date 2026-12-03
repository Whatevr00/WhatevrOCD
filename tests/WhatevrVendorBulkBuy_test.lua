local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local H=dofile("tests/helpers/InventoryHarness.lua")
local core=H.core
local enabled=true
local controller
local domains={active=true}
function domains:RegisterDomain(id,_,defaults) assert(id=="vendorBulkBuy" and defaults.enabled) end
function domains:RegisterController(_,value) controller=value end
function domains:IsEnabled() return self.active and enabled end
function domains:Get() return enabled end
function domains:Set(_,_,value) enabled=value end
function domains:Apply() controller.Apply() end
core.FeatureDomains=domains
local originalCreate=CreateFrame
CreateFrame=function(...)
  local frame=originalCreate(...)
  function frame:GetSize() return self.width,self.height end
  function frame:GetNumPoints() return 1 end
  function frame:GetRegions() end
  function frame:GetObjectType() return self.kind end
  function frame:GetID() return self.id or 1 end
  function frame:SetStatusBarTexture() end
  function frame:SetStatusBarColor() end
  function frame:SetMinMaxValues() end
  function frame:SetValue(value) self.value=value end
  return frame
end
hooksecurefunc=function(object,key,callback)
  if type(object)=="string" then callback=key;key=object;object=_G end
  local original=object[key]
  object[key]=function(...) local result=original(...);callback(...);return result end
end
bit={band=function(a,b) local value,power=0,1;while a>0 and b>0 do if a%2==1 and b%2==1 then value=value+power end;a=math.floor(a/2);b=math.floor(b/2);power=power*2 end;return value end}
NUM_TOTAL_EQUIPPED_BAG_SLOTS=0
CANCEL,FREE="Cancel","Free"
local npc="merchant-one"
UnitGUID=function() return npc end
MerchantFrame.selectedTab=1
MerchantFrame:Show()
local link="|Hitem:100:0:0:0:0:0:0:0:90:0|h[Test]|h"
local offer={name="Test",texture=1,price=10,stackCount=1,numAvailable=-1,isPurchasable=true,hasExtendedCost=false}
local stack,chunk,free,bagFamily,family=20,20,4,0,0
local partial={}
local owned,bankOwned=0,0
local currencyQuantity=50
local costs={}
C_Container.GetContainerNumFreeSlots=function() return free,bagFamily end
C_Container.GetContainerNumSlots=function() return #partial end
C_Container.GetContainerItemInfo=function(_,slot) return partial[slot] end
C_Item.GetItemFamily=function() return family end
C_Item.GetItemInfo=function() return "Test",link,1,1,1,"Test","Test",stack end
C_Item.GetItemCount=function(_,bank) return owned+(bank and bankOwned or 0) end
local unique=false
C_Item.GetItemUniquenessByID=function() return unique,nil,1 end
C_CurrencyInfo={GetCurrencyInfo=function() return {quantity=currencyQuantity} end}
C_MerchantFrame={GetItemInfo=function() return offer end}
GetMerchantItemLink=function() return link end
GetMerchantItemMaxStack=function() return chunk end
GetMerchantItemCostInfo=function() return #costs end
GetMerchantItemCostItem=function(_,index) return unpack(costs[index]) end
local buys={}
BuyMerchantItem=function(index,quantity) buys[#buys+1]={index,quantity} end
local splitClick=true
local editFocus
IsModifiedClick=function(kind) return kind=="SPLITSTACK" and splitClick end
GetCurrentKeyBoardFocus=function() return editFocus end
MerchantItemButton_OnModifiedClick=function() end
StackSplitFrame=CreateFrame("Frame")
StackSplitFrame:SetSize(180,100)
StackSplitFrame:Hide()
for _,key in ipairs({"StackSplitText","StackItemCountText","LeftButton","RightButton","OkayButton","CancelButton"}) do StackSplitFrame[key]=CreateFrame("Button",nil,StackSplitFrame) end
function StackSplitFrame:OpenStackSplitFrame(max,owner,_,_,minimum)
  self.owner=owner;self.maxStack=max;self.split=minimum;self:Show()
end
function StackSplitFrame:UpdateStackText() self.StackSplitText:SetText(self.split) end
local button=CreateFrame("Button")
local originalOwner=function() error("native callback must remain untouched") end
button.SplitStack=originalOwner
assert(loadfile("WhatevrVendorBulkBuy.lua"))("WhatevrOCD",core)
local B=core.VendorBulkBuy
controller.Initialize()
local data=B:Read(1)
assert(data.limit==80,"MAX must respect actual bag capacity")
H.money=25;data=B:Read(1);assert(data.limit==2,"MAX must respect gold")
H.money=10000;offer.numAvailable=3;assert(B:Read(1).limit==3,"MAX must respect vendor stock");offer.numAvailable=-1
free=0;partial={{hyperlink=link,stackCount=13,isLocked=false}};assert(B:Read(1).limit==7,"partial stacks must contribute capacity")
partial[1].isLocked=true;assert(B:Read(1).limit==0,"locked stacks must not contribute capacity")
partial[1].isLocked=false;partial[1].hyperlink="item:100:1";assert(B:Read(1).limit==0,"different item variants must not share stack capacity")
partial={};free=4;bagFamily=32;family=0;assert(B:Read(1).limit==0,"specialized bags must not accept unrelated items")
family=32;assert(B:Read(1).limit==80,"compatible specialized bags must accept items");family=0;bagFamily=0
unique=true;bankOwned=1;assert(B:Read(1).limit==0,"unique ownership must include bank items");unique=false;bankOwned=0
stack=nil;assert(not B:Read(1),"uncached item data must not offer a guessed MAX");stack=20
costs={{1,3,"currency:42","Tokens"}};offer.hasExtendedCost=true;offer.stackCount=5
assert(B:Read(1).limit==80,"currency affordability must use vendor bundle units")
currencyQuantity=2;assert(B:Read(1).limit==0,"insufficient currency must disable purchase")
costs={{1,1,"unknown:42","Unknown"}};assert(not B:Read(1),"unknown extended costs must not permit bulk purchases")
costs={};offer.hasExtendedCost=false;offer.stackCount=1
MerchantItemButton_OnModifiedClick(button)
assert(B.offer and StackSplitFrame.owner==B.proxy and button.SplitStack==originalOwner,"bulk dialog must use an isolated owner without replacing merchant callbacks")
assert(B.stack:IsShown() and B.maximum:IsShown() and StackSplitFrame:GetHeight()==136,"native dialog must enclose the extra quantity buttons")
assert(#buys==0,"opening and selecting quantities must never buy anything")
B.stack:Click();assert(StackSplitFrame.split==20,"Stack must select one full item stack")
B.maximum:Click();assert(StackSplitFrame.split==80,"MAX must select current affordable capacity")
assert(#buys==0,"Stack and MAX must wait for native Okay")
StackSplitFrame:Hide();H:Flush(H.now)
assert(not B.offer and StackSplitFrame:GetHeight()==100 and not B.stack:IsShown(),"cancel must restore native layout and clear its offer")
editFocus=CreateFrame("EditBox");MerchantItemButton_OnModifiedClick(button);assert(not B.offer,"Shift-linking into chat must remain native");editFocus=nil
-- Non-stackable purchases are delivered one request at a time.
stack,chunk,free=1,1,5
MerchantItemButton_OnModifiedClick(button)
B.maximum:Click();assert(StackSplitFrame.split==5)
local quantity,owner=StackSplitFrame.split,StackSplitFrame.owner
StackSplitFrame:Hide();owner:SplitStack(quantity)
assert(#buys==1 and buys[1][2]==1 and B.order,"native Okay must start the confirmed quantity")
B.events:Fire("OnEvent","MERCHANT_UPDATE");assert(#buys==1,"a merchant refresh must not submit another request before delivery")
for delivered=1,5 do
  owned=delivered;B.events:Fire("OnEvent","BAG_UPDATE_DELAYED");H:Flush(H.now+0.15)
  assert(#buys==math.min(5,delivered+1),"each confirmed delivery must advance exactly one request")
end
assert(not B.order and not B.progress:IsShown(),"completed bulk order must hide progress")
local function Begin()
  MerchantFrame:Show();MerchantFrame.selectedTab=1
  MerchantItemButton_OnModifiedClick(button);B:SetQuantity(3)
  local owner=StackSplitFrame.owner;StackSplitFrame:Hide();owner:SplitStack(3)
  return #buys
end
local before=Begin();B.progress.cancel:Click();owned=owned+1;B.events:Fire("OnEvent","BAG_UPDATE_DELAYED");H:Flush(H.now+6)
assert(#buys==before and not B.order,"Cancel must stop further requests without retrying the pending purchase")
before=Begin();H:Flush(H.now+5);assert(not B.order and #buys==before,"missing delivery must time out without retrying")
before=Begin();owned=owned+1;H:Flush(H.now+5)
assert(B.order and B.order.remaining==2 and #buys==before,"the timeout must acknowledge visible delivery without a bag event")
H:Flush(H.now+0.15)
assert(B.order and #buys==before+1,"confirmed delivery must advance to the next remaining chunk exactly once")
B.progress.cancel:Click()
before=Begin();owned=owned+1;offer.price=11;H:Flush(H.now+5)
assert(not B.order and #buys==before,"the timeout must not continue buying from a changed offer");offer.price=10
before=Begin();offer.price=11;B.events:Fire("OnEvent","MERCHANT_UPDATE");H:Flush(H.now+6)
assert(not B.order and #buys==before,"price changes must stop the order");offer.price=10
before=Begin();npc="merchant-two";B.events:Fire("OnEvent","MERCHANT_UPDATE");H:Flush(H.now+6)
assert(not B.order and #buys==before,"merchant changes must stop the order");npc="merchant-one"
before=Begin();B.events:Fire("OnEvent","MERCHANT_CLOSED");H:Flush(H.now+6)
assert(not B.order and #buys==before,"closing merchant must cancel order")
before=Begin();H.combat=true;B.events:Fire("OnEvent","PLAYER_REGEN_DISABLED");H:Flush(H.now+6)
assert(not B.order and #buys==before,"entering combat must cancel order");H.combat=false
before=Begin();enabled=false;controller.Apply();H:Flush(H.now+6)
assert(not B.order and #buys==before and not next(B.events.events),"disabling must clean up timers, events and dialog state")
MerchantItemButton_OnModifiedClick(button);assert(not B.offer and #buys==before,"permanent hook must remain inert when disabled")
assert(core.generalSettings.WHATEVROCD_VENDOR_BULK_BUY.default,"vendor purchases must default enabled")
-- A synchronous first delivery must not leave a stale timeout for request two.
enabled=true;controller.Apply();MerchantFrame:Show();MerchantFrame.selectedTab=1
local synchronous=true
BuyMerchantItem=function(index,quantity)
  buys[#buys+1]={index,quantity}
  if synchronous then
    synchronous=false;owned=owned+quantity
    B.events:Fire("OnEvent","BAG_UPDATE_DELAYED")
  end
end
local begun=H.now
Begin();H:Flush(begun+0.15)
assert(B.order and B.order.pending,"second request must wait for its own delivery")
H:Flush(begun+5.05)
assert(B.order,"a completed first request must not shorten the next request's timeout")
H:Flush(begun+5.2)
assert(not B.order,"undelivered second request must stop after its own full timeout")
controller.Disable()
print("Vendor bulk purchase migration tests passed")
