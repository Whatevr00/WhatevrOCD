local _,core=...
local Repair={}
core.MerchantRepair=Repair
local visit
local Read=core.SafeCallValues
local function Money(value)
  return Read(C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetMoneyString,value) or (value.." copper")
end
local function Publish()
  if not visit or visit.reported or not visit.resolved or not visit.salesReady then return end
  visit.reported=true
  local parts={}
  if visit.sales and visit.sales~="" then parts[#parts+1]=visit.sales:gsub("%.$","") end
  if visit.message then parts[#parts+1]=visit.message end
  if #parts>0 and core.AutoJunkLoot:GetSetting("showSummary") then core:Print(table.concat(parts,"; ")..".","Merchant") end
end
function Repair:PublishSales(text)
  if not visit then return false end
  visit.sales=text; visit.salesReady=true; Publish(); return true
end
function Repair:EndVisit()
  if visit then visit.salesReady=true; Publish() end
  core:CancelDeferredOwner("merchantRepair"); visit=nil
end
function Repair:StartVisit()
  if visit then return end -- Repeated MERCHANT_SHOW is still the same visit.
  local session={salesReady=not core.AutoJunkLoot:GetSetting("autoSell"),resolved=true}
  visit=session
  if not core.AutoJunkLoot:GetSetting("autoRepair") or (InCombatLockdown and InCombatLockdown())
    or Read(CanMerchantRepair)~=true then Publish(); return end
  local cost,needed=Read(GetRepairAllCost)
  if type(cost)~="number" or cost<=0 or needed==false then Publish(); return end
  local personal=Read(GetMoney)
  local allowance,balance=Read(GetGuildBankWithdrawMoney),Read(GetGuildBankMoney)
  local guild=core.AutoJunkLoot:GetSetting("repairGuildFunds") and Read(CanGuildBankRepair)==true
    and type(allowance)=="number" and (allowance==-1 or allowance>=cost) and type(balance)=="number" and balance>=cost
  local attemptedPersonal=false
  local function Complete(message)
    if visit~=session then return end
    session.resolved=true; session.message=message; Publish()
  end
  local Attempt
  Attempt=function(useGuild)
    if not useGuild then
      personal=Read(GetMoney)
      if type(personal)~="number" or personal<cost then Complete("repair skipped: insufficient personal funds"); return end
      attemptedPersonal=true
    end
    local ok,result=core.SafeCall(RepairAllItems,useGuild==true)
    if not ok or result==false then
      if useGuild and not attemptedPersonal then Attempt(false) else Complete("repair unavailable") end
      return
    end
    local tries=0
    local function Verify()
      if visit~=session then return end
      local remaining=Read(GetRepairAllCost)
      if type(remaining)=="number" and remaining==0 then
        Complete("repaired for "..Money(cost)..(useGuild and " using guild funds" or " using personal funds"))
        return
      end
      tries=tries+1
      if tries<3 then core:Defer("merchantRepair.verify",0.1,Verify,"merchantRepair")
      elseif useGuild and not attemptedPersonal then Attempt(false)
      else Complete("repair could not be confirmed") end
    end
    Verify()
  end
  session.resolved=false
  Attempt(guild)
end
