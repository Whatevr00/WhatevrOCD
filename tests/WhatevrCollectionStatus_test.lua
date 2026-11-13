local H=assert(dofile("tests/helpers/AddonSource.lua").LoadFile("tests/helpers/InventoryHarness.lua"))()
local core, domains=H.core,H.core.FeatureDomains
local controller, defaults, callback, hooks
H.domains.collectionStatus={enabled=true,decor=true}
function domains:RegisterDomain(_,_,value) defaults=value end
function domains:RegisterController(_,value) controller=value end
Enum.TooltipDataType={Item=1}
Enum.ItemClass.Housing=20
Enum.HousingCatalogEntryType={Decor=1}
TooltipDataProcessor={AddTooltipPostCall=function(kind,fn)
  assert(kind==1); callback=fn; hooks=(hooks or 0)+1
end}
ITEM_SOULBOUND="Soulbound"
ITEM_ACCOUNTBOUND="Warbound"
ITEM_ACCOUNTBOUND_UNTIL_EQUIP="Warbound until equipped"
ITEM_BIND_TO_ACCOUNT="Binds to Warband"
ITEM_BIND_TO_ACCOUNT_UNTIL_EQUIP="Binds to Warband until equipped"
local items, sourceLinks, learned, appearances, pendingSources, decor={},{},{},{},{},{}
local reads, requests, searchers=0,{},0
local function Item(link,id,appearance,source,class,subclass,slot)
  local item={id=id,appearance=appearance,source=source,class=class or 4,subclass=subclass or 4,slot=slot or "INVTYPE_CHEST",loaded=true,bind=1}
  items[link]=item
  if source then sourceLinks[source]=link end
  if appearance then appearances[appearance]=appearances[appearance] or {}; table.insert(appearances[appearance],source) end
  return item
end
local function Lookup(value)
  if type(value)=="number" then for _,item in pairs(items) do if item.id==value then return item end end end
  return items[value]
