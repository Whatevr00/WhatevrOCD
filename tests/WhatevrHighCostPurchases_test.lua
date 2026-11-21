local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local controller,defaults,hook,pending
local options={autoConfirmHighCostPurchases=true}
local domains={active=true}
function domains:RegisterDomain(_,_,value) defaults=value end
function domains:RegisterController(_,value) controller=value end
function domains:IsEnabled(_,key) return self.active and options[key]==true end
CreateFrame=function() return {SetScript=function() end,RegisterEvent=function() end,UnregisterAllEvents=function() end} end
StaticPopup_Show=function() end
hooksecurefunc=function(_,fn) hook=fn end
local core={FeatureDomains=domains}
function core:Defer(key,_,fn) pending=pending or {};pending[key]=fn end
function core:CancelDeferredOwner() pending=nil end
function core.SafeMethod(object,key,...) if object and type(object[key])=="function" then return pcall(object[key],object,...) end return false end
function core.IsUsableObject(object) return object~=nil end
function core.SafeCall(fn,...) if type(fn)~="function" then return false end return pcall(fn,...) end
local function Flush()
  local work=pending;pending=nil
  for _,fn in pairs(work or {}) do fn() end
end
local open,buttonEnabled,visible=true,true,true
local clicks=0
local button={IsEnabled=function() return buttonEnabled end,Click=function() clicks=clicks+1;visible=false end}
local popup={which="CONFIRM_HIGH_COST_ITEM",GetButton1=function() return button end,ItemFrame={link="item:123"}}
MerchantFrame={IsShown=function() return open end}
StaticPopup_FindVisible=function(which) if visible and popup and popup.which==which then return popup end end
C_Item={IsDecorItem=function() return true end}
assert(loadfile("WhatevrAutomation.lua"))("WhatevrOCD",core)
assert(defaults.autoConfirmHighCostPurchases,"migration must default on")
controller.Initialize()
hook("CONFIRM_HIGH_COST_ITEM");Flush();assert(clicks==1,"chosen high-cost purchase must be confirmed")
visible=true;options.autoConfirmDecorPurchases=true
hook("CONFIRM_HIGH_COST_ITEM");Flush();assert(clicks==2,"decor and high-cost options must not double-confirm")
visible=true;hook("CONFIRM_HIGH_COST_ITEM");options.autoConfirmHighCostPurchases=false;Flush();assert(clicks==2,"disabling before callback must prevent confirmation")
options.autoConfirmHighCostPurchases=true;options.autoConfirmDecorPurchases=false
hook("CONFIRM_PURCHASE_TOKEN_ITEM");hook("CONFIRM_PURCHASE_NONREFUNDABLE_ITEM");hook("DELETE_GOOD_ITEM");Flush()
assert(clicks==2,"other confirmations must not be accepted by this feature")
hook("CONFIRM_HIGH_COST_ITEM");visible=false;Flush();assert(clicks==2,"closed popup must not be clicked")
visible=true;hook("CONFIRM_HIGH_COST_ITEM");open=false;Flush();assert(clicks==2,"closing the merchant must prevent confirmation")
open=true;buttonEnabled=false;hook("CONFIRM_HIGH_COST_ITEM");Flush();assert(clicks==2,"disabled confirm button must be left alone")
buttonEnabled=true;hook("CONFIRM_HIGH_COST_ITEM")
popup={which="CONFIRM_HIGH_COST_ITEM",GetButton1=function() return button end};Flush()
assert(clicks==2,"a replacement dialog must not be confirmed by an old callback")
popup.GetButton1=nil;popup.GetButton=function(_,index) assert(index==1);return button end
hook("CONFIRM_HIGH_COST_ITEM");Flush();assert(clicks==3,"the alternate button API must work")
visible=true;hook("CONFIRM_HIGH_COST_ITEM");domains.active=false;controller.Disable();Flush()
assert(clicks==3 and pending==nil,"module shutdown must cancel pending confirmations")
assert(defaults.autoConfirmTradeTimerRemoval,"trade-timer confirmation must default on")
domains.active=true;options.autoConfirmHighCostPurchases=false;options.autoConfirmTradeTimerRemoval=true
controller.Initialize()
popup.which="CONFIRM_MERCHANT_TRADE_TIMER_REMOVAL"
visible=true
hook("CONFIRM_HIGH_COST_ITEM");Flush();assert(clicks==3,"trade-timer confirmation must not enable expensive-purchase confirmation")
hook(popup.which);hook(popup.which);Flush();assert(clicks==4,"trade-timer warning must confirm once even after duplicate callbacks")
visible=true;hook(popup.which);options.autoConfirmTradeTimerRemoval=false;Flush()
assert(clicks==4,"disabling trade-timer confirmation must stop a pending action")
options.autoConfirmTradeTimerRemoval=true;open=false;hook(popup.which);Flush()
assert(clicks==4,"trade-timer warning must not confirm after the vendor closes")
open=true;buttonEnabled=false;hook(popup.which);Flush()
assert(clicks==4,"disabled trade-timer confirm button must not be clicked")
buttonEnabled=true;hook(popup.which);visible=false;Flush()
assert(clicks==4,"a dismissed trade-timer dialog must not be clicked")
visible=true;hook(popup.which)
popup={which="CONFIRM_MERCHANT_TRADE_TIMER_REMOVAL",GetButton1=function() return button end};Flush()
assert(clicks==4,"a replacement trade-timer dialog must not be clicked by an old callback")
hook(popup.which);Flush();assert(clicks==5,"trade-timer warning must support the modern button API")
visible=true;hook(popup.which);domains.active=false;controller.Disable();Flush()
assert(clicks==5 and pending==nil,"shutdown must cancel pending trade-timer confirmation")
domains.active=true;options.autoConfirmTradeTimerRemoval=false;options.autoConfirmDecorPurchases=true
controller.Initialize()
popup={which="CONFIRM_PURCHASE_NONREFUNDABLE_ITEM",ItemFrame={link="item:123"},GetButton1=function() return button end}
visible=true
hook(popup.which);Flush();assert(clicks==6,"a recognized decor purchase must reach its confirmation button")
for _,check in ipairs({function() return false end,function() error("item data unavailable") end}) do
  C_Item.IsDecorItem=check;visible=true
  hook(popup.which);Flush();assert(clicks==6,"non-decor and failed decor lookups must leave the dialog manual")
end
C_Item.IsDecorItem=function() return true end
popup.ItemFrame.link=nil;visible=true
hook(popup.which);Flush();assert(clicks==6,"missing item links must not enter the decor API")
popup.ItemFrame.link="item:123";visible=true
hook(popup.which);options.autoConfirmDecorPurchases=false;Flush()
assert(clicks==6,"disabling decor confirmation must cancel the pending action")
print("Merchant purchase, decor, and trade-timer confirmation tests passed")
