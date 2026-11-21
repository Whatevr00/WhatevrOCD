-- Currency and item tracker data, event-driven rows, and display settings.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrCurrency_data.lua
-- Seasonal tracker sections, their entries, and their display order.

local _, core = ...

core.CurrencyData = {
  { name="Crests", entries={
    {type="currency",id=3442,labelOverride="Adventurer",color={1.000,0.965,0.620},isCrest=true},
    {type="currency",id=3443,labelOverride="Veteran",color={0.192,1.000,0.000},isCrest=true},
    {type="currency",id=3444,labelOverride="Champion",color={0.000,0.929,1.000},isCrest=true},
    {type="currency",id=3445,labelOverride="Hero",color={0.808,0.373,1.000},isCrest=true},
    {type="currency",id=3446,labelOverride="Myth",color={1.000,0.576,0.121},isCrest=true},
  }},
  { name="Seasonal", entries={
    {type="item",id=269862,labelOverride="Vault Token",color={1.000,0.890,0.486}},
    {type="item",id=274476,labelOverride="Spark",color={0.631,0.949,0.631}},
    {type="item",id=280562,labelOverride="Venomstone",color={0.300,0.700,0.200}},
    {type="currency",id=3418,labelOverride="Bonus Roll",color={1.000,0.396,0.388}},
    {type="currency",id=3465,labelOverride="Catalyst",color={0.949,0.639,0.357}},
  }},
  { name="World", entries={
    {type="currency",id=3316,labelOverride="Voidlight",color={0.196,0.384,0.886}},
    {type="currency",id=3392,labelOverride="Anguish",color={0.914,0.212,0.212}},
    {type="currency",id=3400,labelOverride="Void Sample",color={0.686,0.373,0.949}},
    {type="currency",id=3405,labelOverride="Field Accolade",color={0.898,1.000,0.784}},
    {type="currency",id=3376,labelOverride="DunDun",color={0.729,0.965,0.298}},
    {type="currency",id=3377,labelOverride="Abundance",color={0.141,0.749,0.580}},
    {type="item",id=245345,labelOverride="Fused Vitality",color={0.631,0.949,0.631}},
  }},
  { name="Delve", entries={
    {type="currency",id=3310,labelOverride="Coffer Keys",color={0.898,1.000,0.784},isCofferKeys=true},
    {type="currency",id=3028,labelOverride="Bountiful Keys",color={1.000,0.890,0.486}},
    {type="currency",id=3356,labelOverride="Untainted Mana",color={0.812,0.686,0.980}},
  }},
  { name="Moxie", entries={
    {type="currency",id=3262,labelOverride="Jewelcrafting",color={0.898,0.357,0.659},professionSkillLine=755},
    {type="currency",id=3266,labelOverride="Tailoring",color={0.898,0.357,0.659},professionSkillLine=197},
    {type="currency",id=3258,labelOverride="Enchanting",color={0.898,0.357,0.659},professionSkillLine=333},
    {type="currency",id=3256,labelOverride="Alchemy",color={0.898,0.357,0.659},professionSkillLine=171},
    {type="currency",id=3261,labelOverride="Inscription",color={0.898,0.357,0.659},professionSkillLine=773},
    {type="currency",id=3257,labelOverride="Blacksmithing",color={0.898,0.357,0.659},professionSkillLine=164},
    {type="currency",id=3263,labelOverride="Leatherworking",color={0.898,0.357,0.659},professionSkillLine=165},
    {type="currency",id=3259,labelOverride="Engineering",color={0.898,0.357,0.659},professionSkillLine=202},
    {type="currency",id=3264,labelOverride="Mining",color={0.898,0.357,0.659},professionSkillLine=186},
    {type="currency",id=3260,labelOverride="Herbalism",color={0.898,0.357,0.659},professionSkillLine=182},
    {type="currency",id=3265,labelOverride="Skinning",color={0.898,0.357,0.659},professionSkillLine=393},
  }},
}
-- END FEATURE: WhatevrCurrency_data.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrCurrency.lua
-- Display selected currencies and items above the bag bar.
local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
core:RegisterDatabaseRootKey("character", "currency")

local TRACKER_NAME, GAP, SECTION_GAP, ICON_SIZE = "WhatevrOCDCurrencyAnchor", -2, 14, 34
local GROW_UP, FADE_SECONDS = true, 0.40
local AUTOMATIC, SHOWN, HIDDEN = "automatic", "shown", "hidden"

local SECTIONS = assert(core.CurrencyData, "WhatevrCurrency_data.lua must load before WhatevrCurrency.lua")

