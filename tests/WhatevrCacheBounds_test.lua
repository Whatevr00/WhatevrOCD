local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value,message) if not value then error(message,2) end end
local H=assert(loadfile("tests/helpers/InventoryHarness.lua"))()
local core=H.core
local manager=core.InventoryManager
for id=1,5000 do manager:GetItemDisplay(id) end
for id=1,3500 do core.AutoJunkLoot.Rules:GetVendorPrice({itemID=id,hyperlink="item:"..id..":0",quality=3}) end
local counts={}
for _,stats in ipairs(core.CachePolicies:GetStats()) do counts[stats.id]=stats; Check(stats.entries<=stats.limit and stats.peak<=stats.limit,"cache growth must stay bounded: "..stats.id) end
Check(counts["inventory.display"].evictions>0 and counts["junk.itemLinks"].evictions>0,"large variant populations must exercise actual production eviction policies")
local hot=manager:GetItemDisplay(5000)
local info=C_Item.GetItemInfo
C_Item.GetItemInfo=function() error("hot cache reads must not request metadata") end
for _=1,100 do Check(manager:GetItemDisplay(5000)==hot,"recently used items must keep their display cache hit") end
C_Item.GetItemInfo=info
manager:InvalidateItem()
local requests=0
C_Item.GetItemInfo=function() return nil end
C_Item.RequestLoadItemDataByID=function() requests=requests+1 end
for id=1,1024 do Check(manager:GetItemDisplay(id).pending,"pending entries must be retained within the limit") end
local retained=manager:GetItemDisplay(1)
Check(manager:GetItemDisplay(2000).failed and requests==1024,"a cache full of pending requests must apply backpressure rather than evicting in-flight entries")
Check(manager:GetItemDisplay(1)==retained,"pending entries must survive overflow")
manager:HandleItemDataResult(1,true)
C_Item.GetItemInfo=info
Check(manager:GetItemDisplay(2000).loaded,"a completed request must release capacity for a new display")

Enum.WorldQuestQuality={Common=1,Rare=2,Epic=3}; Enum.UIMapType={Cosmic=0,World=1,Continent=2,Zone=3}
C_Map={GetMapInfo=function() return {mapType=3} end,GetMapChildrenInfo=function() return {} end}
H:Load("WhatevrWorldQuests_model.lua")
for id=1,1000 do core.worldQuests.Model:GetCandidateMaps(id) end
local maps
for _,stats in ipairs(core.CachePolicies:GetStats()) do if stats.id=="quests.maps" then maps=stats end end
Check(maps.entries<=128 and maps.evictions>0,"quest map metadata must have a bounded production cache")
core.worldQuests.Model:ClearVolatileCaches()
for _,stats in ipairs(core.CachePolicies:GetStats()) do if stats.id:match("^quests%.") then Check(stats.entries==0,"world cache reset must reset policy accounting") end end
H:Load("WhatevrCharSheet_model.lua")
local sheet=core.CharacterSheet.Model
C_Item.GetItemIDForItemInfo=function(link) return tonumber(link:match("item:(%d+)")) end
C_Item.GetItemUpgradeInfo=function() return {currentLevel=1,maxLevel=8,maxItemLevel=700,trackString="Hero",trackStringID=5} end
local pinned=sheet:GetSnapshot("item:10001:0")
pinned.equipmentPending=true
for id=10002,16000 do sheet:GetSnapshot("item:"..id..":0") end
Check(sheet:GetCachedSnapshot("item:10001:0")==pinned,"pending equipment details must survive character-cache eviction")
local stats=core.CachePolicies.providers["character.itemLinks"]()
Check(stats.entries<=4096 and stats.peak<=4096 and stats.evictions>0 and stats.pending==1,"character cache diagnostics must track actual bounded retention")
Check(sheet:InvalidatePendingItemID(10001) and not sheet:GetCachedSnapshot("item:10001:0"),"equipment metadata completion must release its pending snapshot")
print("Whatevr cache bounds tests passed")
