local _,core=...
local Gold={}
core.Gold=Gold
core:RegisterDatabaseRootKey("account","gold")
core:RegisterDatabaseRootKey("character","gold")
local account,character,currentGUID
local newCharacterStore
local enabled=false
local rosterVersion=0
local pendingTransfer
local moneyEvents=CreateFrame("Frame")
local Read=core.SafeCallValues
local MAX_GOLD=999999999
local function Amount(value)
  value=tonumber(value)
  if not value or value~=value or value<0 or value>MAX_GOLD then return nil end
  return math.floor(value)
end
function Gold:InitializeStore()
  if account then return end
  WhatevrOCDDB=WhatevrOCDDB or {}; WhatevrOCDCharDB=WhatevrOCDCharDB or {}
  newCharacterStore=type(WhatevrOCDCharDB.gold)~="table"
  account=type(WhatevrOCDDB.gold)=="table" and WhatevrOCDDB.gold or {}
  character=type(WhatevrOCDCharDB.gold)=="table" and WhatevrOCDCharDB.gold or {}
  WhatevrOCDDB.gold,WhatevrOCDCharDB.gold=account,character
  if type(account.enabled)~="boolean" then account.enabled=false end
  if type(account.withdraw)~="boolean" then account.withdraw=true end
  account.target=Amount(account.target) or 15000
  character.target=Amount(character.target)
  character.excluded=character.excluded==true
  character.exclusionMigrated=character.exclusionMigrated==true
  account.characters=type(account.characters)=="table" and account.characters or {}
  account.excludedCharacters=type(account.excludedCharacters)=="table" and account.excludedCharacters or {}
  for guid,entry in pairs(account.characters) do
    if type(guid)~="string" or type(entry)~="table" or type(entry.name)~="string" then account.characters[guid]=nil
    else account.characters[guid]={name=entry.name,realm=type(entry.realm)=="string" and entry.realm or "",class=type(entry.class)=="string" and entry.class or nil,target=Amount(entry.target)} end
  end
  for guid,value in pairs(account.excludedCharacters) do
    if type(guid)~="string" or value~=true then account.excludedCharacters[guid]=nil end
  end
  core:PruneDatabaseTable(account,{enabled=true,withdraw=true,target=true,characters=true,excludedCharacters=true})
  core:PruneDatabaseTable(character,{target=true,excluded=true,exclusionMigrated=true})
end
local function RegisterCurrentCharacter()
  currentGUID=currentGUID or Read(UnitGUID,"player")
  if type(currentGUID)~="string" then return end
  local previous=account.characters[currentGUID]
  if newCharacterStore and not previous then character.excluded=true end
  newCharacterStore=false
  local name=Read(UnitName,"player") or (previous and previous.name) or "Current character"
  local realm=Read(GetRealmName) or (previous and previous.realm) or ""
  local _,class=Read(UnitClass,"player")
  class=type(class)=="string" and class or (previous and previous.class)
  if not previous or previous.name~=name or previous.realm~=realm or previous.class~=class or previous.target~=character.target then
    account.characters[currentGUID]={name=name,realm=realm,class=class,target=character.target}
    rosterVersion=rosterVersion+1
  end
  -- Migrate the old per-character exclusion once. Later edits from another
  -- character must not be overwritten by this character's stale saved flag.
  if not character.exclusionMigrated then
    if character.excluded then account.excludedCharacters[currentGUID]=true; rosterVersion=rosterVersion+1 end
    character.exclusionMigrated=true
  end
  character.excluded=account.excludedCharacters[currentGUID]==true
end
function Gold:GetSettings()
  self:InitializeStore(); RegisterCurrentCharacter()
  return account,character