local ENTRIES, ENTRY_KEYS, CURRENCY_ENTRIES, ITEM_ENTRIES = {}, {}, {}, {}
local ENTRY_BY_CURRENCY_ID, ENTRY_BY_ITEM_ID = {}, {}
for sectionIndex, section in ipairs(SECTIONS) do
  for entryIndex, entry in ipairs(section.entries) do
    entry.section, entry.sectionIndex, entry.entryIndex = section, sectionIndex, entryIndex
    entry.key, entry.isMoxie = entry.type..":"..entry.id, section.name == "Moxie"
    entry.state = {name=entry.labelOverride or "Unknown",icon=134400,quantity=0}
    ENTRIES[#ENTRIES+1] = entry
    ENTRY_KEYS[entry.key] = true
    if entry.type == "item" then
      ITEM_ENTRIES[#ITEM_ENTRIES+1], ENTRY_BY_ITEM_ID[entry.id] = entry, entry
    else
      CURRENCY_ENTRIES[#CURRENCY_ENTRIES+1], ENTRY_BY_CURRENCY_ID[entry.id] = entry, entry
    end
  end
end

-- Normalize and migrate the character's tracker preferences.
local currencyDB
local function InitializeDatabase()
  WhatevrOCDCharDB = WhatevrOCDCharDB or {}
  WhatevrOCDCharDB.currency = type(WhatevrOCDCharDB.currency)=="table" and WhatevrOCDCharDB.currency or {}
  local db = WhatevrOCDCharDB.currency
  db.entries, db.general = type(db.entries)=="table" and db.entries or {}, type(db.general)=="table" and db.general or {}
  currencyDB = db
  if type(db.general.debugShowAll) ~= "boolean" then db.general.debugShowAll = false end
  if type(db.general.showTooltip) ~= "boolean" then db.general.showTooltip = true end
  if type(db.general.clickOpenCurrency) ~= "boolean" then db.general.clickOpenCurrency = true end
  core:PruneDatabaseTable(db.general, {
    debugShowAll=true,
    showTooltip=true,
    clickOpenCurrency=true,
  })
  for key in pairs(db.entries) do
    if not ENTRY_KEYS[key] then db.entries[key] = nil end
  end
  for _, entry in ipairs(ENTRIES) do
    local cfg = db.entries[entry.key]
    if type(cfg) ~= "table" then cfg={}; db.entries[entry.key]=cfg end
    if type(cfg.enabled) ~= "boolean" then cfg.enabled=true end
    if entry.isCrest then cfg.crestMin=math.max(0,math.min(100,math.floor(tonumber(cfg.crestMin) or 0))) else cfg.crestMin=nil end
    if entry.isMoxie then if type(cfg.moxieMin600)~="boolean" then cfg.moxieMin600=false end else cfg.moxieMin600=nil end
    if entry.isCofferKeys then if type(cfg.cofferMin100)~="boolean" then cfg.cofferMin100=false end else cfg.cofferMin100=nil end
    cfg.crestMin45, cfg.min = nil, nil
    core:PruneDatabaseTable(cfg, {
      enabled=true,
      crestMin=entry.isCrest,
      moxieMin600=entry.isMoxie,
      cofferMin100=entry.isCofferKeys,
    })
  end
  core:PruneDatabaseTable(db, { entries=true, general=true })
end
local function GetGeneralConfig() return currencyDB.general end
local function GetEntryConfig(entry) return currencyDB.entries[entry.key] end

-- Cache entry metadata, quantities, and profession visibility.
local TryMethod = assert(core.SafeMethod, "WhatevrOCD safe method helper must load first")
local SafeCall = assert(core.SafeCallValues, "WhatevrOCD safe value helpers must load first")
local SafeField = assert(core.SafeFieldValue, "WhatevrOCD safe value helpers must load first")

local professionSkillLines = {}
local function RefreshProfessions()
  local refreshed = {}
  local first, second, archaeology, fishing, cooking = SafeCall(GetProfessions)
  local slots = {first, second, archaeology, fishing, cooking}
  for index=1,5 do
    local slot = slots[index]
    if slot then
      local _,_,_,_,_,_,skillLine = SafeCall(GetProfessionInfo, slot)
      if type(skillLine) == "number" then refreshed[skillLine]=true end
    end
  end
  wipe(professionSkillLines)
  for skillLine in pairs(refreshed) do professionSkillLines[skillLine] = true end
end
local function RefreshMetadata(entry)
  local state = entry.state
  if entry.type == "item" then
    local itemName = entry.labelOverride
      or SafeCall(C_Item and C_Item.GetItemNameByID, entry.id)
      or SafeCall(C_Item and C_Item.GetItemInfo, entry.id)
    local itemIcon = SafeCall(C_Item and C_Item.GetItemIconByID, entry.id)
    if type(itemName) == "string" and itemName ~= "" then state.name = itemName end
    if type(itemIcon) == "number" then state.icon = itemIcon end
    if state.icon==134400 then SafeCall(C_Item and C_Item.RequestLoadItemDataByID, entry.id) end
  else
    local info = SafeCall(C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo, entry.id)
    local name, icon = SafeField(info, "name"), SafeField(info, "iconFileID")
    if entry.labelOverride then state.name = entry.labelOverride
    elseif type(name) == "string" and name ~= "" then state.name = name end
    if type(icon) == "number" then state.icon = icon end
  end
end
local function RefreshEntry(operation, entry, callback)
  return core:RunProtected("currency." .. operation .. "." .. entry.key,
    "Currency " .. operation .. " for " .. entry.key, callback)
end
local function RefreshAllMetadata()
  for _,entry in ipairs(ENTRIES) do
    RefreshEntry("metadata", entry, function() RefreshMetadata(entry) end)
  end
end
local function RefreshCurrency(entry)
  RefreshEntry("quantity", entry, function()
    local info = SafeCall(C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo, entry.id)
    local quantity, name, icon = SafeField(info, "quantity"), SafeField(info, "name"), SafeField(info, "iconFileID")
    if type(quantity) == "number" then entry.state.quantity = quantity end
    if not entry.labelOverride and type(name) == "string" and name ~= "" then entry.state.name = name end
    if type(icon) == "number" then entry.state.icon = icon end
  end)
end
local function RefreshCurrencies(currencyID)
  local target = currencyID and ENTRY_BY_CURRENCY_ID[currencyID]
  if currencyID then
    if target then RefreshCurrency(target) end
    return
  end
  for _,entry in ipairs(CURRENCY_ENTRIES) do RefreshCurrency(entry) end
end
local function RefreshItem(entry)
  RefreshEntry("quantity", entry, function()
    local quantity = SafeCall(C_Item and C_Item.GetItemCount, entry.id, true)
    if type(quantity) == "number" then entry.state.quantity = quantity end
  end)
end
local function RefreshItems(itemID)
  local target=itemID and ENTRY_BY_ITEM_ID[itemID]
  if itemID then
    if target then RefreshItem(target) end
    return
  end
  for _,entry in ipairs(ITEM_ENTRIES) do RefreshItem(entry) end
end

-- Create the tracker anchor and its display rows.
local tracker, MasqueGroup, nameFont, valueFont
local masqueActive=false
local function CreateTracker()
  if tracker then return end
  local masqueRead,masque=pcall(function() return _G.LibStub and _G.LibStub("Masque",true) or nil end)
  masque=masqueRead and masque or nil
  local groupCreated,newMasqueGroup=TryMethod(masque,"Group","WhatevrOCD","Currency")
  newMasqueGroup=groupCreated and newMasqueGroup or nil
  local fontPath=_G.STANDARD_TEXT_FONT or select(1,GameFontHighlight:GetFont())
  local newNameFont=CreateFont("WhatevrCurrencyFont12"); newNameFont:SetFont(fontPath,12,"OUTLINE")
  local newValueFont=CreateFont("WhatevrCurrencyFont16"); newValueFont:SetFont(fontPath,16,"OUTLINE")
  local candidate=CreateFrame("Frame",TRACKER_NAME,UIParent)
  candidate:SetSize(300,220); candidate:EnableMouse(false); candidate:Hide()
  MasqueGroup,nameFont,valueFont,tracker=newMasqueGroup,newNameFont,newValueFont,candidate
  masqueActive=MasqueGroup~=nil
end
local function AnchorTracker()
  local backpack=_G.MainMenuBarBackpackButton
  local bagBar=backpack and backpack:GetParent()
  if not bagBar then return false end
  tracker:ClearAllPoints(); tracker:SetPoint("BOTTOMRIGHT",bagBar,"TOPRIGHT",0,20); return true
end
local function EnsureFrameFades()
  if tracker.fadeOutGroup then return end
  local out=tracker:CreateAnimationGroup(); local outA=out:CreateAnimation("Alpha")
  outA:SetFromAlpha(1); outA:SetToAlpha(0); outA:SetDuration(FADE_SECONDS); outA:SetSmoothing("IN_OUT")
  out:SetScript("OnFinished",function() tracker:SetAlpha(1); tracker:Hide() end); tracker.fadeOutGroup=out
  local inc=tracker:CreateAnimationGroup(); local inA=inc:CreateAnimation("Alpha")
  inA:SetFromAlpha(0); inA:SetToAlpha(1); inA:SetDuration(FADE_SECONDS); inA:SetSmoothing("IN_OUT")
  inc:SetScript("OnPlay",function() tracker:SetAlpha(0); tracker:Show() end)
  inc:SetScript("OnFinished",function() tracker:SetAlpha(1) end); tracker.fadeInGroup=inc
end
local function ShowInstant() EnsureFrameFades(); tracker.fadeOutGroup:Stop(); tracker.fadeInGroup:Stop(); tracker:SetAlpha(1); tracker:Show() end
local function FadeIn() EnsureFrameFades(); tracker.fadeOutGroup:Stop(); tracker.fadeInGroup:Stop(); tracker.fadeInGroup:Play() end
local function FadeOut() EnsureFrameFades(); tracker.fadeInGroup:Stop(); tracker.fadeOutGroup:Stop(); tracker.fadeOutGroup:Play() end

-- Reuse rows by entry key and coordinate their visibility fades.
local rowsByKey, renderedOrder, renderedKeys = {}, {}, {}
local activeRowFades=0
local QueueUpdate
local OpenSettingsPage
local function PrepareRowFade(row)
  if row.fadeGroup then return end
  local group=row:CreateAnimationGroup(); local animation=group:CreateAnimation("Alpha")
  animation:SetFromAlpha(1); animation:SetToAlpha(0); animation:SetDuration(FADE_SECONDS); animation:SetSmoothing("IN_OUT")
  group:SetScript("OnFinished",function()
    if not row.isFading then return end
    row.isFading=false; activeRowFades=math.max(0,activeRowFades-1); row:SetAlpha(1)
    if not row.desiredVisible then row:Hide() end
    if activeRowFades==0 then QueueUpdate("render") end
  end)
  row.fadeGroup=group
end
local function StartRowFade(row)
  if not row or not row:IsShown() or row.isFading then return end
  PrepareRowFade(row); row.fadeGroup:Stop(); row.isFading=true; activeRowFades=activeRowFades+1; row.fadeGroup:Play()
end
local function CancelRowFade(row)
  if not row or not row.isFading then return end
  row.isFading=false; activeRowFades=math.max(0,activeRowFades-1); row.fadeGroup:Stop(); row:SetAlpha(1)
end
local function CreateRow(entry)
  local row=CreateFrame("Frame",nil,tracker); row:SetSize(260,ICON_SIZE+8); row.entry=entry
  local button=CreateFrame("Button",nil,row); button:SetSize(ICON_SIZE,ICON_SIZE); button:SetPoint("RIGHT"); button:RegisterForClicks("LeftButtonUp"); row.button=button
  local icon=button:CreateTexture(nil,"ARTWORK"); icon:SetAllPoints(button); icon:SetTexCoord(0.07,0.93,0.07,0.93); row.icon=icon
  local normal=button:CreateTexture(nil,"BACKGROUND"); normal:SetAllPoints(button); normal:SetColorTexture(0,0,0,0); button:SetNormalTexture(normal)
  local name=row:CreateFontString(nil,"OVERLAY"); name:SetFontObject(nameFont); name:SetJustifyH("RIGHT"); name:SetPoint("RIGHT",button,"LEFT",-10,8); name:SetWidth(220); name:SetShadowColor(0,0,0,1); name:SetShadowOffset(1,-1); row.name=name
  local value=row:CreateFontString(nil,"OVERLAY"); value:SetFontObject(valueFont); value:SetJustifyH("RIGHT"); value:SetPoint("RIGHT",button,"LEFT",-10,-8); value:SetWidth(220); value:SetShadowColor(0,0,0,1); value:SetShadowOffset(1,-1); row.value=value
  button:SetScript("OnEnter",function(self)
    if GetGeneralConfig().showTooltip==false then return end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    if entry.type=="item" then
      if GameTooltip.SetItemByID then GameTooltip:SetItemByID(entry.id) else GameTooltip:SetText(entry.state.name) end
    elseif not (GameTooltip.SetCurrencyByID and pcall(GameTooltip.SetCurrencyByID,GameTooltip,entry.id)) then GameTooltip:SetText(entry.state.name) end
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave",function() GameTooltip:Hide() end)
  button:SetScript("OnClick",function()
    if IsShiftKeyDown() then GameTooltip:Hide(); OpenSettingsPage(); return end
    if entry.type=="currency" and GetGeneralConfig().clickOpenCurrency~=false and type(ToggleCharacter)=="function" then ToggleCharacter("TokenFrame") end
  end)
  if masqueActive then TryMethod(MasqueGroup,"AddButton",button,{Icon=icon,Normal=normal},"Action") end
  rowsByKey[entry.key]=row; return row
end
local function GetRow(entry) return rowsByKey[entry.key] or CreateRow(entry) end

-- Resolve automatic, always shown, and hidden display modes.
local visibilityMode, visibilityRestingState, lastShouldShow = AUTOMATIC
local function ShouldShowTracker()
  local resting=IsResting()
  if visibilityMode~=AUTOMATIC and visibilityRestingState~=resting then visibilityMode,visibilityRestingState=AUTOMATIC,nil end
  if visibilityMode==SHOWN then return true end
  if visibilityMode==HIDDEN then return false end
  return resting
end
local function ShouldDisplayEntry(entry,quantity,cfg,context)
  local debugCurrency=context.debugShowAll and entry.type=="currency"
  if cfg.enabled==false and not debugCurrency then return false end
  if debugCurrency then return true end
  if quantity<=0 then return false end
  if entry.isCrest and (cfg.crestMin or 0)>0 and quantity<cfg.crestMin then return false end
  if entry.professionSkillLine and not context.professions[entry.professionSkillLine] then return false end
  if entry.isMoxie and cfg.moxieMin600==true and quantity<600 then return false end
  if entry.isCofferKeys and cfg.cofferMin100==true and quantity<100 then return false end
  return true
end
local visibleEntries={}
local function BuildVisibleEntries()
  wipe(visibleEntries)
  local context={debugShowAll=GetGeneralConfig().debugShowAll==true,professions=professionSkillLines}
  for _,entry in ipairs(ENTRIES) do
    if ShouldDisplayEntry(entry,entry.state.quantity,GetEntryConfig(entry),context) then visibleEntries[#visibleEntries+1]=entry end
  end
  return visibleEntries
end
local function SameOrder(entries)
  if #entries~=#renderedOrder then return false end
  for index,entry in ipairs(entries) do if renderedOrder[index]~=entry.key then return false end end
  return true
end
local function LayoutRows(entries)
  for index,entry in ipairs(entries) do
    local row=GetRow(entry); row:ClearAllPoints()
    if index==1 then local point=GROW_UP and "BOTTOMRIGHT" or "TOPRIGHT"; row:SetPoint(point,tracker,point,0,0)
    else
      local previous=entries[index-1]; local previousRow=GetRow(previous); local extra=previous.section~=entry.section and SECTION_GAP or 0
      if GROW_UP then row:SetPoint("BOTTOMRIGHT",previousRow,"TOPRIGHT",0,GAP+extra) else row:SetPoint("TOPRIGHT",previousRow,"BOTTOMRIGHT",0,-(GAP+extra)) end
    end
  end
end
local function RenderRows()
  local entries=BuildVisibleEntries(); local desired={}
  for _,entry in ipairs(entries) do desired[entry.key]=true; local row=rowsByKey[entry.key]; if row then row.desiredVisible=true; CancelRowFade(row) end end
  for key in pairs(renderedKeys) do if not desired[key] then local row=rowsByKey[key]; if row then row.desiredVisible=false; StartRowFade(row) end end end
  if activeRowFades>0 then return end
  local layoutChanged=not SameOrder(entries); if layoutChanged then LayoutRows(entries) end
  local skinDirty=false
  for _,entry in ipairs(entries) do
    local row,state=GetRow(entry),entry.state; row.desiredVisible=true
    if row.lastIcon~=state.icon then row.lastIcon=state.icon; row.icon:SetTexture(state.icon); skinDirty=true end
    if row.lastName~=state.name then row.lastName=state.name; row.name:SetText(state.name) end
    if row.lastQuantity~=state.quantity then row.lastQuantity=state.quantity; row.value:SetText(state.quantity) end
    if row.lastColor~=entry.color then row.lastColor=entry.color; row.value:SetTextColor(entry.color[1],entry.color[2],entry.color[3]) end
    if not row:IsShown() then row:Show() end
  end
  for key,row in pairs(rowsByKey) do if not desired[key] and not row.isFading then row.desiredVisible=false; row:SetAlpha(1); row:Hide() end end
  if masqueActive and (layoutChanged or skinDirty) then TryMethod(MasqueGroup,"ReSkin",true) end
  wipe(renderedKeys); wipe(renderedOrder)
  for index,entry in ipairs(entries) do renderedKeys[entry.key]=true; renderedOrder[index]=entry.key end
end
local function UpdateVisibility()
  local shouldShow=ShouldShowTracker()
  if lastShouldShow==nil then lastShouldShow=shouldShow; if shouldShow then ShowInstant() else tracker:Hide() end
  elseif shouldShow~=lastShouldShow then lastShouldShow=shouldShow; if shouldShow then FadeIn() else FadeOut() end end
  return shouldShow
end

-- Mark only the data affected by each event for the next refresh.
local dirty = {}
local queuedCurrencyIDs, queuedItemIDs = {}, {}
local refreshAllCurrencies, refreshAllItems = false, false
local inventoryUpdatePending, runtimeEnabled = false, false
local itemsStale = false
local runtimeEvents
local slashRegistered = false
local inventoryListenerRegistered = false
local function FlushUpdates()
  if not runtimeEnabled then
    wipe(dirty); wipe(queuedCurrencyIDs); wipe(queuedItemIDs); refreshAllCurrencies,refreshAllItems=false,false
    return
  end
  local shouldShow=ShouldShowTracker()
  if dirty.metadata then RefreshAllMetadata() end
  if dirty.full or dirty.professions then RefreshProfessions() end
  if dirty.full or dirty.currencies then
    if dirty.full or refreshAllCurrencies then RefreshCurrencies()
    else for currencyID in pairs(queuedCurrencyIDs) do RefreshCurrencies(currencyID) end end
  end
  if dirty.full or dirty.items then
    if shouldShow then
      if dirty.full or refreshAllItems or itemsStale then RefreshItems()
      else for itemID in pairs(queuedItemIDs) do RefreshItems(itemID) end end
      itemsStale=false
    else
      itemsStale=true
    end
  elseif shouldShow and itemsStale then
    RefreshItems()
    itemsStale=false
  end
  wipe(dirty)
  wipe(queuedCurrencyIDs); wipe(queuedItemIDs)
  refreshAllCurrencies, refreshAllItems = false, false
  if UpdateVisibility() then RenderRows() end
end
function QueueUpdate(kind,id)
  kind = kind or "render"
  if not runtimeEnabled then return end
  if kind=="currencies" and id and not ENTRY_BY_CURRENCY_ID[id] then return end
  if kind=="items" and id and not ENTRY_BY_ITEM_ID[id] then return end
  dirty[kind] = true
  if kind=="currencies" then
    if not id then refreshAllCurrencies=true
    else queuedCurrencyIDs[id]=true end
  elseif kind=="items" then
    if not id then refreshAllItems=true
    else queuedItemIDs[id]=true end
  end
  core:Defer("currency.refresh", 0.05, FlushUpdates, "currency")
end
local anchorRetries=0
local function AnchorWhenReady()
  if not runtimeEnabled then anchorRetries=0; return end
  if AnchorTracker() then anchorRetries=0; return end
  if anchorRetries>=10 then return end
  anchorRetries=anchorRetries+1
  core:Defer("currency.anchor", 0.10, AnchorWhenReady, "currency")
end
local function HandleEvent(_,event,...)
  if event=="PLAYER_ENTERING_WORLD" then AnchorWhenReady(); QueueUpdate("full")
  elseif event=="PLAYER_UPDATE_RESTING" then QueueUpdate("visibility")
  elseif event=="CURRENCY_DISPLAY_UPDATE" then local id=...; QueueUpdate("currencies",type(id)=="number" and id or nil)
  elseif event=="BAG_UPDATE_DELAYED" then
    if core.IsInventoryBatchActive and core:IsInventoryBatchActive() then inventoryUpdatePending=true
    elseif ShouldShowTracker() then QueueUpdate("items")
    else itemsStale=true end
  elseif event=="SKILL_LINES_CHANGED" then QueueUpdate("professions")
  elseif event=="ITEM_DATA_LOAD_RESULT" then
    local itemID,succeeded=...; local entry=ENTRY_BY_ITEM_ID[itemID]
    if succeeded and entry then RefreshMetadata(entry); QueueUpdate("render") end
  end
end
local function ProtectedHandleEvent(frame,event,...)
  local arguments={ n=select("#",...), ... }
  core:RunProtected("currency.event." .. tostring(event),"Currency event '" .. tostring(event) .. "'",function()
    HandleEvent(frame,event,(unpack or table.unpack)(arguments,1,arguments.n))
  end)
end
local function HandleInventoryBatch(active)
  if not active and inventoryUpdatePending then
    inventoryUpdatePending=false
    if runtimeEnabled then
      if ShouldShowTracker() then QueueUpdate("items") else itemsStale=true end
    end
  end
end

-- Expose tracker preferences to the options section below.
local shared={sections=SECTIONS,GetGeneralConfig=GetGeneralConfig,GetEntryConfig=GetEntryConfig}
core.CurrencyShared=shared
function shared.GetEntrySettingLabel(entry) return string.format("|T%d:14:14:0:0|t %s",entry.state.icon or 134400,entry.labelOverride or entry.state.name) end
function shared.RequestRefresh() QueueUpdate("filters") end
function OpenSettingsPage()
  if type(shared.InitializeSettings)=="function" then
    core:TryOptionalRegistration("settings.currency", shared.InitializeSettings, 20)
  end
  if shared.settingsCategoryID and Settings and Settings.OpenToCategory then Settings.OpenToCategory(shared.settingsCategoryID) end
end
local function SetVisibilityMode(mode) visibilityMode=mode; visibilityRestingState=mode==AUTOMATIC and nil or IsResting(); QueueUpdate("visibility") end
local function Trim(text) return (text or ""):gsub("^%s+",""):gsub("%s+$","") end
local function PrintStatus()
  local labels={[AUTOMATIC]="Automatic visibility",[SHOWN]="Shown until resting state changes",[HIDDEN]="Hidden until resting state changes"}
  core:Print(labels[visibilityMode], "Currency")
end
local function HandleSlash(message)
  local namespace,command=Trim((message or ""):lower()):match("^(%S+)%s*(.-)$")
  if namespace~="currency" then return end
  if command=="" then OpenSettingsPage(); return
  elseif command=="show" then SetVisibilityMode(SHOWN)
  elseif command=="hide" then SetVisibilityMode(HIDDEN)
  elseif command=="auto" then SetVisibilityMode(AUTOMATIC)
  elseif command=="toggle" then SetVisibilityMode(ShouldShowTracker() and HIDDEN or SHOWN)
  else return end
  PrintStatus()
end

local module={id="currency",name="Currency",description="Shows selected currencies and items beside the bag bar while resting.",defaultEnabled=true}
function module:OnEnable()
  if runtimeEnabled then return end
  runtimeEnabled=true
  InitializeDatabase(); RefreshAllMetadata(); CreateTracker()
  if type(shared.InitializeSettings)=="function" then
    core:TryOptionalRegistration("settings.currency", shared.InitializeSettings, 20)
  end
  runtimeEvents = runtimeEvents or CreateFrame("Frame")
  for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_UPDATE_RESTING","CURRENCY_DISPLAY_UPDATE","BAG_UPDATE_DELAYED","SKILL_LINES_CHANGED","ITEM_DATA_LOAD_RESULT"}) do runtimeEvents:RegisterEvent(event) end
  runtimeEvents:SetScript("OnEvent",ProtectedHandleEvent)
  if not inventoryListenerRegistered then
    inventoryListenerRegistered = core:RegisterInventoryBatchListener("currency", HandleInventoryBatch) == true
  end
  if not slashRegistered and type(core.RegisterSlashSubcommand)=="function" then
    slashRegistered = core:RegisterSlashSubcommand("currency",HandleSlash) == true
  end
  lastShouldShow=nil
  AnchorWhenReady()
  QueueUpdate("full")
end
function module:OnDisable()
  runtimeEnabled=false; inventoryUpdatePending=false; anchorRetries=0
  core:CancelDeferredOwner("currency")
  wipe(dirty); wipe(queuedCurrencyIDs); wipe(queuedItemIDs); refreshAllCurrencies,refreshAllItems=false,false
  for _,row in pairs(rowsByKey) do CancelRowFade(row) end
  lastShouldShow=nil
  itemsStale=true
  if runtimeEvents then runtimeEvents:UnregisterAllEvents(); runtimeEvents:SetScript("OnEvent",nil) end
  if inventoryListenerRegistered then
    inventoryListenerRegistered = not core:UnregisterInventoryBatchListener("currency", HandleInventoryBatch)
  end
  if tracker then
    if tracker.fadeInGroup then tracker.fadeInGroup:Stop() end
    if tracker.fadeOutGroup then tracker.fadeOutGroup:Stop() end
    tracker:Hide()
  end
  if slashRegistered then slashRegistered = not core:UnregisterSlashSubcommand("currency", HandleSlash) end
end
core:RegisterModule(module.id,module)
-- END FEATURE: WhatevrCurrency.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrCurrency_options.lua
-- Register currency tracker controls through the addon's settings registry.

local _, core = ...
local Settings = core.SettingsAPI or setmetatable({}, { __index=function(_, key) return _G.Settings and _G.Settings[key] end })
local SettingsPanel = core.SettingsPanel or SettingsPanel
local shared = assert(core.CurrencyShared, "WhatevrCurrency.lua must load before its options file")
local SettingsHelpers = core.SettingsHelpers

local settingsCategory

local function MakeSettingID(prefix, entry)
  local entryType = entry.type == "item" and "ITEM" or "CURR"
  return string.format("WC_%s_%s_%d", prefix, entryType, entry.id)
end

local function AddBooleanSetting(category, settingID, label, defaultValue, getter, setter, tooltip)
  SettingsHelpers:AddCheckbox(category, settingID, label, defaultValue, getter, setter, tooltip)
end

local function AddEntryControls(category, entry)
  AddBooleanSetting(
    category,
    MakeSettingID("ENABLED", entry),
    shared.GetEntrySettingLabel(entry),
    true,
    function() return shared.GetEntryConfig(entry).enabled ~= false end,
    function(value)
      shared.GetEntryConfig(entry).enabled = value == true
      shared.RequestRefresh()
    end,
    "Enable or disable this entry."
  )

  if entry.isMoxie then
    AddBooleanSetting(
      category,
      MakeSettingID("MOXIE_MIN_600", entry),
      "        Only display if 600+",
      false,
      function() return shared.GetEntryConfig(entry).moxieMin600 == true end,
      function(value)
        shared.GetEntryConfig(entry).moxieMin600 = value == true
        shared.RequestRefresh()
      end,
      "Only show this Moxie currency when it is 600 or higher."
    )
  end

  if entry.isCofferKeys then
    AddBooleanSetting(
      category,
      MakeSettingID("COFFER_MIN_100", entry),
      "        Only display if 100+",
      false,
      function() return shared.GetEntryConfig(entry).cofferMin100 == true end,
      function(value)
        shared.GetEntryConfig(entry).cofferMin100 = value == true
        shared.RequestRefresh()
      end,
      "Only show Coffer Keys when the quantity is 100 or higher."
    )
  end

  if entry.isCrest and Settings.CreateSlider and Settings.CreateSliderOptions then
    local setting = SettingsHelpers:RegisterProxy(
      category,
      MakeSettingID("MIN", entry),
      Settings.VarType.Number,
      "        Minimum to Display:",
      0,
      function() return shared.GetEntryConfig(entry).crestMin or 0 end,
      function(value)
        shared.GetEntryConfig(entry).crestMin = math.max(0, math.min(100, math.floor(tonumber(value) or 0)))
        shared.RequestRefresh()
      end
    )
    local options = Settings.CreateSliderOptions(0, 100, 1)
    if options and options.SetLabelFormatter and MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
      options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
        return tostring(math.floor((value or 0) + 0.5))
      end)
    end
    if options then
      Settings.CreateSlider(category, setting, options, "0 disables minimum. Crest shows only when quantity is at least this value.")
    end
  end
end

function shared.InitializeSettings()
  if settingsCategory then return true end
  if not SettingsHelpers:CanRegister(
      "RegisterVerticalLayoutSubcategory", "RegisterProxySetting", "CreateCheckbox",
      "CreateSlider", "CreateSliderOptions", "RegisterAddOnCategory"
    )
    or not SettingsPanel
    or not SettingsPanel.GetLayout then
    return false
  end

  local rootCategory = core.GetRootCategory and core:GetRootCategory()
  if not rootCategory then return false end

  local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, "Currency")

  SettingsHelpers:AddHeader(category, "General")
  AddBooleanSetting(
    category,
    "WC_GENERAL_DEBUG_SHOW_ALL",
    "Show zero-quantity currencies",
    false,
    function() return shared.GetGeneralConfig().debugShowAll == true end,
    function(value)
      shared.GetGeneralConfig().debugShowAll = value == true
      shared.RequestRefresh()
    end,
    "Show all currencies even when they are 0."
  )
  AddBooleanSetting(
    category,
    "WC_GENERAL_SHOW_TOOLTIP",
    "Show icon tooltip on hover",
    true,
    function() return shared.GetGeneralConfig().showTooltip ~= false end,
    function(value) shared.GetGeneralConfig().showTooltip = value == true end,
    "Show a tooltip when hovering an icon."
  )
  AddBooleanSetting(
    category,
    "WC_GENERAL_CLICK_OPEN_CURRENCY",
    "Open currency tab when clicked",
    true,
    function() return shared.GetGeneralConfig().clickOpenCurrency ~= false end,
    function(value) shared.GetGeneralConfig().clickOpenCurrency = value == true end,
    "Clicking a currency icon opens the currency pane."
  )

  for _, section in ipairs(shared.sections) do
    SettingsHelpers:AddHeader(category, section.name)
    for _, entry in ipairs(section.entries) do
      AddEntryControls(category, entry)
    end
  end

  Settings.RegisterAddOnCategory(category)
  settingsCategory = category
  shared.settingsCategoryID = category:GetID()
  return true
end
-- END FEATURE: WhatevrCurrency_options.lua
  end
  InitializeFeature(...)
end
