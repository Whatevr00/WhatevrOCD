local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local timers, frames, callbacks = {}, {}, {}
local combat, restricted, builds = false, false, 0
local groups = { { [20]=4, [10]=2 }, { [20]=4 }, { [10]=973 }, {}, {} }
local trackedRecipes, trackedRecrafts, trackedOrders = {}, {}, false
local function Frame()
    local frame = { scripts={}, events={}, shown=true }
    function frame:SetScript(event, fn) self.scripts[event] = fn end
    function frame:HookScript(event, fn)
        local previous = self.scripts[event]
        self.scripts[event] = function(...)
            if previous then previous(...) end
            fn(...)
        end
    end
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterAllEvents() self.events={} end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    function frame:IsShown() return self.shown end
    function frame:SetText(text) self.text = text end
    function frame:SetTitle(text) self.title = text end
    function frame:SetHeight(height) self.height = height end
    function frame:SetWidth(width) self.width = width end
    function frame:GetWidth() return self.width or 76 end
    function frame:GetEffectiveScale() return self.scale or 1 end
    function frame:SetPoint(...) self.point = {...} end
    function frame:GetLeft() return 100 end
    function frame:GetTop() return 800 end
    function frame:GetStringHeight() return 12 end
    function frame:GetStringWidth() return #(self.text or "") * 7 end
    function frame:SetScrollChild(child) self.child = child end
    function frame:CreateFontString() return Frame() end
    function frame:CreateTexture() return Frame() end
    function frame:SetTexture(value) self.texture = value end
    for _, method in ipairs({ "SetSize", "SetClampedToScreen", "SetMovable", "SetFrameStrata", "SetBackdrop",
        "SetBackdropColor", "SetBackdropBorderColor", "RegisterForDrag", "RegisterForClicks", "SetAllPoints", "SetJustifyH",
        "StartMoving", "StopMovingOrSizing", "ClearAllPoints", "SetWordWrap", "EnableMouse", "SetTextColor", "SetColorTexture", "SetFontObject", "SetHighlightTexture" }) do
        frame[method] = function() end
    end
    return frame
