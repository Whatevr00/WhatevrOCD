local frames,timers,rows={},{},{}
local loggedIn,combat=false,false
local function Frame(name)
    local f={scripts={},events={},shown=false,text=""}
    function f:SetScript(key,callback) self.scripts[key]=callback end
    function f:GetScript(key) return self.scripts[key] end
    function f:HookScript() end
    function f:RegisterEvent(key) self.events[key]=true end
    function f:UnregisterAllEvents() self.events={} end
    function f:Show() self.shown=true end
    function f:Hide() self.shown=false end
    function f:IsShown() return self.shown end
    function f:SetShown(value) self.shown=value end
    function f:SetText(value) self.text=value end
    function f:GetText() return self.text end
    function f:SetPoint(...) self.point={...} end
    function f:GetPoint() return unpack(self.point or {"CENTER",nil,"CENTER",0,0}) end
    function f:GetFont() return "font",12,"" end
    function f:CreateTexture() return Frame() end
    function f:CreateFontString() return Frame() end
    function f:CreateAnimationGroup() return Frame() end
    function f:CreateAnimation() return Frame() end
    function f:GetNormalTexture() return Frame() end
    setmetatable(f,{__index=function(self,key)
        if key=="Text" or key=="Bg" then local value=Frame();rawset(self,key,value);return value end
        if key:match("^%u") then return function() end end
    end})
    if name then _G[name]=f end
    return f
