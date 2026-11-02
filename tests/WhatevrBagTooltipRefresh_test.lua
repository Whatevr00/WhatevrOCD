local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(condition, message)
  if not condition then error(message, 2) end
end

Enum = {
  ItemClass={ Weapon=2, Armor=4, Profession=19 },
  ItemGemSubclass={ Artifactrelic=11 },
}

local itemData = {
  ["|Hitem:100|h[Resolved]|h"] = { name="Resolved", quality=2, price=10 },
}
C_Item = {
  GetItemInfo=function(link)
    local data = itemData[link]
    if not data then return nil end
    return data.name, link, data.quality, nil, nil, nil, nil, nil, "", 123, data.price, 15, 0
  end,
  GetItemInfoInstant=function() return nil end,
  GetDetailedItemLevelInfo=function() return nil end,
}

local junk = {
  IsManualJunk=function() return false end,
  GetDB=function()
    return {
      includeGreyItems=false,
      includeArtifactRelics=false,
      itemLevelEnabled=false,
      protectEquipmentSets=false,
      protectUnboundEquipment=false,
    }
  end,
}
local core = { AutoJunkLoot=junk }
assert(loadfile("WhatevrAutoJunkLoot_rules.lua"))("WhatevrOCD", core)

local resolved = { hyperlink="|Hitem:100|h[Resolved]|h", itemID=100, quality=2 }
Check(junk.Rules:GetVendorPrice(resolved) == 10, "resolved metadata must be cached")
itemData[resolved.hyperlink] = nil
Check(not junk.Rules:InvalidatePendingItemData(100), "item notifications must not invalidate resolved bag metadata")
Check(junk.Rules:GetVendorPrice(resolved) == 10, "resolved bag metadata must survive tooltip-driven item notifications")

local pending = { hyperlink="|Hitem:200|h[Pending]|h", itemID=200, quality=2 }
Check(junk.Rules:GetVendorPrice(pending) == nil, "unavailable metadata must remain pending")
itemData[pending.hyperlink] = { name="Pending", quality=2, price=20 }
Check(junk.Rules:InvalidatePendingItemData(200), "loaded item data must invalidate pending bag metadata")
Check(junk.Rules:GetVendorPrice(pending) == 20, "pending bag metadata must rebuild after data arrives")

print("WhatevrBagTooltipRefresh tests passed")
