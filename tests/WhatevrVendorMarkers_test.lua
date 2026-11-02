local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local controller, defaults, pending, events
local values={knownCollectibles=true,collectedPets=true}
local domains={active=true}
function domains:RegisterDomain(_,_,value) defaults=value end
function domains:RegisterController(_,value) controller=value end
function domains:IsEnabled(_,key) return self.active and values[key] end
local function Widget()
  local w={shown=true}
  function w:Show() self.shown=true end
  function w:Hide() self.shown=false end
  function w:IsShown() return self.shown end
  function w:GetID() return self.id end
  function w:CreateTexture() local texture=Widget(); self.textures=self.textures or {}; table.insert(self.textures,texture); return texture end
  for _,key in ipairs({"SetTexture","SetSize","SetPoint","SetVertexColor","SetAllPoints","SetColorTexture"}) do w[key]=function() end end
  return w
end
CreateFrame=function()
  events={registered={}}
  function events:SetScript(_,fn) self.callback=fn end
  function events:RegisterEvent(key) self.registered[key]=true end
  function events:UnregisterAllEvents() self.registered={} end
  return events
end
hooksecurefunc=function(name,fn) local old=_G[name]; _G[name]=function(...) old(...); fn(...) end end
MerchantFrame=Widget(); MerchantFrame.page=1; MerchantFrame.selectedTab=1
MERCHANT_ITEMS_PER_PAGE=2
MerchantItem1ItemButton=Widget(); MerchantItem2ItemButton=Widget()
MerchantFrame_UpdateMerchantInfo=function() end
MerchantFrame_UpdateBuybackInfo=function() end
local offers={"known","pet","unknown","housing"}
GetMerchantItemLink=function(index) return offers[index] end
local scans=0
C_Item={GetItemInfoInstant=function(link)
  if link=="pet" then return 123,nil,nil,nil,nil,15,2 end
  return 456,nil,nil,nil,nil,link=="housing" and 20 or 9,0
end}
local learned=true
C_TooltipInfo={GetMerchantItem=function(index)
  scans=scans+1
  local text=offers[index]=="known" and learned and "Already Known" or offers[index]=="housing" and "Owned: 2" or "Other"
  return {lines={{leftText=text}}}
end}
ITEM_SPELL_KNOWN="Already Known"
HOUSING_DECOR_OWNED_COUNT_FORMAT="Owned: %d"
local pets=1
C_PetJournal={
  GetPetInfoByItemID=function() return nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,789 end,
  GetNumCollectedInfo=function(species) assert(species==789); return pets end,
}
local core={FeatureDomains=domains}
function core.SafeCall(fn,...) if type(fn)=="function" then return pcall(fn,...) end return false end
function core.SafeCallValues(fn,...) local ok,a,b,c,d,e,f,g=core.SafeCall(fn,...); if ok then return a,b,c,d,e,f,g end end
function core.SafeFieldValue(object,key) return object and object[key] end
function core:Defer(_,_,fn) pending=fn end
function core:CancelDeferredOwner() pending=nil end
function core:RunProtected(_,_,fn) fn() end
local function Flush() local fn=pending;pending=nil;if fn then fn() end end
local function Fire(key) assert(events.registered[key]); events.callback(events,key) end
local function Marked(button) return button.textures and button.textures[1].shown end
assert(loadfile("WhatevrVendorMarkers.lua"))("WhatevrOCD",core)
assert(defaults.knownCollectibles and defaults.collectedPets,"both features must default on")
controller.Initialize();Flush()
assert(Marked(MerchantItem1ItemButton) and Marked(MerchantItem2ItemButton),"learned collectibles and owned pets must be marked")
MerchantFrame.page=2;MerchantFrame_UpdateMerchantInfo();Flush()
assert(not Marked(MerchantItem1ItemButton) and Marked(MerchantItem2ItemButton),"page changes must clear recycled icons and identify owned decor")
MerchantFrame.selectedTab=2;MerchantFrame_UpdateBuybackInfo();Flush()
assert(not Marked(MerchantItem1ItemButton) and not Marked(MerchantItem2ItemButton),"buyback must never retain vendor markers")
MerchantFrame.page=1;MerchantFrame.selectedTab=1;pets=0;learned=false
Fire("PET_JOURNAL_LIST_UPDATE");Flush()
assert(not Marked(MerchantItem1ItemButton) and not Marked(MerchantItem2ItemButton),"collection updates must remove stale state")
learned=true;Fire("SPELLS_CHANGED");Flush();assert(Marked(MerchantItem1ItemButton))
values.knownCollectibles=false;controller.Apply();Flush();assert(not Marked(MerchantItem1ItemButton))
values.knownCollectibles=true;controller.Apply();Flush()
MerchantFrame_UpdateMerchantInfo();Fire("MERCHANT_CLOSED");Flush()
assert(not Marked(MerchantItem1ItemButton) and not events.registered.SPELLS_CHANGED,"closing must clear markers and collection listeners even before the frame hides")
local before=scans;MerchantFrame_UpdateMerchantInfo();Flush();assert(scans==before,"closed vendors must not be scanned")
Fire("MERCHANT_SHOW");Flush();assert(Marked(MerchantItem1ItemButton))
domains.active=false;controller.Disable();assert(not Marked(MerchantItem1ItemButton) and not next(events.registered))
print("Vendor collection marker tests passed")
