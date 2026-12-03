local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value,message) if not value then error(message,2) end end
local H=assert(loadfile("tests/helpers/InventoryHarness.lua"))()
local core,manager,gold=H.core,H.core.InventoryManager,H.core.Gold
local function Event(name)
  for _,frame in ipairs(H.frames) do if frame.events[name] then frame:Fire("OnEvent",name) end end
end
local function Scroll(root)
  if root.view then return root end
  for _,child in ipairs(root.children) do local found=Scroll(child); if found then return found end end
end
-- A timer, reopening the bank, or toggling integration cannot confirm a transfer.
gold:SetSetting("excluded",false,"character"); gold:SetSetting("enabled",true)
local requests=0
C_Bank.DepositMoney=function() requests=requests+1 end
H:OpenBank(true); core.BankCoordinator:StartCycle(); H:Flush(H.now+2)
H:OpenBank(false); H:OpenBank(true); core.BankCoordinator:StartCycle()
Check(requests==1,"an unconfirmed deposit must remain blocked beyond the old cooldown")
gold:DisableIntegration(); gold:EnableIntegration(); core.BankCoordinator:StartCycle()
Check(requests==1,"disable/enable must preserve an unconfirmed transfer guard")
H.money=200000001; Event("PLAYER_MONEY"); core.BankCoordinator:StartCycle()
Check(requests==1,"an unrelated small balance change must not acknowledge a large transfer")
H.money=150000000; Event("PLAYER_MONEY")
local _, reason = gold:Balance()
Check(reason and reason:find("Waiting for confirmation",1,true) and requests==1,
  "a character balance alone must not acknowledge the deposit")
H.warbandMoney=H.warbandMoney+50000000; Event("ACCOUNT_MONEY")
Check(requests==1,"confirmation must not automatically request another transfer")
H.money=160000000; core.BankCoordinator:StartCycle()
Check(requests==2,"confirmed deposits must allow a later legitimate bank cycle")
H.money=150000000; H.warbandMoney=H.warbandMoney+10000000; Event("PLAYER_MONEY"); H.money=170000000
C_Bank.DepositMoney=nil
local beforeUnavailable = H.mutations
Check(not gold:Balance() and H.mutations==beforeUnavailable,"an unavailable deposit API must never call withdrawal")
C_Bank.DepositMoney=function() requests=requests+1; return false end
Check(not gold:Balance(),"an explicitly failed request must return failure")
C_Bank.DepositMoney=function(_,amount)
  requests=requests+1
  H.warbandMoney=H.warbandMoney+amount; Event("ACCOUNT_MONEY")
  H.money=H.money-amount; Event("PLAYER_MONEY")
end
Check(gold:Balance() and requests==4,"an explicit failure must release the guard; synchronous confirmation must work")
H.money=0
local withdrawals=0
C_Bank.WithdrawMoney=function() withdrawals=withdrawals+1 end
Check(gold:Balance(),"withdrawal test must issue its first request")
H:Flush(H.now+2); Check(not gold:Balance() and withdrawals==1,"unconfirmed withdrawals must also remain blocked")
H.money=1; Event("PLAYER_MONEY")
Check(not gold:Balance(),"small unrelated income must not acknowledge the withdrawal")
H.warbandMoney=H.warbandMoney-150000000; Event("ACCOUNT_MONEY")
Check(not gold:Balance() and withdrawals==1,"a Warband balance alone must not acknowledge the withdrawal")
local readBankMoney = C_Bank.FetchDepositedMoney
C_Bank.FetchDepositedMoney = function() error("balance unavailable") end
H.money=150000000; Event("PLAYER_MONEY")
local _, unreadableReason = gold:Balance()
Check(unreadableReason and unreadableReason:find("Waiting for confirmation",1,true) and withdrawals==1,
  "an unavailable Warband balance must keep the guard armed")
