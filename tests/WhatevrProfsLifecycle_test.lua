local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local frames, timers = {}, {}
local combat, cached, rescans = false, false, 0
local function Frame(name)
    local f = { scripts = {}, shown = false }
    function f:SetScript(key, fn) self.scripts[key] = fn end
    function f:RegisterEvent(key) self[key] = true end
    function f:SetPoint(...) self.point = {...} end
    function f:GetPoint() return unpack(self.point or {}) end
    function f:GetFont() return "font", 12, "" end
    function f:CreateTexture() return Frame() end
    function f:CreateFontString() return Frame() end
    function f:CreateAnimationGroup() return Frame() end
    function f:CreateAnimation() return Frame() end
    function f:GetNormalTexture() return Frame() end
    function f:SetTexture(value) self.texture = value end
    function f:IsShown() return self.shown end
    function f:Show() assert(not (combat and self.secure)); self.shown = true end
    function f:Hide() assert(not (combat and self.secure)); self.shown = false end
    function f:SetAttribute() assert(not combat) end
    setmetatable(f, { __index = function(_, key)
        if key:match("^%u") then return function() end end
    end })
    if name then _G[name] = f end
    return f
end
UIParent = Frame()
CreateFrame = function(_, name, _, template)
    local f = Frame(name)
    f.secure = template == "SecureActionButtonTemplate"
    frames[#frames+1] = f
    return f
end
C_Timer = { After = function(_, callback) timers[#timers+1] = callback end }
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
SlashCmdList = {}
InCombatLockdown = function() return combat end
IsResting = function() return true end
wipe = function(t) for key in pairs(t) do t[key] = nil end end
local skins = 0
LibStub = function() return { Group = function() return {
    AddButton = function() end, ReSkin = function() assert(not combat); skins = skins + 1 end,
} end } end
C_Item = {
    GetItemInfo = function(id)
        if cached then return "Item", "item:" .. id, nil, nil, nil, nil, nil, nil, nil, 123 end
    end,
    GetItemCount = function() return 2 end,
    GetItemCooldown = function() assert(not combat); return 0, 0, 0 end,
}
CooldownFrame_Set = function() assert(not combat) end
WhatevrProfsDB = { useItems = {{itemID = 123}} }
local addon = {}
assert(loadfile("WhatevrProfs.lua"))("WhatevrProfs", addon)
local events = frames[#frames]
local function Fire(frame, event, ...) frame.scripts.OnEvent(frame, event, ...) end
Fire(events, "ADDON_LOADED", "WhatevrProfs")
local button = WhatevrProfsItemButton1
assert(button.icon.texture == nil and skins == 1)
cached = true
Fire(events, "GET_ITEM_INFO_RECEIVED", 123, true)
assert(button.icon.texture == 123 and button.itemName == "Item")
combat = true
Fire(events, "BAG_UPDATE_COOLDOWN")
Fire(events, "GET_ITEM_INFO_RECEIVED", 123, true)
assert(skins == 1, "Routine updates must not repeat Masque skinning")
combat = false
Fire(events, "PLAYER_REGEN_ENABLED")

-- The second profession remains eligible when the first slot is empty.
local purchases = 0
GetProfessions = function() return nil, 7 end
GetProfessionInfo = function() return "Alchemy", nil, nil, nil, nil, nil, 171 end
UnitGUID = function() return "Creature-0-0-0-0-241451-0" end
strsplit = function(_, text)
    local values = {}; for value in text:gmatch("[^-]+") do values[#values+1] = value end
    return unpack(values)
end
GetMerchantNumItems = function() return 1 end
GetMerchantItemID = function() return 260534 end
C_MerchantFrame = { GetItemInfo = function() return { name = "Bag", stackCount = 1 } end }
GetMerchantItemCostInfo = function() return 1 end
GetMerchantItemCostItem = function() return nil, 10, "currency:3256" end
C_CurrencyInfo = { GetCurrencyInfo = function() return { quantity = 100 } end }
BuyMerchantItem = function(index, count) assert(index == 1 and count == 10); purchases = purchases + 1 end
assert(loadfile("WhatevrProfs_MoxieVendor.lua"))("WhatevrProfs", addon)
local merchant = frames[#frames]
Fire(merchant, "MERCHANT_SHOW")
table.remove(timers, 1)()
assert(purchases == 1)
Fire(merchant, "MERCHANT_UPDATE")
table.remove(timers, 1)()
assert(purchases == 1, "Merchant updates must not buy the same item twice")
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
table.remove(timers, 1)()
assert(purchases == 1, "Closed sessions must invalidate queued purchases")

-- Login events share one delayed scan, and other players' specializations are ignored.
WhatevrProfsDB.professionTracker = { launcherButton = { hidden = true } }
UnitName = function() return "Tester" end
GetRealmName = function() return "Realm" end
UnitClass = function() return "Mage", "MAGE" end
UnitLevel = function() return 80 end
GetServerTime = function() return 100 end
GetProfessions = function() rescans = rescans + 1 end
C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerItemInfo = function() end }
assert(loadfile("WhatevrProfs_ProfessionTracker.lua"))("WhatevrProfs", addon)
local tracker = frames[#frames]
Fire(tracker, "ADDON_LOADED", "WhatevrProfs")
Fire(tracker, "PLAYER_LOGIN")
Fire(tracker, "PLAYER_ENTERING_WORLD")
assert(#timers == 1)
table.remove(timers, 1)()
assert(rescans == 1)
Fire(tracker, "PLAYER_SPECIALIZATION_CHANGED", "party1")
assert(#timers == 0)
Fire(tracker, "PLAYER_SPECIALIZATION_CHANGED", "player")
assert(#timers == 1)
print("WhatevrProfs lifecycle tests passed")
