local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value, message)
  if not value then error(message, 2) end
end
wipe = function(t) for key in pairs(t) do t[key] = nil end end
IsResting = function() return false end
GetProfessions = function() end
UIParent = {}
STANDARD_TEXT_FONT = "test.ttf"
CreateFont = function() return {SetFont=function() end} end
local frames = {}
CreateFrame = function()
  local frame = {events={}, scripts={}}
  function frame:RegisterEvent(event) self.events[event] = true end
  function frame:UnregisterAllEvents() wipe(self.events) end
  function frame:SetScript(event, callback) self.scripts[event] = callback end
  function frame:SetSize() end
  function frame:EnableMouse() end
  function frame:Hide() end
  frames[#frames + 1] = frame
  return frame
end
local quantities, reads = {[101]=1, [102]=2, [103]=3}, {}
C_CurrencyInfo = {GetCurrencyInfo=function(id)
  reads[id] = (reads[id] or 0) + 1
  return {quantity=quantities[id], name="Currency " .. id, iconFileID=id}
end}
local entries = {
  {type="currency", id=101}, {type="currency", id=102}, {type="currency", id=103},
  {type="item", id=104},
}
GetItemCount, GetItemInfo, GetItemIcon = nil, nil, nil
local itemCount = 7
C_Item = {
  GetItemInfo=function() return "Tracked item" end,
  GetItemIconByID=function() return 104 end,
  GetItemCount=function(id, includeBank)
    Check(id == 104 and includeBank == true, "item counts must preserve bank inclusion")
    return itemCount
  end,
}
local core = {CurrencyData={{name="Test", entries=entries}}, deferred={}}
function core:RegisterDatabaseRootKey() end
function core:RegisterModule(_, module) self.module = module end
function core:PruneDatabaseTable(t, keys) for key in pairs(t) do if not keys[key] then t[key] = nil end end end
function core:RegisterInventoryBatchListener() return true end
function core:UnregisterInventoryBatchListener() return true end
function core:Defer(key, _, callback) self.deferred[key] = callback end
function core:CancelDeferredOwner() wipe(self.deferred) end
function core:RunProtected(_, _, callback)
  local ok, message = pcall(callback)
  Check(ok, message)
  return ok
end
core.SafeCall = function(callback, ...)
  if type(callback) ~= "function" then return false end
  return pcall(callback, ...)
end
function core.SafeCallValues(callback, ...)
  local succeeded, a, b, c, d, e, f, g, h = core.SafeCall(callback, ...)
  if succeeded then return a, b, c, d, e, f, g, h end
end
function core.SafeFieldValue(object, field)
  local succeeded, result = core.SafeField(object, field)
  if succeeded then return result end
end
core.SafeField = function(object, key)
  if type(object) ~= "table" then return false end
  return true, object[key]
end
core.SafeMethod = function(object, method, ...)
  if type(object) ~= "table" or type(object[method]) ~= "function" then return false end
  return pcall(object[method], object, ...)
end
assert(loadfile("WhatevrCurrency.lua"))("WhatevrOCD", core)
core.module:OnEnable()
Check(core.deferred["currency.refresh"], "enable after login must queue a full refresh without waiting for a world event")
local eventFrame = frames[2]
local function Event(event, ...)
  Check(eventFrame.events[event], "test event must be registered")
  eventFrame.scripts.OnEvent(eventFrame, event, ...)
end
local function Flush()
  local callback = core.deferred["currency.refresh"]
  Check(callback, "refresh must be queued")
  core.deferred["currency.refresh"] = nil
  callback()
end
local function CheckAll()
  for _, entry in ipairs(entries) do
    if entry.type == "currency" then
      Check(entry.state.quantity == quantities[entry.id], "missed update for currency " .. entry.id)
    end
  end
end
-- Initial full load establishes the cache.
Event("PLAYER_ENTERING_WORLD")
local flushUpdates = core.deferred["currency.refresh"]
Flush()
CheckAll()
Check(entries[4].state.name == "Tracked item" and entries[4].state.icon == 104,
  "item metadata must use C_Item without deprecated globals")
-- Exercise the quantity refresh independently of the resting-only UI renderer.
local refreshItems
for index = 1, 40 do
  local name, value = debug.getupvalue(flushUpdates, index)
  if not name then break end
  if name == "RefreshItems" then refreshItems = value; break end
end
Check(type(refreshItems) == "function", "the item refresh must be available")
refreshItems(104)
Check(entries[4].state.quantity == 7, "12.1.5 item counts must load without GetItemCount")
itemCount = 9
refreshItems(104)
Check(entries[4].state.quantity == 9, "tracked item counts must continue to refresh")
wipe(reads)
quantities[101] = 10
Event("CURRENCY_DISPLAY_UPDATE", 101)
Flush()
CheckAll()
Check(reads[101] == 1 and not reads[102] and not reads[103], "single-ID updates should remain targeted")

-- Different IDs in one batch must refresh each requested currency once.
wipe(reads)
quantities[101], quantities[102] = 11, 22
Event("CURRENCY_DISPLAY_UPDATE", 101)
Event("CURRENCY_DISPLAY_UPDATE", 102)
Event("CURRENCY_DISPLAY_UPDATE", 101)
Flush()
CheckAll()
Check(reads[101] == 1 and reads[102] == 1 and not reads[103],
  "an event burst must refresh only its distinct tracked currencies")
wipe(reads)
Event("CURRENCY_DISPLAY_UPDATE", 999)
Check(not core.deferred["currency.refresh"] and not next(reads),
  "untracked currency events must not schedule a full tracker scan")

-- A general or full update must override an already queued targeted update,
-- regardless of whether the broad event arrives before or after the ID.
for _, broadEvent in ipairs({"CURRENCY_DISPLAY_UPDATE", "PLAYER_ENTERING_WORLD"}) do
  for _, targetedFirst in ipairs({true, false}) do
    for id in pairs(quantities) do quantities[id] = quantities[id] + 1 end
    if targetedFirst then Event("CURRENCY_DISPLAY_UPDATE", 101) end
    Event(broadEvent)
    if not targetedFirst then Event("CURRENCY_DISPLAY_UPDATE", 101) end
    Flush()
    CheckAll()
  end
end
core.module:OnDisable()
Check(not next(core.deferred) and not next(eventFrame.events), "disable must cancel pending currency work")
quantities[101] = 500
core.module:OnEnable()
Flush()
Check(entries[1].state.quantity == 500, "re-enable must refresh values changed while disabled")
core.module:OnDisable()
print("Currency update regression tests passed")