end
C_Item={
  GetItemInfoInstant=function(link)
    local item=Lookup(link)
    if not item or item.instantPending then return nil end
    return item.id,nil,nil,item.slot,nil,item.class,item.subclass
  end,
  GetItemInfo=function(link)
    local item=Lookup(link)
    if not item or not item.loaded then return nil end
    return "Item",link,3,1,1,"Armor","Plate",1,item.slot,1,1,item.class,item.subclass,item.bind
  end,
  RequestLoadItemDataByID=function(id) requests[id]=(requests[id] or 0)+1 end,
}
C_TransmogCollection={
  GetItemInfo=function(link) reads=reads+1; local item=items[link]; return item.appearance,item.source end,
  PlayerHasTransmogItemModifiedAppearance=function(source)
    if pendingSources[source] then return nil end
    return learned[source]==true
  end,
  GetAllAppearanceSources=function(appearance) return appearances[appearance] end,
  GetAppearanceSourceInfo=function(source) return {itemLink=sourceLinks[source]} end,
  GetSourceItemID=function(source) local item=items[sourceLinks[source]]; return item and item.id end,
  PlayerHasTransmog=function() return false end,
}
C_HousingCatalog={
  CreateCatalogSearcher=function() searchers=searchers+1; return {RunSearch=function() error("no catalog scans") end} end,
  GetCatalogEntryInfoByItem=function(link) return decor[link] end,
}
H:Load("WhatevrCollectionStatus.lua")
local frame=H.frames[#H.frames]
local collection=core.CollectionStatus
controller.Initialize()
H:Flush()
assert(defaults.enabled and defaults.decor and collection:IsActive())
assert(frame.events.TRANSMOG_COLLECTION_UPDATED and frame.events.HOUSING_STORAGE_UPDATED)

local tooltipSerial=0
local function Tooltip(link,lines)
  tooltipSerial=tooltipSerial+1
  local tooltip=CreateFrame("GameTooltip","CollectionTestTooltip"..tooltipSerial)
  tooltip.link,tooltip.data,tooltip.count=link,{lines=lines or {{leftText=ITEM_SOULBOUND}}},0
  function tooltip:GetItem() return "Item",self.link end
  function tooltip:NumLines() return self.count end
  function tooltip:AddDoubleLine(left,right)
    self.count=self.count+1
    local l,r=self:CreateFontString(),self:CreateFontString()
    l:SetText(left);r:SetText(right)
    self["TextLeft"..self.count],self["TextRight"..self.count]=l,r
  end
  function tooltip:Populate(nextLink,nextLines)
    self:Fire("OnTooltipCleared")
    self.link,self.data,self.count=nextLink,{lines=nextLines or {{leftText=ITEM_SOULBOUND}}},0
    callback(self,self.data)
  end
  callback(tooltip,tooltip.data)
  return tooltip
end
local function Text(t) return t.count>0 and t["TextRight"..t.count]:GetText() or "" end
local function Includes(t,part) assert(Text(t):find(part,1,true),Text(t).." did not contain "..part) end
local function Event(event,...)
  assert(frame.events[event],event.." should be registered")
  frame:Fire("OnEvent",event,...); H:Flush()
end
Item("item:100:known",100,10,101); learned[101]=true
Item("item:100:unknown",100,11,102)
local t=Tooltip("item:100:known")
Includes(t,"Learned."); Includes(t,"KNOWN:0"); Includes(t,"15abff")
local firstReads=reads
for _=1,10 do callback(t,t.data) end
assert(t.count==1 and reads==firstReads,"repeated callbacks must not append or repeat collection queries")
t:Populate("item:100:unknown")
Includes(t,"Not learned.")
assert(collection:GetStatus("item:100:known").status=="known","full-link variants must not share the item-ID result")

Item("item:200:plate",200,20,201)
Item("item:201:cloth",201,20,202,4,1); learned[202]=true
local other=Tooltip("item:200:plate")
Includes(other,"Not learned.")
Item("item:202:cosmetic",202,20,203,4,5); learned[203]=true
Event("TRANSMOG_COLLECTION_UPDATED")
Includes(other,"Learned from another item."); Includes(other,"KNOWN_circle")
Item("item:300:same",300,30,301)
Item("item:301:same",301,30,302); learned[302]=true
Includes(Tooltip("item:300:same"),"Learned from another item.")

local boe=Tooltip("item:100:known",{})
items["item:100:known"].bind=2
boe:Populate("item:100:known",{})
Includes(boe,"KNOWN_BOE"); Includes(boe,"f0e442")
boe:Populate("item:100:known",{{rightText=ITEM_ACCOUNTBOUND_UNTIL_EQUIP}})
Includes(boe,"KNOWN_WARBOUND"); Includes(boe,"cc79a7")
boe:Populate("item:100:known",{{leftText=ITEM_SOULBOUND}})
Includes(boe,"KNOWN:0")
assert(not Text(boe):find("different class",1,true),"non-verbose mode must retain simplified character wording")

Item("item:400:pending",400,40,401).loaded=false
local pending=Tooltip("item:400:pending")
assert(pending.count==0 and requests[400]==1,"uncached items must request data without inventing unlearned status")
H:Flush()
assert(pending.count==0 and requests[400]==1,"bounded retries must not repeat item data requests")
items["item:400:pending"].loaded=true;learned[401]=true
Event("GET_ITEM_INFO_RECEIVED",400,true)
Includes(pending,"Learned.")
local before=reads
Event("GET_ITEM_INFO_RECEIVED",99999,true)
assert(reads==before,"unrelated item data must not invalidate the tooltip cache")
Item("item:410:instant-pending",410,41,411).instantPending=true
local instant=Tooltip("item:410:instant-pending")
assert(instant.count==0 and requests[410]==1,"missing instant metadata must request the full-link item ID")
items["item:410:instant-pending"].instantPending=nil
Event("GET_ITEM_INFO_RECEIVED",410,true)
Includes(instant,"Not learned.")
Item("item:420:pending-sibling",420,42,421)
Item("item:421:pending-sibling",421,42,422).instantPending=true;learned[422]=true
local sibling=Tooltip("item:420:pending-sibling")
assert(sibling.count==0 and requests[421]==1,"missing collected-source metadata must not turn into an unlearned appearance")
items["item:421:pending-sibling"].instantPending=nil
Event("GET_ITEM_INFO_RECEIVED",421,true)
Includes(sibling,"Learned from another item.")

Item("item:450:pending-source",450,45,451);pendingSources[451]=true
local pendingSource=Tooltip("item:450:pending-source")
H:Flush();assert(pendingSource.count==0,"missing collection data must not be cached as unlearned")
pendingSources[451]=nil;learned[451]=true
Event("TRANSMOG_COLLECTION_SOURCE_ADDED",451)
Includes(pendingSource,"Learned.")

Item("item:500:decor",500,nil,nil,20,0,"")
decor["item:500:decor"]={entryID={entryType=1},quantity=0,numPlaced=1}
local decoration=Tooltip("item:500:decor")
Includes(decoration,"Learned."); Includes(decoration,"KNOWN:0")
decor["item:500:decor"]={entryType=1,totalNumStored=0,totalNumPlaced=0,remainingRedeemable=1}
Event("HOUSING_STORAGE_UPDATED")
Includes(decoration,"Learned.")
decor["item:500:decor"]={entryType=1,totalNumStored=0,totalNumPlaced=0,remainingRedeemable=0}
Event("HOUSING_STORAGE_ENTRY_UPDATED")
Includes(decoration,"Not learned.")
decor["item:500:decor"]={entryID={entryType=1},quantity=3,numPlaced=0}
Event("HOUSE_DECOR_ADDED_TO_CHEST")
Includes(decoration,"Learned.")
assert(searchers==1,"ordinary updates must reuse one catalog handle")
assert(collection:GetDecorOwnership("not-a-decor")==nil)
Item("item:501:decor-pending",501,nil,nil,20,0,"")
decor["item:501:decor-pending"]={entryID={entryType=1}}
assert(Tooltip("item:501:decor-pending").count==0,"partial catalog data must remain pending")

H.domains.collectionStatus.decor=false;controller.Apply();H:Flush()
assert(not decoration.TextRight1:IsShown(),"disabling decor must hide only the owned status line")
H.domains.collectionStatus.decor=true;controller.Apply();H:Flush()
assert(decoration.TextRight1:IsShown())
Item("item:600:ring",600,nil,nil,4,0,"INVTYPE_FINGER")
Item("item:601:mount",601,nil,nil,15,5,"")
assert(Tooltip("item:600:ring").count==0 and Tooltip("item:601:mount").count==0,"non-transmoggable gear and disabled collectible types must stay excluded")
Item("item:133320:exception",133320,50,501)
Item("item:143539:hidden",143539,nil,nil,4,5,"INVTYPE_WAIST")
assert(Tooltip("item:133320:exception").count==0)
Includes(Tooltip("item:143539:hidden"),"Learned.")

local forbidden=Tooltip("item:100:known")
function forbidden:IsForbidden() return true end
local lineCount=forbidden.count
callback(forbidden,{secret=true});assert(forbidden.count==lineCount)
local oldGetItemInfo=C_TransmogCollection.GetItemInfo
C_TransmogCollection.GetItemInfo=function() error("restricted API") end
Item("item:700:restricted",700,70,701)
assert(Tooltip("item:700:restricted").count==0,"restricted queries must fail closed")
C_TransmogCollection.GetItemInfo=oldGetItemInfo
local restricted=Tooltip("item:100:known",{{leftText={secret=true}}})
assert(restricted.count==1,"secret tooltip text must not escape binding readers")

local recycled=Tooltip("item:100:known")
recycled.TextRight1:SetText("Another addon owns this line now")
H.domains.collectionStatus.enabled=false;controller.Apply();H:Flush()
assert(recycled.TextRight1:IsShown(),"cleanup must not hide a line recycled by another owner")
assert(not t.TextRight1:IsShown() and not next(frame.events),"disabled feature must release events and owned lines")
local inactiveReads=reads
callback(t,t.data);H:Flush()
assert(reads==inactiveReads,"disabled hooks must do no classification work")
H.domains.collectionStatus.enabled=true;controller.Apply();H:Flush()
assert(hooks==1 and t.TextRight1:IsShown(),"re-enable must reuse the hook and restore visible status")
H.addons.CanIMogIt=true
frame:Fire("OnEvent","ADDON_LOADED","CanIMogIt");H:Flush()
assert(not collection:IsActive() and not t.TextRight1:IsShown())
assert(frame.events.ADDON_LOADED and not frame.events.TRANSMOG_COLLECTION_UPDATED,"source ownership must release replacement data listeners")
assert(#core.FeatureOverlaps:GetRows()==0,"automatic handover must not produce a false overlap warning")
local coexistReads=reads
local coexist=Tooltip("item:100:known")
assert(coexist.count==0 and reads==coexistReads,"CanIMogIt must remain the sole tooltip owner while loaded")
H.addons.CanIMogIt=false;controller.Apply();H:Flush()

for index=1,1200 do
  local link="item:"..(10000+index)..":bounded"
  Item(link,10000+index,10000+index,20000+index)
  collection:GetStatus(link)
end
local stats=core.CachePolicies.providers["tooltips.collections"]()
assert(stats.entries<=512 and stats.peak<=512 and stats.evictions>0,"collection variants must have a bounded cache")
for _, widget in ipairs(H.frames) do if widget.kind=="GameTooltip" then widget:Hide() end end
controller.Apply();H:Flush()
local requested=0
for index=1,200 do
  local link="item:"..(30000+index)..":pending"
  Item(link,30000+index,30000+index,40000+index).loaded=false
  collection:GetStatus(link)
  if requests[30000+index] then requested=requested+1 end
end
assert(requested==128,"outstanding item requests must apply backpressure at 128")
frame:Fire("OnEvent","GET_ITEM_INFO_RECEIVED",30001,false)
collection:GetStatus("item:30200:pending")
assert(requests[30200]==1,"a failed item load must release its request slot")
controller.Disable();H:Flush()
assert(not next(frame.events) and core.CachePolicies.providers["tooltips.collections"]().entries==0)
assert(H.mutations==0,"collection status must never mutate bags or source-addon settings")
print("Collection status classification, tooltip, ownership and lifecycle tests passed")