end
UIParent=Frame()
CreateFrame=function(_,name) local f=Frame(name);frames[#frames+1]=f;return f end
C_Timer={After=function(_,callback) timers[#timers+1]=callback end}
DEFAULT_CHAT_FRAME={AddMessage=function() end}
SlashCmdList={};StaticPopupDialogs={};YES="Yes";NO="No"
InCombatLockdown=function() return combat end
IsLoggedIn=function() return loggedIn end
IsResting=function() return true end
wipe=function(value) for key in pairs(value) do value[key]=nil end end
GameTooltip_Hide=function() end
ScrollUtil={InitScrollFrameWithScrollBar=function() end}
LibStub=nil
C_Item={GetItemInfo=function(id) return "Item","item:"..id,nil,nil,nil,nil,nil,nil,nil,123 end,
    GetItemCount=function() return 2 end,GetItemCooldown=function() return 0,0,0 end}
CooldownFrame_Set=function() end
GetProfessions=function() end
UnitName=function() return "Tester" end
GetRealmName=function() return "Realm" end
UnitClass=function() return "Mage","MAGE" end
UnitLevel=function() return 80 end
GetServerTime=function() return 100 end
C_Container={GetContainerNumSlots=function() return 0 end}
C_CurrencyInfo={GetCurrencyInfo=function() return {quantity=0} end}
local standaloneLoaded=false
C_AddOns={IsAddOnLoaded=function() return standaloneLoaded end}
local api={}
function api.RegisterVerticalLayoutSubcategory(root,name)
    return {parent=root,name=name,GetID=function() return name end}
end
function api.CreateElementInitializer(_,data) return {data=data} end
function api.RegisterAddOnCategory(category) api.category=category end
function api.OpenToCategory(id) api.opened=id end
local module,profsCommand
local core={SettingsAPI=api,SettingsPanel={GetLayout=function() return {AddInitializer=function(_,row) rows[#rows+1]=row end} end},
    SettingsHelpers={AddHeader=function() return {} end},GetRootCategory=function() return {} end,
    RegisterDatabaseRootKey=function(_,scope,key) assert(scope=="account" and key=="professions") end,
    RegisterModule=function(_,id,value) assert(id=="professions");module=value end,
    RegisterSlashSubcommand=function(_,command,handler) assert(command=="profs");profsCommand=handler end,RunProtected=function(_,_,_,fn) fn() end}
WhatevrOCDDB={}
assert(loadfile("WhatevrProfessions.lua"))("WhatevrOCD",core)
assert(module.defaultEnabled and not core.Professions.IsRuntimeEnabled())
module:OnEnable()
assert(not WhatevrOCDDB.professions,"data import must wait until legacy saved variables have loaded")
local legacy={useItems={{itemID=123,glowCount=4}},professionTracker={launcherButton={hidden=true}},
    reagentTracker={enabled=false,characters={legacy={trackerCollapsed=true}}},
    auctionMailItems={456},obsolete={large="old data"},itemButtonPos={"CENTER","CENTER",12,34}}
WhatevrOCDDB.professions={reagentTracker={enabled=true,characters={current={trackerCollapsed=false}}},
    auctionMailRecipient="Old-Realm",obsolete=true,useItemIDs={999}}
WhatevrProfsDB=legacy
assert(loadfile("local-addons/WhatevrProfs/WhatevrProfs.lua"))()
standaloneLoaded=true;loggedIn=true
frames[1].scripts.OnEvent(frames[1],"PLAYER_LOGIN")
assert(core.Professions.IsRuntimeEnabled() and WhatevrOCDDB.professions.standaloneImported)
assert(WhatevrOCDDB.professions.useItems[1].glowCount==4 and WhatevrOCDDB.professions~=legacy)
assert(WhatevrOCDDB.professions.auctionMailItems==nil and WhatevrOCDDB.professions.auctionMailRecipient==nil
    and WhatevrOCDDB.professions.obsolete==nil,"obsolete profession settings must not be imported or retained")
assert(WhatevrOCDDB.professions.useItemIDs==nil and WhatevrOCDDB.professions.itemButtonPos[3]==12,
    "canonical useItems must replace duplicate item IDs while preserving button positions")
assert(legacy.auctionMailItems[1]==456 and legacy.obsolete.large=="old data",
    "cleanup must preserve the standalone database for other feature migrations")
assert(WhatevrOCDDB.professions.reagentTracker.characters.legacy.trackerCollapsed)
assert(WhatevrOCDDB.professions.reagentTracker.enabled and WhatevrOCDDB.professions.reagentTracker.characters.current,
    "import must merge old character data while preserving existing module preferences")
core.Professions.SetHideEmptyItems(true)
assert(WhatevrOCDDB.professions.itemHideEmpty and not legacy.itemHideEmpty,"new preferences must not rewrite the legacy data")
assert(api.category.name=="Professions" and #rows==1,"settings must belong to WhatevrOCD")
profsCommand("profs")
assert(api.opened=="Professions","/what profs must open profession settings without passing its own prefix")
profsCommand("  profs hide empty  ")
assert(WhatevrOCDDB.professions.itemHideEmpty,"/what profs must forward only the trimmed arguments")
profsCommand("profs show empty")
assert(not WhatevrOCDDB.professions.itemHideEmpty,"/what profs subcommands must reach the profession handler")
core.Professions.SetHideEmptyItems(true)
rows[1]:InitFrame(Frame())
assert(WhatevrProfsItemButton1:IsShown())
combat=true
assert(not pcall(function() module:OnDisable() end) and core.Professions.IsRuntimeEnabled(),"secure item buttons must not be disabled during combat")
combat=false
module:OnDisable()
assert(not core.Professions.IsRuntimeEnabled() and not WhatevrProfsItemButton1:IsShown())
for _,frame in ipairs(frames) do assert(not next(frame.events),"disabled profession frames must unregister all events") end
local pending=timers;timers={}
for _,callback in ipairs(pending) do callback() end
assert(not WhatevrProfsLauncherButton,"callbacks queued before disable must remain inert")
local frameCount=#frames
module:OnEnable()
assert(#frames==frameCount,"re-enabling must reuse frames and settings")
assert(WhatevrProfsItemButton1:IsShown() and WhatevrOCDDB.professions.itemHideEmpty)
pending=timers;timers={}
for _,callback in ipairs(pending) do callback() end
assert(WhatevrOCDDB.professions.professionTracker.characters["Tester-Realm"],"re-enabled scans must resume")
module:OnDisable()
WhatevrProfsCompatibility=nil
assert(not pcall(function() module:OnEnable() end),"unmigrated standalone copies must never start a second runtime")
assert(not core.Professions.IsRuntimeEnabled())
print("Professions module migration and lifecycle tests passed")
