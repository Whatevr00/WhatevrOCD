local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value, message) if not value then error(message, 2) end end
SlashCmdList = {}
wipe = function(t) for key in pairs(t) do t[key] = nil end end
CreateFrame = function() return {RegisterEvent=function() end, SetScript=function() end} end
local now, timers = 0, {}
C_Timer = {After=function(delay, callback) timers[#timers + 1] = {at=now+delay, callback=callback} end}
local core = {}
assert(loadfile("WhatevrOCD.lua"))("WhatevrOCD", core)
local summaries, requests = {}, {}
function core:Print(message) summaries[#summaries + 1] = message end
local merchantOpen, immediate = true, false
MerchantFrame = {IsShown=function() return merchantOpen end}
local items = {}
C_Container = {
  GetContainerNumSlots=function(bag) return bag == 0 and 400 or 0 end,
  GetContainerItemInfo=function(bag, slot) return bag == 0 and items[slot] or nil end,
  UseContainerItem=function(_, slot)
    requests[#requests + 1] = slot
    if immediate then items[slot] = nil end
  end,
}
local junk = {enabled=true, GetSetting=function() return true end, Rules={
  Classify=function() return "sell", "manual" end,
  GetVendorPrice=function() return 10 end,
  InvalidateEquipmentSets=function() end,
}}
core.AutoJunkLoot = junk
assert(loadfile("WhatevrAutoJunkLoot_seller.lua"))("WhatevrOCD", core)
local seller = junk.Seller
local function RunUntil(target)
  local iterations = 0
  while true do
    local nextIndex, at
    for index, timer in ipairs(timers) do
      if timer.at <= target and (not at or timer.at < at) then nextIndex, at = index, timer.at end
    end
    if not nextIndex then break end
    iterations = iterations + 1
    Check(iterations < 2000, "sale processing must terminate")
    local timer = table.remove(timers, nextIndex)
    now = timer.at
    local before = #requests
    timer.callback()
    Check(#requests - before <= 1, "confirmed sales must yield before starting the next sale")
  end
  now = target
end
local function Item(id, locked) return {itemID=id, stackCount=1, isLocked=locked} end
items[1], items[2] = Item(100), Item(200)
seller:ScheduleStart()
RunUntil(0.35)
Check(requests[1] == 1 and core:IsInventoryBatchActive(), "merchant sale must begin an inventory batch")
RunUntil(1.4)
items[1] = nil
seller:CheckPending()
RunUntil(1.4)
Check(requests[2] == 2, "a confirmed sale must advance to the next stack")
RunUntil(1.61)
Check(seller:IsActive(), "the second sale must not inherit the first sale's earlier timeout")
RunUntil(2.5)
items[2] = nil
seller:CheckPending()
RunUntil(2.5)
Check(not seller:IsActive() and not core:IsInventoryBatchActive(), "finished sales must release the inventory batch")
Check(summaries[#summaries]:find("sold 2 junk stacks", 1, true), "confirmed sales must be counted exactly once")

-- Unlocking an item also starts a fresh full sale-confirmation interval.
items[1] = Item(300, true)
seller:ScheduleStart()
RunUntil(2.85)
RunUntil(3.3)
items[1].isLocked = false
seller:CheckPending()
RunUntil(3.3)
RunUntil(3.61)
Check(seller:IsActive(), "an unlocked sale must not inherit the lock-wait timeout")
seller:Cancel()
Check(not core:IsInventoryBatchActive(), "cancelling a sale must release its inventory batch")

-- Immediately acknowledged sales cannot recurse through an entire bag.
wipe(items); wipe(requests); wipe(summaries)
immediate = true
for slot=1,400 do items[slot] = Item(1000+slot) end
seller:ScheduleStart()
RunUntil(10)
Check(#requests == 400 and not seller:IsActive() and not core:IsInventoryBatchActive(),
  "a full bag of synchronous sales must finish without recursive stack growth")
Check(summaries[1]:find("sold 400 junk stacks", 1, true), "bulk sale summary must retain exact totals")

items[1], items[2] = Item(500), Item(600)
immediate = false
seller:ScheduleStart()
RunUntil(10.35)
items[1] = nil
seller:CheckPending()
local beforeCancel = #requests
seller:Cancel()
RunUntil(20)
Check(#requests == beforeCancel and not seller:IsActive(), "cancelling must discard queued next-sale work")

wipe(items); wipe(summaries)
items[1] = Item(700)
seller:ScheduleStart()
RunUntil(now + 0.35)
items[1].stackCount = 2
seller:CheckPending()
Check(seller:IsActive() and #summaries == 0, "a growing stack cannot acknowledge a sale")
RunUntil(now + 1.25)
Check(summaries[1] and summaries[1]:find("1 failed or unresolved", 1, true)
  and not summaries[1]:find("sold", 1, true), "a growing stack must use the existing unresolved summary")

wipe(summaries)
items[1].stackCount = 4
seller:ScheduleStart()
RunUntil(now + 0.35)
items[1].stackCount = 3
seller:CheckPending()
RunUntil(now)
Check(summaries[1] and summaries[1]:find("sold 1 junk stack for 10 copper", 1, true),
  "a partial decrease must credit only the observed quantity")
print("WhatevrJunkSellerLifecycle tests passed")
