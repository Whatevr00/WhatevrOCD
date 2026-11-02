local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end
issecretvalue = function(value) return type(value)=="table" and value.secret==true end

-- Auto Bank Deposit must skip an unreadable bag without aborting the phase.
local phase, transfers, finished = nil, 0, false
Enum = { BankType={ Character=1, Account=2 }, BagIndex={ ReagentBag=5 } }
NUM_BAG_SLOTS = 4
C_Container = {
  GetContainerNumSlots=function(bag) if bag == 0 then error("protected bag") end return bag == 1 and 1 or 0 end,
  GetContainerItemInfo=function(bag, slot) return bag == 1 and slot == 1 and { itemID=100, stackCount=2 } or nil end,
}
C_Bank = {
  CanViewBank=function() return true end,
  CanUseBank=function() return true end,
  FetchBankLockedReason=function() return nil end,
  IsItemAllowedInBankType=function() return true end,
}
C_Item = { CanBeRefunded=function() return false end }
ItemLocation = {
  CreateFromBagAndSlot=function(_, bag, slot)
    return { bag=bag, slot=slot, IsValid=function() return true end }
  end,
}
local bank = {
  IsDestinationEnabled=function(_, destination) return destination == "personal" end,
  GetItemSet=function(_, destination) return destination == "personal" and { [100]=true } or {} end,
  InitializeStore=function() end,
}
local coordinator = {
  RegisterPhase=function(_, _, _, callback) phase = callback end,
  IsCycleActive=function() return true end,
  ExecuteTransfer=function(_, _, callback) transfers = transfers + 1; callback(true) end,
  SetPhaseEnabled=function() end,
  CancelCycle=function() error("cycle should not be cancelled") end,
}
local bankCore = { AutoBankDeposit=bank, BankCoordinator=coordinator }
bankCore.SafeCall = function(callback, ...) if type(callback)~="function" then return false end return pcall(callback,...) end
bankCore.SafeField = function(value,key)
  if type(value)~="table" or issecretvalue(value) then return false end
  local succeeded, field=pcall(function() return value[key] end)
  return succeeded and not issecretvalue(field), field
end
function bankCore:Defer(_, _, callback) callback() end
function bankCore:Print() end
assert(loadfile("WhatevrAutoBankDeposit.lua"))("WhatevrOCD", bankCore)
bank:EnableIntegration()
phase(7, function() finished = true end)
Check(finished and transfers == 1, "an unreadable bag must not abort valid deposits from other bags")
C_Bank.FetchBankLockedReason = function() error("protected bank state") end
transfers, finished = 0, false
phase(8, function() finished = true end)
Check(finished and transfers == 0, "an unreadable bank state must never be treated as an available destination")
C_Bank.FetchBankLockedReason = function() return nil end
C_Container.GetContainerItemInfo = function(bag, slot)
  return bag == 1 and slot == 1 and { itemID={ secret=true }, stackCount=2 } or nil
end
transfers, finished = 0, false
phase(9, function() finished = true end)
Check(finished and transfers == 0, "a secret item field must be skipped instead of entering a transfer queue")

-- Friend Notes must cancel deferred work and stop runtime callbacks when disabled.
local registeredModule, setting, deferred, cancelled
WhatevrOCDDB = { friendNotes={ enabled=true } }
FRIENDS_BUTTON_TYPE_WOW, FRIENDS_BUTTON_TYPE_BNET = 1, 2
local frame = { events={}, scripts={} }
function frame:RegisterEvent(event) self.events[event] = true end
function frame:UnregisterAllEvents() for event in pairs(self.events) do self.events[event] = nil end end
function frame:SetScript(event, callback) self.scripts[event] = callback end
CreateFrame = function() return frame end
FriendsFrame = { shown=true, scripts={} }
function FriendsFrame:IsShown() return self.shown end
function FriendsFrame:HookScript(event, callback) self.scripts[event] = callback end
hooksecurefunc = function() end
local friendCore = {}
function friendCore:RegisterDatabaseRootKey() end
function friendCore:PruneDatabaseTable() end
function friendCore:RegisterGeneralSetting(definition) setting = definition end
function friendCore:RegisterModule(_, module) registeredModule = module end
function friendCore.SafeMethodResults(object, method)
  local results = { friendCore.SafeMethod(object, method) }
  local succeeded = table.remove(results, 1)
  results.n = #results
  return succeeded, results
end
function friendCore.SafeMethod(object, method, ...)
  if type(object) ~= "table" or type(object[method]) ~= "function" then return false end
  return pcall(object[method], object, ...)
end
function friendCore:RunProtected(_, _, callback) return pcall(callback) end
function friendCore:Defer(_, _, callback) deferred = callback; return true end
function friendCore:CancelDeferredOwner(owner) cancelled = owner; deferred = nil end
local starShown
local star = {
  GetObjectType=function() return "Texture" end,
  GetAtlas=function() return "friends-favorite" end,
  SetShown=function(_, shown) starShown = shown end,
  ClearAllPoints=function() end,
  SetPoint=function() end,
  SetDrawLayer=function() end,
}
local friendRegions = {}
for index = 1, 11 do friendRegions[index] = { GetObjectType=function() return "FontString" end } end
friendRegions[12] = star
local friendRow = {
  buttonType=1, id=1,
  Name={ SetText=function() end },
  IsShown=function() return true end,
  GetRegions=function() return unpack(friendRegions) end,
}
FriendsListFrame = {
  scripts=FriendsFrame.scripts,
  HookScript=FriendsFrame.HookScript,
  IsShown=function() return true end,
  ScrollBox={ ForEachFrame=function(_, callback) callback(friendRow) end },
}
C_FriendList = { GetFriendInfoByIndex=function() return { name="Friend", isFavorite=true } end }
assert(loadfile("WhatevrFriendNotes.lua"))("WhatevrOCD", friendCore)
registeredModule:OnEnable()
FriendsFrame.scripts.OnShow()
Check(type(deferred) == "function", "visible Friend Notes refreshes must use the managed scheduler")
deferred()
Check(starShown == true, "Friend Notes must find favorite textures beyond the eighth region")
registeredModule:OnDisable()
Check(cancelled == "friendNotes" and deferred == nil and next(frame.events) == nil,
  "disabling Friend Notes must cancel refreshes and unregister events")
Check(setting.get() == true, "the emergency module switch must preserve the feature preference")

print("Whatevr refinement safety tests passed")