end
UIParent = Frame()
function UIParent:GetTop() return 1080 end
CreateFrame = function(_, _, parent, template)
    local frame = Frame()
    frame.parent = parent
    frame.template = template
    if template == "DefaultPanelFlatTemplate" then
        frame.NineSlice, frame.Bg = Frame(), Frame()
    end
    frames[#frames + 1] = frame
    return frame
end
ButtonFrameTemplate_HidePortrait = function(frame) frame.portraitHidden = true end
ButtonFrameTemplate_HideButtonBar = function(frame) frame.buttonBarHidden = true end
ScrollUtil = { InitScrollFrameWithScrollBar=function(scroll, bar)
    assert(scroll.template == nil and bar.template == "MinimalScrollBar" and bar.parent == scroll,
        "Panel must use the modern scrollbar without a legacy scrollbar template")
end }
InCombatLockdown = function() return combat end
UnitAffectingCombat = function() return false end
C_Timer = { After=function(_, fn) timers[#timers + 1] = fn end }
local requested = {}
C_Item = {
    GetItemInfo=function(id)
        if id ~= 20 then return "Reagent " .. id, nil, 4, nil, nil, nil, nil, nil, nil, 1000 + id end
    end,
    GetItemIconByID=function(id) return 1000 + id end,
    RequestLoadItemDataByID=function(id) requested[id] = true end,
}
GameTooltip_Hide = function() end
local function Forbidden() error("Standalone panel touched Blizzard's tracker") end
ObjectiveTrackerFrame = setmetatable({}, { __index=Forbidden, __newindex=Forbidden })
ProfessionsRecipeTracker = ObjectiveTrackerFrame
hooksecurefunc = Forbidden
local addon = {
    DB={ Account={ reagents=true }, Char={} },
    GUI={ objectiveTrackerIntegrationEnabled=false, Event={ Refresh="Refresh" },
        RegisterCallback=function(_, event, fn, owner) callbacks[event]={fn, owner} end },
    Util={ IsRestricted=function() return restricted end },
    Recipes={ GetTrackedIDs=function(_, recraft) return recraft and trackedRecrafts or trackedRecipes end },
    Orders={ HasTracked=function() return trackedOrders end },
    Reagents={ Event={ TrackedUpdated="TrackedUpdated" },
        GetQualityIcon=function(_, id) if id == 10 then return "|A:rank3:15:17|a" end end,
        RegisterCallback=function(_, event, fn, owner) callbacks[event]={fn, owner} end,
        GetTrackedBySource=function() builds=builds+1; return unpack(groups) end },
    Event={ Loaded="Loaded", InstanceSuspended="InstanceSuspended", InstanceResumed="InstanceResumed" },
    RegisterCallback=function(_, event, fn, owner) callbacks[event]={fn, owner} end,
}
TestFlight=addon
UnitGUID=function() return "Player-Test" end
WhatevrProfsDB={}
local runtime=true
local resume,suspend
local profs={IsRuntimeEnabled=function() return runtime end,
    RegisterProfessionLifecycle=function(enable,disable) resume,suspend=enable,disable end}
assert(loadfile("WhatevrProfs_ReagentTracker.lua"))("WhatevrProfs",profs)
local panel=profs.ReagentTracker
panel.lifecycle.scripts.OnEvent(nil,"ADDON_LOADED","WhatevrProfs")
local function Emit(event) local cb=callbacks[event]; cb[1](cb[2]) end
local function Flush() local queued=timers; timers={}; for _, fn in ipairs(queued) do fn() end end
Emit("Loaded")
Emit("TrackedUpdated")
assert(#timers == 1, "Updates must coalesce")
Flush()
assert(not panel.frame, "Nothing tracked at login must not create or show a panel")
trackedRecipes = { 123 }
Emit("TrackedUpdated"); Flush()
assert(panel.frame.parent == UIParent and panel.frame.shown)
assert(panel.frame.template == "DefaultPanelFlatTemplate" and panel.frame.NineSlice and panel.frame.Bg,
    "Panel must use the same flat-panel assets as Crafting Results")
assert(panel.frame.CloseButton.template == "UIPanelCloseButtonDefaultAnchors",
    "Panel must use the native Crafting Results close-button style")
assert(panel.rows[1].text.text == "Missing" and panel.rows[2].itemID == 20)
assert(panel.rows[3].text.text == "From inventory" and panel.rows[4].itemID == 10)
assert(panel.rows[4].text.text == "Reagent 10 |A:rank3:15:17|a" and panel.rows[4].count.text == "x2",
    "Names must include reagent rank and counts must show required stock, excluding surplus")
assert(panel.rows[2].text.text == "Item 20" and panel.rows[2].count.text == "x4",
    "Unranked uncached items must retain their fallback name and missing quantity")
assert(panel.rows[4].count.point[1] == "RIGHT" and panel.rows[4].text.point[1] == "LEFT",
    "Quantities must align to the row's right edge and names to its left")
assert(not panel.rows[1].count.shown and panel.rows[1].text.point[1] == "LEFT",
    "Headings must use the same vertical alignment and hide the quantity column")
assert(requested[20], "Uncached reagent names must request item metadata")
assert(panel.rows[2].icon.texture == 1020 and panel.rows[2].icon.shown,
    "Uncached names must still display the actual item icon when available")
assert(panel.rows[4].icon.texture == 1010 and not panel.rows[1].icon.shown,
    "Item rows must display their own icons while section headers have none")
local count = #frames
groups = { { [10]=5 }, { [10]=3 }, { [10]=2 }, {}, {} }
panel:Refresh()
assert(panel.rows[2].count.text == "x3" and panel.rows[4].count.text == "x2",
    "Partial inventory must show only its contribution, with the remaining need under Missing")
panel:Refresh()
assert(#frames == count, "Refresh must reuse the frame and rows")
groups = { {}, {}, {}, {}, {} }
panel:Refresh()
assert(panel.frame.shown and not panel.rows[2].shown, "Tracked recipes without item reagents must still show")
assert(not panel.rows[1].icon.shown, "Reusing an item row for a message must clear its icon")
trackedRecipes = {}
Emit("TrackedUpdated"); Flush()
assert(not panel.frame.shown, "Removing the last tracked recipe must hide the panel")
trackedRecrafts = { 456 }
Emit("TrackedUpdated"); Flush()
assert(panel.frame.shown, "A tracked recraft must show the panel")
trackedRecrafts = {}
trackedOrders = true
Emit("TrackedUpdated"); Flush()
assert(panel.frame.shown, "A tracked order must show the panel")
local before = builds
combat = true
panel:Refresh()
assert(not panel.frame.shown and builds == before, "Combat must hide without reading crafting data")
combat = false
restricted = true
panel:Refresh()
assert(not panel.frame.shown and builds == before)
restricted = false
Emit("InstanceResumed"); Flush()
assert(panel.frame.shown)
panel.collapse.scripts.OnClick()
assert(WhatevrProfsDB.reagentTracker.characters["Player-Test"].trackerCollapsed and panel.frame.height == 36 and not panel.scroll.shown and not panel.frame.Bg.shown)
trackedOrders = false
Emit("TrackedUpdated"); Flush()
assert(not panel.frame.shown, "The collapsed panel must also hide when tracking is cleared")
trackedRecipes = { 123 }
Emit("TrackedUpdated"); Flush()
assert(panel.frame.shown and panel.frame.height == 36, "New tracking must restore the saved collapsed state")
panel.collapse.scripts.OnClick()
assert(not WhatevrProfsDB.reagentTracker.characters["Player-Test"].trackerCollapsed and panel.scroll.shown)
panel.dragHandle.scripts.OnDragStop()
assert(WhatevrProfsDB.reagentTracker.characters["Player-Test"].trackerPosition.x == 100 and WhatevrProfsDB.reagentTracker.characters["Player-Test"].trackerPosition.y == -280)
profs.SetReagentTrackerEnabled(false)
panel:Refresh()
assert(not panel.frame.shown)
profs.SetReagentTrackerEnabled(true)
panel:Refresh()
assert(panel.frame.shown)
Emit("Loaded")
assert(#frames == count, "Repeated load callbacks must not create duplicate listeners or panels")

-- WhatevrProfs owns Auctionator requests without touching the quest tracker.
local searches = {}
tinsert = table.insert
Auctionator = { API={ v1={ MultiSearchAdvanced=function(name, terms)
    searches[#searches + 1] = { name=name, terms=terms }
end } } }
C_TradeSkillUI = { GetItemReagentQualityByItemInfo=function() return 3 end }
addon.Util.TblIsEmpty = function(_, t) return next(t) == nil end
AuctionHouseFrame = Frame()
groups = { {}, { [10]=4 }, { [30]=2 }, {}, {} }
panel:Refresh()
assert(panel.searchButton.shown, "Open Auctionator must offer shopping for missing reagents")
panel.searchButton.scripts.OnClick()
assert(#searches == 1 and searches[1].name == "WhatevrProfs")
local term = searches[1].terms[1]
assert(term.searchString == "Reagent 10" and term.quantity == 4 and term.tier == 3 and term.isExact,
    "Bulk shopping must retain the missing quantity, quality, and exact name")
panel.rows[2].scripts.OnClick(panel.rows[2])
assert(#searches == 2 and searches[2].terms[1].searchString == "Reagent 10")
panel.rows[1].scripts.OnClick(panel.rows[1])
assert(#searches == 2, "Section headings must not search")
groups = { {}, { [20]=4 }, { [30]=2 }, {}, {} }
panel:Refresh()
panel.rows[2].scripts.OnClick(panel.rows[2])
assert(#searches == 2, "Uncached item names must not submit invalid searches")
panel.rows[4].scripts.OnClick(panel.rows[4])
assert(#searches == 3 and searches[3].terms[1].searchString == "Reagent 30",
    "Reused rows must search their current item")
panel.searchButton.scripts.OnClick()
assert(#searches == 3, "Bulk shopping must also skip uncached item names")
AuctionHouseFrame:Hide()
panel.events.scripts.OnEvent(nil, "AUCTION_HOUSE_CLOSED"); Flush()
assert(not panel.searchButton.shown)
panel.rows[4].scripts.OnClick(panel.rows[4])
assert(#searches == 3, "Searching must require an open auction house")
AuctionHouseFrame:Show()
combat = true
panel:Search(10, 1)
combat = false
restricted = true
panel:Search(10, 1)
restricted = false
TSM_API = { IsUIVisible=function() return true end }
panel:Search(10, 1)
panel:Refresh()
assert(not panel.searchButton.shown and #searches == 3, "Restricted states and TSM must block searches")
TSM_API = nil
Auctionator = nil
panel:Refresh()
assert(not panel.searchButton.shown, "Auctionator must remain optional")

-- Docking follows the visible work window without replacing the free position.
local savedPosition = WhatevrProfsDB.reagentTracker.characters["Player-Test"].trackerPosition
assert(panel.frame.point[2] == AuctionHouseFrame and panel.frame.point[3] == "TOPRIGHT",
    "The panel must dock to the right of the auction house")
assert(panel.frame.point[4] == 20, "Docking must match Crafting Results' 20-unit gap")
ProfessionsFrame = Frame()
panel.events.scripts.OnEvent(nil, "ADDON_LOADED"); Flush()
assert(panel.anchor == AuctionHouseFrame, "Auction house must take priority if both windows are open")
AuctionHouseFrame:Hide()
AuctionHouseFrame.scripts.OnHide(); Flush()
assert(panel.anchor == ProfessionsFrame and panel.frame.point[2] == ProfessionsFrame,
    "Closing the auction house must dock to an open crafting window")
panel.dragHandle.scripts.OnDragStart()
panel.dragHandle.scripts.OnDragStop()
assert(WhatevrProfsDB.reagentTracker.characters["Player-Test"].trackerPosition == savedPosition, "Dragging while docked must preserve the free position")
ProfessionsFrame:Hide()
ProfessionsFrame.scripts.OnHide(); Flush()
assert(not panel.anchor and panel.frame.point[2] == UIParent
    and panel.frame.point[4] == savedPosition.x and panel.frame.point[5] == savedPosition.y,
    "Closing both windows must restore the saved free position")
ProfessionsFrame:Show()
ProfessionsFrame.scripts.OnShow(); Flush()
assert(panel.anchor == ProfessionsFrame, "Reopening crafting must dock automatically")
ProfessionsFrame.CraftingPage = Frame()
local results = Frame()
results:Hide()
ProfessionsFrame.CraftingPage.CraftingOutputLog = results
panel:Refresh()
assert(panel.frame.width == 220 and panel.content.width == 180,
    "Before Results is resized, Reagents must use its intended 220-unit panel width")
assert(panel.frame.point[1] == "BOTTOMLEFT" and panel.frame.point[2] == ProfessionsFrame
    and panel.frame.point[3] == "BOTTOMRIGHT" and panel.frame.point[4] == 20 and panel.frame.point[5] == 0,
    "Reagents must align its bottom edge beside the main crafting window with the same gap")
results:Show(); results.scripts.OnShow(); Flush()
assert(panel.frame.point[2] == ProfessionsFrame and panel.frame.point[3] == "BOTTOMRIGHT",
    "Opening Results must not move Reagents")
results:SetWidth(236); results.scripts.OnSizeChanged(); Flush()
assert(panel.frame.width == 236 and panel.content.width == 196 and panel.rows[2].width == 196,
    "Results resizing for its scrollbar must resize Reagents and its rows")
assert(panel.frame.point[2] == ProfessionsFrame and panel.frame.point[3] == "BOTTOMRIGHT",
    "Results resizing must not move the Reagents docking point")
results:SetWidth(220); results.scripts.OnSizeChanged(); Flush()
assert(panel.frame.width == 220, "Reagents must also shrink when Results loses its scrollbar")
results:Hide(); results.scripts.OnHide(); Flush()
assert(panel.frame.point[2] == ProfessionsFrame and panel.frame.point[3] == "BOTTOMRIGHT",
    "Closing Results must leave Reagents at the main window's bottom right")
panel.collapse.scripts.OnClick()
assert(panel.anchor == ProfessionsFrame and panel.frame.height == 36, "Collapsed panels must stay docked")
ProfessionsFrame:Hide()
ProfessionsFrame.scripts.OnHide(); Flush()
assert(not panel.anchor, "Collapsed panels must also undock when crafting closes")
panel.collapse.scripts.OnClick()
ProfessionsCustomerOrdersFrame = Frame()
panel.events.scripts.OnEvent(nil, "ADDON_LOADED"); Flush()
assert(panel.anchor == ProfessionsCustomerOrdersFrame, "Customer crafting orders must support docking too")
assert(panel.frame.title=="Reagents","reagent window must be branded and owned by WhatevrProfs")
assert(addon.DB.Account.reagents==true and addon.DB.Char.trackerPosition==nil,"new preferences must not modify TestFlight saved variables")
panel.frame.CloseButton.scripts.OnClick()
assert(not profs.IsReagentTrackerEnabled() and not panel.frame.shown,"close must save the WhatevrProfs enable preference")
profs.ToggleReagentTracker();assert(profs.IsReagentTrackerEnabled(),"WhatevrProfs must reopen the reagent window")
-- Migrate each character's old layout once, without retaining aliases to it.
UnitGUID=function() return "Player-Alt" end
addon.DB.Char={trackerCollapsed=true,trackerPosition={x=42,y=-84}}
panel:Refresh()
local alt=WhatevrProfsDB.reagentTracker.characters["Player-Alt"]
assert(alt.trackerCollapsed and alt.trackerPosition.x==42 and alt.trackerPosition.y==-84,
    "legacy per-character collapse and position must migrate")
addon.DB.Char.trackerPosition.x=99
panel:Refresh()
assert(alt.trackerPosition.x==42,"legacy preferences must import once by value")
UnitGUID=function() return "Player-Test" end
panel:Refresh()
assert(WhatevrProfsDB.reagentTracker.characters["Player-Test"].trackerPosition.x==100,
    "characters must keep separate free-panel positions")
profs.SetReagentTrackerEnabled(false)
addon.DB.Account.reagents=true;panel:Refresh()
assert(not profs.IsReagentTrackerEnabled(),"old backend settings must not override WhatevrProfs preferences")
profs.SetReagentTrackerEnabled(true)
Flush()
local originalFrame=panel.frame
runtime=false;suspend()
local suspendedBuilds=builds
Emit("Loaded");Emit("TrackedUpdated");Emit("Refresh");Flush()
assert(not panel.frame.shown and builds==suspendedBuilds and not next(panel.events.events),
    "disabled module callbacks must not rebuild or re-register reagent events")
runtime=true;resume();Flush()
assert(panel.frame==originalFrame and panel.events.events.BAG_UPDATE_DELAYED and profs.IsReagentTrackerEnabled(),
    "resuming must reuse the reagent window, preserve its preference and restore events")
-- WhatevrProfs must load without TestFlight and attach if it arrives later.
TestFlight=nil
local second={}
assert(loadfile("WhatevrProfs_ReagentTracker.lua"))("WhatevrProfs",second)
local delayed=second.ReagentTracker
delayed.lifecycle.scripts.OnEvent(nil,"ADDON_LOADED","WhatevrProfs")
second.SetReagentTrackerEnabled(true)
assert(not delayed.frame and not delayed.backendAttached,"missing optional backend must not create a window or error")
trackedRecipes={};trackedOrders=false
TestFlight=addon
delayed.lifecycle.scripts.OnEvent(nil,"ADDON_LOADED","TestFlight");Flush()
assert(delayed.backendAttached and not delayed.frame,"late backend must attach without a duplicate or untracked window")
print("WhatevrProfs reagent tracker migration tests passed")
