local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
-- Exercise both the button decision and cast against the real Buffs module.
Mixin = function(target, mixin)
    for key, value in pairs(mixin) do target[key] = value end
    return target
end
CallbackRegistryMixin = { GenerateCallbackEvents = function() end, OnLoad = function() end }
Enum = { TradeskillRecipeType = { Salvage = 2 } }
local recipe = { recipeID = 1235731, recipeType = 2, quantityMax = 5 }
local items, prices, locations, casts = {}, {}, {}, {}
C_TradeSkillUI = {
    GetRecipeSchematic = function() return recipe end,
    GetRecipeInfo = function() return { learned = true } end,
    GetSalvagableItemIDs = function(id) assert(id == recipe.recipeID); return { 1, 2, 3 } end,
    GetCraftingTargetItems = function() return items end,
    CraftSalvage = function(id, count, location)
        casts[#casts + 1] = { id = id, count = count, location = location }
    end,
}
C_Item = { GetItemLocation = function(guid) return locations[guid] end }
local addon = {
    Constants = { AURAS = { [1235733] = { RECIPE = recipe.recipeID } } },
    Buffs = {}, Cache = { PerFrame = function() return {} end },
    Prices = { GetItemPrice = function(_, item) return prices[item] or 0 end },
    Util = { OneOf = function(value, ...)
        for i = 1, select('#', ...) do if value == select(i, ...) then return true end end
        return false
    end },
    Event = {}, RegisterCallback = function() end,
}
assert(loadfile('local-addons/TestFlight/src/modules/Buffs.lua'))('TestFlight', addon)
local buffs = addon.Buffs
local function Target(id, quantity, price)
    prices[id] = price
    locations['guid' .. id] = { itemID = id }
    return { itemID = id, itemGUID = 'guid' .. id, quantity = quantity }
end
local function CheckCast(expected)
    assert(buffs:GetAuraAction(1235733) == buffs.AuraAction.CraftRecipe)
    casts = {}
    buffs:CastAura(1235733)
    assert(#casts == 1 and casts[1].location.itemID == expected)
    assert(casts[1].id == recipe.recipeID and casts[1].count == 1)
end

-- A cheaper partial stack must not hide another usable alternative.
items = { Target(1, 4, 10), Target(2, 5, 20), Target(3, 8, 30) }
CheckCast(2)
-- Price data is optional, including when every target is unpriced.
items = { Target(1, 5, 0) }
CheckCast(1)
items = { Target(1, 5, 0), Target(2, 5, 20), Target(3, 5, 10) }
CheckCast(3)
-- An unusable unpriced alternative must not block a usable unpriced one.
items = { Target(1, 4, 0), Target(2, 5, 0) }
CheckCast(2)
items = { Target(1, 4, 10), Target(2, 4, 20) }
assert(buffs:GetAuraAction(1235733) == buffs.AuraAction.BuyMats)
casts = {}
buffs:CastAura(1235733)
assert(#casts == 0)
items = {}
assert(buffs:GetAuraAction(1235733) == buffs.AuraAction.BuyMats)
-- Recheck targets at click time, and tolerate an unavailable location.
items = { Target(2, 5, 20) }
assert(buffs:GetAuraAction(1235733) == buffs.AuraAction.CraftRecipe)
items = {}
buffs:CastAura(1235733)
assert(#casts == 0)
items = { Target(2, 5, 20) }
locations.guid2 = nil
buffs:CastAura(1235733)
assert(#casts == 0)
print('TestFlight aura salvage tests passed')
