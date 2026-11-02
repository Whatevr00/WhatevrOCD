local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

local core = { CharacterSheet={} }
function core.SafeCall(callback, ...) if type(callback)~="function" then return false end return pcall(callback, ...) end
function core.SafeCallValues(callback, ...)
  local succeeded, a, b, c, d, e, f, g, h = core.SafeCall(callback, ...)
  if succeeded then return a, b, c, d, e, f, g, h end
end
function core.SafeFieldValue(object, field)
  local succeeded, result = core.SafeField(object, field)
  if succeeded then return result end
end
function core.SafeField(value,key) if type(value)~="table" then return false end return pcall(function() return value[key] end) end
function core:RegisterDatabaseRootKey() end
function core:RunProtected(_, _, callback) return pcall(callback) end

local tooltipDataCalls = 0
C_TooltipInfo = {
  GetHyperlink=function()
    tooltipDataCalls = tooltipDataCalls + 1
    error("snapshot generation must not request tooltip data")
  end,
}

local model
local nestedSnapshot
C_Item = {
  GetItemIDForItemInfo=function() return 123 end,
  GetDetailedItemLevelInfo=function() return 650 end,
  GetItemUpgradeInfo=function(itemLink)
    nestedSnapshot = model and model:GetSnapshot(itemLink) or nil
    return {
      currentLevel=4, maxLevel=8, maxItemLevel=700,
      trackString="Hero", trackStringID=5,
    }
  end,
}

assert(loadfile("WhatevrCharSheet_model.lua"))("WhatevrOCD", core)
model = core.CharacterSheet.Model
local itemLink = "|Hitem:123::::::::80::::1:1:1::::::|h[Test Item]|h"
Check(model:GetCachedSnapshot(itemLink) == nil, "cache-only lookup must not build a snapshot")
local snapshot = model:GetSnapshot(itemLink)
Check(snapshot and snapshot.itemLevel == 650 and snapshot.maxItemLevel == 700,
  "normal inventory work must still build upgrade snapshots")
Check(nestedSnapshot == nil, "recursive snapshot requests must stop at the re-entrancy guard")
Check(tooltipDataCalls == 0, "snapshot generation must never request nested tooltip data")
Check(model:GetCachedSnapshot(itemLink) == snapshot, "tooltip lookup must reuse the existing snapshot")
Check(not model:InvalidatePendingItemID(123), "item-data events must not invalidate a completed snapshot")
Check(model:GetCachedSnapshot(itemLink) == snapshot, "completed snapshots must survive item-data notifications")

local retiredLink = "|Hitem:321|h[Retired Season Item]|h"
C_Item.GetItemIDForItemInfo = function(link) return link == retiredLink and 321 or 123 end
C_Item.GetDetailedItemLevelInfo = function(link) return link == retiredLink and 246 or 650 end
C_Item.GetItemUpgradeInfo = function(link)
  if link == retiredLink then
    return { currentLevel=0, maxLevel=0, maxItemLevel=246, trackString="Champion", trackStringID=4 }
  end
  return { currentLevel=4, maxLevel=8, maxItemLevel=700, trackString="Hero", trackStringID=5 }
end
local retiredSnapshot = model:GetSnapshot(retiredLink)
Check(retiredSnapshot and retiredSnapshot.itemLevel == 246 and not retiredSnapshot.hasVisibleUpgrade
    and retiredSnapshot.trackKey == nil and retiredSnapshot.rankText == nil,
  "retired-season zero-rank data must show item level without a track icon or rank text")

local pendingLink = "|Hitem:456|h[Pending Item]|h"
C_Item.GetItemIDForItemInfo = function(link)
  if link == pendingLink then return 456 end
  return 123
end
C_Item.GetDetailedItemLevelInfo = function(link)
  if link == pendingLink then return nil end
  return 650
end
C_Item.GetItemUpgradeInfo = function(link)
  if link == pendingLink then return nil end
  return { currentLevel=4, maxLevel=8, maxItemLevel=700, trackString="Hero", trackStringID=5 }
end
local pendingSnapshot = model:GetSnapshot(pendingLink)
Check(pendingSnapshot and pendingSnapshot.pending, "missing item data must create a pending snapshot")
Check(model:InvalidatePendingItemID(456), "a successful item-data event must invalidate a pending snapshot")
Check(model:GetCachedSnapshot(pendingLink) == nil, "pending snapshot must be rebuilt after item data arrives")

local protectedLink = "|Hitem:789|h[Protected Item]|h"
C_Item.GetDetailedItemLevelInfo = function(link)
  if link == protectedLink then error("protected item level") end
  return 650
end
local protectedSnapshot
Check(pcall(function() protectedSnapshot = model:GetSnapshot(protectedLink) end),
  "a protected item-level read must not escape the Character Sheet model")
Check(protectedSnapshot and protectedSnapshot.pending, "a protected item must produce a pending snapshot")

Enum = { TooltipDataLineType={ ItemLevel=1, ItemUpgradeLevel=2 } }
local callbacks = {}
TooltipDataProcessor = {
  AddLinePreCall=function(lineType, callback) callbacks[lineType] = callback end,
}
local displayedLink = itemLink
TooltipUtil = { GetDisplayedItem=function() return nil, displayedLink end }
core.CharacterSheet.Controller = { active=true }
core.CharacterSheet.UI = {}
assert(loadfile("WhatevrCharSheet_integrations.lua"))("WhatevrOCD", core)
core.CharacterSheet.Integrations:InitializeTooltips()

local itemLevelLine = { leftText="Item Level 650" }
callbacks[Enum.TooltipDataLineType.ItemLevel]({}, itemLevelLine)
Check(itemLevelLine.leftText == "Item Level 650/700", "cached tooltip data must still enhance item level text")

local generatedDuringTooltip = false
local originalGetSnapshot = model.GetSnapshot
model.GetSnapshot = function()
  generatedDuringTooltip = true
  return originalGetSnapshot(model, displayedLink)
end
displayedLink = "|Hitem:999|h[Uncached Item]|h"
callbacks[Enum.TooltipDataLineType.ItemLevel]({}, { leftText="Item Level 1" })
Check(not generatedDuringTooltip, "an item-tooltip callback must never generate a snapshot")

print("WhatevrItemTooltipPerformance tests passed")