end
function Gold:GetCharacterVersion() self:GetSettings(); return rosterVersion end
function Gold:GetCharacters()
  self:GetSettings()
  local rows={}
  for guid,entry in pairs(account.characters) do
    if not entry.class then
      local _,class=Read(GetPlayerInfoByGUID,guid)
      if type(class)=="string" then entry.class=class; rosterVersion=rosterVersion+1 end
    end
    rows[#rows+1]={guid=guid,name=entry.name,realm=entry.realm,class=entry.class,target=entry.target or account.target,current=guid==currentGUID,excluded=account.excludedCharacters[guid]==true}
  end
  table.sort(rows,function(a,b)
    if a.current~=b.current then return a.current end
    if a.name~=b.name then return a.name<b.name end
    if a.realm~=b.realm then return a.realm<b.realm end
    return a.guid<b.guid
  end)
  return rows
end
function Gold:SetCharacterExcluded(guid,value)
  self:GetSettings()
  if type(guid)~="string" or not account.characters[guid] then return false end
  if (account.excludedCharacters[guid]==true)==(value==true) then return true end
  account.excludedCharacters[guid]=value==true or nil
  rosterVersion=rosterVersion+1
  if guid==currentGUID then character.excluded=value==true end
  if core.InventoryManager then core.InventoryManager:RefreshSelected() end
  return true
end
function Gold:SetSetting(key,value,scope)
  self:GetSettings()
  if key=="excluded" and scope=="character" and currentGUID then return self:SetCharacterExcluded(currentGUID,value) end
  local db=scope=="character" and character or account
  if key=="target" then
    if scope=="character" and value==nil then
      character.target=nil; RegisterCurrentCharacter()
      if core.InventoryManager then core.InventoryManager:RefreshSelected() end
      return true
    end
    value=Amount(value); if not value then return false end
  elseif not ((scope=="character" and key=="excluded") or (scope~="character" and (key=="enabled" or key=="withdraw"))) then return false
  else value=value==true end
  local changed=db[key]~=value
  db[key]=value
  if key=="target" and changed then
    if scope=="character" then RegisterCurrentCharacter() else rosterVersion=rosterVersion+1 end
  end
  if core.InventoryManager then core.InventoryManager:RefreshSelected() end
  return true
end
function Gold:GetPlan()
  self:GetSettings()
  local plan={target=character.target or account.target,amount=0}
  if not account.enabled then plan.reason="Automatic balancing is off"; return plan end
  if character.excluded then plan.reason="This character is excluded"; return plan end
  if not core.BankCoordinator:IsBankOpen() then plan.reason="Open an available Warband bank"; return plan end
  if InCombatLockdown and InCombatLockdown() then plan.reason="Unavailable in combat"; return plan end
  local bankType=Enum and Enum.BankType and Enum.BankType.Account
  plan.bankType=bankType
  if not bankType or not C_Bank or Read(C_Bank.CanUseBank,bankType)~=true
    or Read(C_Bank.DoesBankTypeSupportMoneyTransfer,bankType)~=true then plan.reason="Open an available Warband bank"; return plan end
  local lockRead,locked=core.SafeCall(C_Bank.FetchBankLockedReason,bankType)
  if not lockRead or locked~=nil then plan.reason="Warband bank is locked or unavailable"; return plan end
  local money=Read(GetMoney)
  if type(money)~="number" then plan.reason="Character gold is unavailable"; return plan end
  plan.money=money
  local difference=money-plan.target*10000
  if difference>0 then
    if Read(C_Bank.CanDepositMoney,bankType)~=true then plan.reason="Deposits unavailable"; return plan end
    plan.direction="deposit"; plan.amount=difference
  elseif difference<0 and account.withdraw then
    if Read(C_Bank.CanWithdrawMoney,bankType)~=true then plan.reason="Withdrawals unavailable"; return plan end
    local available=Read(C_Bank.FetchDepositedMoney,bankType)
    if type(available)~="number" then plan.reason="Warband balance is unavailable"; return plan end
    plan.direction="withdraw"; plan.amount=math.max(0,math.min(-difference,available))
    if plan.amount==0 then plan.reason="No Warband gold available" end
  else plan.reason=difference==0 and "At target" or "Withdrawals are off" end
  return plan
end

local function ConfirmTransfer()
  if not pendingTransfer then return end
  local money=Read(GetMoney)
  if type(money)~="number" then return end
  local expected=pendingTransfer.expected
  if pendingTransfer.direction=="deposit" and money<=expected
    or pendingTransfer.direction=="withdraw" and money>=expected then pendingTransfer=nil end
end
moneyEvents:SetScript("OnEvent",ConfirmTransfer)

function Gold:Balance()
  if not enabled then return false,"Gold balancing is disabled" end
  ConfirmTransfer()
  if pendingTransfer then return false,"Waiting for confirmation of the previous gold transfer." end
  local plan=self:GetPlan()
  if plan.amount<=0 then return false,plan.reason end
  local callback=plan.direction=="deposit" and C_Bank.DepositMoney or C_Bank.WithdrawMoney
  local request={direction=plan.direction,expected=plan.money+(plan.direction=="deposit" and -plan.amount or plan.amount)}
  -- Arm before calling: synchronous money updates must also acknowledge this request.
  pendingTransfer=request
  local succeeded,result=core.SafeCall(callback,plan.bankType,plan.amount)
  if not succeeded or result==false then
    if pendingTransfer==request then pendingTransfer=nil end
    return false,"Gold transfer unavailable"
  end
  ConfirmTransfer()
  local formatMoney=C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetMoneyString
  local text=Read(formatMoney,plan.amount) or (plan.amount.." copper")
  core:Print((plan.direction=="deposit" and "Requested deposit of " or "Requested withdrawal of ")..text.." (Warband gold target).","Gold")
  if core.InventoryManager then core.InventoryManager:RefreshSelected() end
  return true,plan
end
core.BankCoordinator:RegisterPhase("goldBalance",40,function(serial,done)
  if enabled and core.BankCoordinator:IsCycleActive(serial) then Gold:Balance() end
  done()
end)
function Gold:EnableIntegration()
  self:GetSettings(); enabled=true
  moneyEvents:RegisterEvent("PLAYER_MONEY"); ConfirmTransfer()
  core.BankCoordinator:SetPhaseEnabled("goldBalance",true)
end
function Gold:DisableIntegration()
  enabled=false; moneyEvents:UnregisterAllEvents()
  -- Keep an unconfirmed request across disable/enable; toggling must not permit a duplicate.
  core.BankCoordinator:SetPhaseEnabled("goldBalance",false)
end
