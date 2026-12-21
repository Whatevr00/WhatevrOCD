-- Empty quality allocations must not break the patron list's profit promises.
tinsert, tremove = table.insert, table.remove
wipe = function(tbl) for key in pairs(tbl) do tbl[key] = nil end return tbl end
GenerateClosure = function(fn, ...)
    local bound, count = {...}, select("#", ...)
    return function(...)
        local args = {}
        for i = 1, count do args[i] = bound[i] end
        for i = 1, select("#", ...) do args[count + i] = select(i, ...) end
        return fn(unpack(args, 1, count + select("#", ...)))
    end
end
Mixin = function(target, mixin)
    for key, value in pairs(mixin) do target[key] = value end
    return target
end
CreateAndInitFromMixin = function(mixin, ...)
    local object = Mixin({}, mixin)
    object:Init(...)
    return object
end
CreateFrame = function() return { SetScript = function() end } end
debugprofilestop = function() return 0 end
debugstack = function() return "" end
issecretvalue = function() return false end
-- WoW supports arguments to xpcall; stock Lua 5.1 does not.
local nativeXpcall = xpcall
xpcall = function(fn, handler, ...)
    return nativeXpcall(GenerateClosure(fn, ...), handler)
end

local orders, allocations, tracked = {}, {}, {}
Enum = { CraftingOrderType = { Npc = 1 } }
C_CraftingOrders = { GetCrafterOrders = function() return orders end }
C_TradeSkillUI = {
    GetRecipeSchematic = function(id) return { recipeID = id } end,
    GetRecipeInfo = function() return { learned = true } end,
}
local color = { WrapTextInColorCode = function(_, text) return text end }
LIGHTGRAY_FONT_COLOR, WHITE_FONT_COLOR = color, color
local addon = {
    Util = {}, Cache = {}, Promise = {}, Optimization = {},
    Buffs = {}, GUI = { OrdersPage = {} },
    Event = {}, RegisterCallback = function() end,
    GetCosts = function() return { knowledgeCost = 0, currencyCost = 0, payoutCost = 0 } end,
    Orders = {
        IsTracked = function(_, order) return tracked[order.orderID] == true end,
        SetTrackedAllocation = function() end,
        GetNumNpcRewards = function() return 0, 0, 0 end,
    },
}
for _, path in ipairs({ "Util", "mixins/Cache", "mixins/Promise", "modules/Optimization", "gui/OrdersPage" }) do
    assert(loadfile("local-addons/TestFlight/src/" .. path .. ".lua"))("TestFlight", addon)
end
local optimization, promise, page = addon.Optimization, addon.Promise, addon.GUI.OrdersPage
function optimization:GetTransactionAllocations(recipe)
    promise:YieldFirst()
    return allocations[recipe.recipeID]
end

local unavailable = { orderID = 1, spellID = 100, minQuality = 3 }
local valid = { orderID = 2, spellID = 200, minQuality = 3 }
local operation = { GetProfit = function() return 20000 end, GetQuality = function() return 3 end }
local concentrated = { orderID = 3, spellID = 400, minQuality = 3 }
local belowQuality = { orderID = 4, spellID = 500, minQuality = 3 }
allocations[400] = { [3] = { applyConcentration = true, GetProfit = operation.GetProfit, GetQuality = operation.GetQuality } }
allocations[500] = { [3] = { GetProfit = operation.GetProfit, GetQuality = function() return 2 end } }
local higherOperation = { GetProfit = function() return 30000 end }
allocations[100] = {}
allocations[200] = { [3] = operation, [5] = higherOperation }
local concentration = { IsApplyingConcentration = function() return true end }
local noConcentration = { IsApplyingConcentration = function() return false end }
for _, tx in ipairs({ false, noConcentration, concentration }) do
    assert(optimization:GetOrderAllocation(unavailable, tx or nil) == nil,
        "An empty allocation set must return no operation, with or without concentration")
    assert(optimization:GetOrderAllocation({ spellID = 300, minQuality = 3 }, tx or nil) == nil,
        "Missing allocations must still return no operation")
    assert(optimization:GetOrderAllocation(valid, tx or nil) == operation)
end
assert(optimization:GetOrderAllocation({ spellID = 200, minQuality = 5 }) == higherOperation,
    "Available qualities must keep their existing selection behavior")

local function Widget()
    return {
        SetEnabled = function(self, value) self.enabled = value end,
        Disable = function(self) self.enabled = false end,
        SetChecked = function(self, value) self.checked = value end,
        SetText = function(self, value) self.text = value end,
        SetTextToFit = function(self, value) self.text = value end,
    }
end
page.trackAllOrdersBox, page.claimOrderBtn = Widget(), Widget()
page.trackAllOrdersBox.text = Widget()
function addon.Orders:SetTracked(order, value)
    tracked[order.orderID] = value
    page:OnTrackedOrderUpdated()
end
local function Drain()
    for _ = 1, 100 do
        local job = promise:Dequeue()
        if not job then return end
        job:Resume()
        if job:IsPending() then promise:Enqueue(job) end
    end
    error("Order-list profit promises did not settle")
end

-- The list requests profit calculations before the user presses Track All.
orders = { unavailable, valid, concentrated, belowQuality }
page:OnOrderListUpdated()
assert(page.trackAllOrdersBox.enabled == false)
Drain()
assert(page:GetOrderProfit(unavailable).status == promise.Status.Done,
    "An unallocatable order must resolve without profit instead of rejecting")
assert(page:GetOrderProfit(unavailable):Result() == nil)
assert(page:GetOrderProfit(valid):Result() == 20000)
assert(page.trackAllOrdersBox.enabled and not page.trackAllOrdersBox.checked,
    "Other orders must remain trackable when one order has no allocation")
for _ = 1, 12 do
    page:SetAllOrdersTracked(true)
    Drain()
    assert(tracked[2] and not tracked[1] and page.trackAllOrdersBox.checked)
    assert(not tracked[3] and not tracked[4], "Track All must leave concentration orders unchecked")
    page:SetAllOrdersTracked(false)
    Drain()
    assert(not tracked[2] and not page.trackAllOrdersBox.checked)
end
orders = { unavailable }
page:OnOrderListUpdated()
Drain()
assert(not page.trackAllOrdersBox.enabled and not page.trackAllOrdersBox.checked)
assert(page.trackAllOrdersBox.text.text == "Track All",
    "A list with no allocatable orders must finish loading")
print("TestFlight order allocation tests passed")
