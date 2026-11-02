local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value,message) if not value then error(message,2) end end
local H=assert(loadfile("tests/helpers/InventoryHarness.lua"))()
local core,gold=H.core,H.core.Gold
local account,character=gold:GetSettings()
Check(not account.enabled and account.target==15000,"gold automation must begin with an explicit off switch and a 15,000 gold target")
Check(character.excluded,"new characters must start excluded from gold automation")
gold:SetSetting("excluded",false,"character")
gold:SetSetting("enabled",true)
Check(gold:GetPlan().amount==0 and H.mutations==0,"closed banks must never schedule monetary moves")
H:OpenBank(true)
local plan=gold:GetPlan()
Check(plan.direction=="deposit" and plan.amount==50000000 and H.mutations==0,"gold preview must calculate the excess without moving it")
Check(gold:Balance() and H.money==150000000,"gold balancing must deposit only the excess")
local before=H.mutations
core.BankCoordinator:StartCycle()
Check(H.mutations==before,"a bank cycle at target must not repeat a transfer")
H.money,H.warbandMoney=0,200000
Check(gold:GetPlan().amount==200000,"withdrawals must be capped at the available Warband balance")
gold:Balance()
Check(H.money==200000 and H.warbandMoney==0,"a capped withdrawal must preserve exact balances")
gold:SetSetting("target",10,"character")
Check(gold:GetPlan().target==10,"character target must override the account target")
gold:SetSetting("target",nil,"character")
Check(gold:GetPlan().target==15000,"clearing an override must restore the account target")
gold:SetSetting("excluded",true,"character")
before=H.mutations; gold:Balance()
Check(H.mutations==before and gold:GetPlan().reason:find("excluded",1,true),"excluded characters must never balance gold")
gold:SetSetting("excluded",false,"character")
local originalLock=C_Bank.FetchBankLockedReason
C_Bank.FetchBankLockedReason=function() error("protected bank state") end
Check(gold:GetPlan().amount==0,"unreadable bank locks must fail closed")
C_Bank.FetchBankLockedReason=originalLock
H.combat=true; Check(gold:GetPlan().amount==0,"combat must prevent gold transfers"); H.combat=false
Check(not gold:SetSetting("target",math.huge) and account.target==15000,"invalid monetary targets must not enter saved settings")
gold:SetSetting("withdraw",false); H.money=0; H.warbandMoney=5000000
Check(gold:GetPlan().amount==0,"withdrawal preference must be respected")
gold:SetSetting("withdraw",true)
H:Flush()
local withdrawAPI=C_Bank.WithdrawMoney
C_Bank.WithdrawMoney=function() H.mutations=H.mutations+1 end
before=H.mutations
Check(gold:Balance(),"an asynchronous gold request must be accepted")
Check(not gold:Balance() and H.mutations==before+1,"unchanged money must not issue duplicate in-flight transfers")
H:Flush()
C_Bank.WithdrawMoney=withdrawAPI

local repair=core.MerchantRepair
local cost,allowance,guildMoney,attempts=1000,5000,5000,{}
CanMerchantRepair=function() return true end
CanGuildBankRepair=function() return true end
GetGuildBankWithdrawMoney=function() return allowance end
GetGuildBankMoney=function() return guildMoney end
GetRepairAllCost=function() return cost,cost>0 end
RepairAllItems=function(guild) attempts[#attempts+1]=guild and "guild" or "personal"; cost=0 end
H.money=10000; H.messages={}
repair:StartVisit(); repair:StartVisit()
Check(#attempts==1 and attempts[1]=="guild" and #H.messages==0,"repair must run once per visit and wait for the combined sale summary")
repair:PublishSales("sold 2 junk stacks")
Check(#H.messages==1 and H.messages[1]:find("sold 2",1,true) and H.messages[1]:find("guild funds",1,true),"repair and confirmed junk sales must produce one combined summary")
repair:PublishSales("duplicate"); repair:EndVisit()
Check(#H.messages==1,"duplicate merchant callbacks must not repeat the summary")
cost,allowance=1000,10
repair:StartVisit(); repair:PublishSales(""); repair:EndVisit()
Check(attempts[#attempts]=="personal","insufficient guild allowance must fall back to personal gold")
cost,allowance,guildMoney=1000,-1,5000
repair:StartVisit(); repair:PublishSales(""); repair:EndVisit()
Check(attempts[#attempts]=="guild","unlimited guild allowance must be supported")
cost,allowance=1000,5000
RepairAllItems=function(guild)
  attempts[#attempts+1]=guild and "guild" or "personal"
  if guild then error("guild repair rejected") end
  cost=0
end
repair:StartVisit(); repair:PublishSales(""); repair:EndVisit()
Check(attempts[#attempts-1]=="guild" and attempts[#attempts]=="personal","a rejected guild repair must recover with personal funds")
cost,H.money,allowance=1000,0,0
before=#attempts
repair:StartVisit(); repair:PublishSales(""); repair:EndVisit()
Check(#attempts==before and H.messages[#H.messages]:find("insufficient",1,true),"insufficient personal gold must skip repair without an invalid API call")
core.AutoJunkLoot:SetSetting("autoSell",false)
cost,H.money,allowance=1000,10000,0
before=#H.messages
repair:StartVisit(); repair:EndVisit()
Check(#H.messages==before+1,"repair-only visits must report even when automatic selling is disabled")
cost,allowance=1000,5000
RepairAllItems=function() attempts[#attempts+1]="pending" end
repair:StartVisit(); before=#attempts; repair:EndVisit(); H:Flush()
Check(#attempts==before,"closing the merchant must cancel pending repair verification and fallback work")
print("Whatevr gold and merchant repair tests passed")