C_Bank.FetchDepositedMoney = readBankMoney
Event("ACCOUNT_MONEY")
H.money=140000000; Check(gold:Balance() and withdrawals==2,"confirmed withdrawals must permit later balancing")
-- Focused edits survive refreshes without replacing their live widget.
core.Restocking:AddRule(100,5,"warband"); manager:Show("restocking")
local page=WhatevrOCD_InventoryManager.pages.restocking
local list=Scroll(page); local target=list.rows[1].target
target:SetFocus(); target:SetText("9")
manager:RefreshSelectedNow(); Event("BAG_UPDATE_DELAYED"); H:Flush(H.now+0.1)
Check(list.rows[1].target==target and target:GetText()=="9" and target:HasFocus(),"bag refresh must preserve the live target draft and focus")
Check(core.Restocking:GetRules()[100].target==5,"refreshing must not commit the draft")
target:Fire("OnEnterPressed"); H:Flush(H.now+0.1)
Check(core.Restocking:GetRules()[100].target==9 and list.rows[1].target:GetText()=="9","Enter must save the preserved draft and release deferred refreshes")
target=list.rows[1].target; target:SetFocus(); target:SetText("20")
core.Restocking:SetTarget(100,7); H:Flush(H.now+0.1)
Check(target:GetText()=="20","background changes must not overwrite an active draft")
target:Fire("OnEscapePressed"); H:Flush(H.now+0.1)
Check(core.Restocking:GetRules()[100].target==7 and list.rows[1].target:GetText()=="7","Escape must discard the draft without overwriting a newer saved value")
target=list.rows[1].target; target:SetText("11"); manager:RefreshSelectedNow()
Check(list.rows[1].target:GetText()=="11","draft state must be keyed by item even when a row is rebound")
list.rows[1].target:Fire("OnEscapePressed"); H:Flush(H.now+0.1)
-- Metadata-only refreshes must not rescan bags or rebuild an unchanged provider.
core.AuctionMail:AddItem(500); manager:Show("auctionmail")
local mailPage=WhatevrOCD_InventoryManager.pages.auctionmail
local mailList=Scroll(mailPage); local previous=mailList.entries
local reads=0; local readInfo=C_Container.GetContainerItemInfo
C_Container.GetContainerItemInfo=function(...) reads=reads+1; return readInfo(...) end
for i=1,3 do manager:RefreshSelectedNow() end
Check(reads==0 and mailList.entries==previous,"unchanged UI refreshes must reuse counts and list data")
local display=manager:GetItemDisplay(500); display.name="Renamed item"
manager:RefreshSelectedNow()
Check(reads==0 and mailList.entries~=previous,"metadata refresh must update rows without reading container slots")
H.bags[0]={[1]={itemID=500,stackCount=4}}
Event("BAG_UPDATE_DELAYED"); H:Flush(H.now+0.1)
Check(reads==4 and mailList.rows[1].count:GetText()=="4","inventory change must rebuild counts once and refresh the row")
previous=mailList.entries; reads=0; manager:RefreshSelectedNow()
Check(reads==0 and mailList.entries==previous,"the rebuilt snapshot must be reused until the next inventory change")
core.AuctionMail:AddItem(600); H:Flush(H.now+0.1)
Check(reads==4,"adding an item must invalidate the filtered count snapshot")
local last=mailList.rows[#mailList.rows]; last.keep:SetChecked(true); last.keep:Fire("OnClick"); H:Flush(H.now+0.1)
Check(reads==4,"Keep here sorting must reuse existing counts")
-- The approved dimensions now come from a common layout, rather than per-tab copies.
local holder=CreateFrame("Frame",nil,UIParent)
local _,note=manager:CreatePageHeading(holder,"Test","Description")
local entry=manager:CreateEntryRow(holder,note)
local input,add=manager:CreateItemEntry(holder,entry)
local heading=manager:CreateListInset(holder,entry)
Check(note.point[5]==-28 and entry.point[5]==-23 and heading.point[5]==-12,"shared layout must preserve approved header and list spacing")
Check(input:GetWidth()==150 and add:GetWidth()==90,"shared layout must preserve compact item controls")
-- Temporary refresh failures recover; persistent failures have a fixed retry limit.
manager:SelectTab("auctionmail")
local refresh=mailPage.Refresh
local attempts=0; local errors=0
local originalErrorHandler=geterrorhandler
geterrorhandler=function() return function() errors=errors+1 end end
mailPage.Refresh=function(self)
  attempts=attempts+1
  if attempts==1 then error("temporary refresh failure") end
  return refresh(self)
end
Check(manager:RefreshSelectedNow()==false,"temporary fault must be reported")
for i=1,5 do manager:RefreshSelected() end
H:Flush(H.now+0.2)
Check(attempts==1,"ordinary events must not bypass the recovery delay")
H:Flush(H.now+0.4)
Check(attempts==2,"a temporary refresh failure must retry automatically")
manager:RefreshSelectedNow()
Check(attempts==3,"successful recovery must restore normal refreshes")
attempts=0
mailPage.Refresh=function() attempts=attempts+1; error("persistent refresh failure") end
manager:RefreshSelectedNow(); H:Flush(H.now+4)
Check(attempts==3,"persistent failures must stop after two retries")
manager:RefreshSelected(); H:Flush(H.now+2)
Check(attempts==3,"event spam must not restart exhausted retries")
mailPage.Refresh=refresh
manager:SelectTab("auctionmail")
Check(manager:RefreshSelectedNow(),"reopening a page must reset the exhausted recovery state")
attempts=0
mailPage.Refresh=function() attempts=attempts+1; error("hidden refresh failure") end
manager:RefreshSelectedNow(); manager:SelectTab("junk"); H:Flush(H.now+2)
Check(attempts==1,"recovery must not refresh a hidden tab")
mailPage.Refresh=refresh
manager:SelectTab("auctionmail")
mailPage.Refresh=function() attempts=attempts+1; error("disabled refresh failure") end
manager:RefreshSelectedNow(); core.modules.inventoryAutomation:OnDisable(); H:Flush(H.now+2)
Check(attempts==2,"disabling integration must cancel scheduled recovery")
mailPage.Refresh=refresh
geterrorhandler=originalErrorHandler

print("Whatevr inventory review regression tests passed")
