local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value, message) if not value then error(message, 2) end end
wipe = function(t) for key in pairs(t) do t[key] = nil end end
Enum = {
  WorldQuestQuality={Common=1, Rare=2, Epic=3}, UIMapType={Zone=3, Continent=2, Cosmic=0, World=1},
  InventoryType={IndexNonEquipType=0}, ItemClass={Gem=3}, ItemGemSubclass={Artifactrelic=11},
}
WORLD_QUESTS_TIME_LOW_MINUTES = 60
local core = {}
core.SafeCallValues = function(callback, ...) if type(callback)=="function" then return callback(...) end end
core.SafeFieldValue = function(object, key) return object and object[key] end
local requests, attempts, filters, inventoryReads = {}, {}, {}, 0
C_Map = {
  GetMapInfo=function() return {mapType=Enum.UIMapType.Zone} end,
  GetMapChildrenInfo=function() return {{mapID=2, mapType=Enum.UIMapType.Zone}, {mapID=3, mapType=Enum.UIMapType.Zone}} end,
}
HaveQuestData = function(id) return id ~= 100 end
C_QuestLog = {
  RequestLoadQuestByID=function(id) attempts[id] = (attempts[id] or 0) + 1 end,
  GetQuestTagInfo=function() return {quality=1} end,
  GetQuestRewardCurrencies=function() return {} end,
}
C_TaskQuest = {
  GetQuestsOnMap=function() return {{questID=100}, {questID=101}, {questID=102}} end,
  GetQuestInfoByQuestID=function(id) return "Quest " .. id end,
  GetQuestTimeLeftMinutes=function() return 120 end,
}
GetNumQuestLogRewards = function() return 2 end
GetQuestLogRewardInfo = function() return "Reward", 123, 1, 2, nil, 500 end
GetQuestLogRewardMoney = function() return 0 end
GetQuestLogItemLink = function() return "item:500" end
local failRequest, level = false, nil
C_Item = {
  GetItemInventoryTypeByID=function() inventoryReads = inventoryReads + 1; return 1 end,
  GetDetailedItemLevelInfo=function() return level end,
  RequestLoadItemDataByID=function(id)
    requests[id] = (requests[id] or 0) + 1
    if failRequest then error("load unavailable") end
  end,
}
local adapter = {
  PassesFilters=function(_, info) filters[info.questID] = (filters[info.questID] or 0) + 1; return true end,
  IsTracked=function() return false end,
}
assert(loadfile("WhatevrWorldQuests_model.lua"))("WhatevrOCD", core)
local model = core.worldQuests.Model
local entries = model:Collect(1, "", adapter)
Check(#entries == 2 and attempts[100] == 1 and filters[101] == 1 and filters[102] == 1,
  "duplicate map results must build or request each quest only once, including missing quests")
Check(requests[500] == 1 and inventoryReads == 4,
  "shared rewards must request each pending item once and classify each reward once")
model:Collect(1, "", adapter)
Check(requests[500] == 1, "repeated collections must not resend pending item requests")
Check(model:ConsumePendingItem(500), "a pending result must be consumed once")
model:Collect(1, "", adapter)
Check(requests[500] == 2, "a failed result must permit another load attempt")
model:ConsumePendingItem(500)
level = 650
entries = model:Collect(1, "", adapter)
Check(entries[1].reward.text == 650 and requests[500] == 2, "loaded rewards must display levels without additional requests")
model:ClearVolatileCaches()
level, failRequest = nil, true
model:Collect(1, "", adapter)
local failedRequests = requests[500]
failRequest = false
model:Collect(1, "", adapter)
Check(requests[500] == failedRequests + 1, "a rejected request must not leave the item permanently pending")
print("WhatevrWorldQuestPerformance tests passed")
