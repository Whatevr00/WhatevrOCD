-- Automate configured interactions, merchant confirmations, keystone insertion, and destroy dialogs.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrAutomation.lua
local _, core = ...
local Unpack = unpack or table.unpack
local domains = assert(core.FeatureDomains, "WhatevrFeatureDomains.lua must load first")

local DEFAULTS = {
  autoAcceptInvites = false,
  autoConfirmRoles = false,
  autoGossip = false,
  autoConfirmDecorPurchases = false,
  autoConfirmHighCostPurchases = true,
  autoConfirmTradeTimerRemoval = true,
  fillDeleteConfirmation = true,
  autoNeedCollectibles = false,
  autoConfirmBindLoot = false,
  autoCombatLog = false,
  autoInsertKeystone = true,
  closeBagsOnKeystone = true,
}

domains:RegisterDomain("automation", "automation", DEFAULTS)

local eventFrame = CreateFrame("Frame")
local processedRolls = {}
local hooksInstalled = false
local gossipSerial = 0

local EXCLUDED_GOSSIP_NPCS = { [155261] = true, [155264] = true, [155270] = true, [155346] = true }
local OPTION_ONE_NPCS = { [93188] = true, [96782] = true, [97004] = true, [138708] = true, [135614] = true, [131287] = true, [138097] = true, [57850] = true }
local OPTION_TWO_NPCS = { [35004] = true, [35005] = true, [35642] = true }

local function Enabled(key)
  return domains:IsEnabled("automation", key)
end

local function GetGossipNPCID()
  local guid = core.SafeCallValues(UnitGUID, "npc") or core.SafeCallValues(UnitGUID, "target")
  if type(guid) ~= "string" then return end
  return tonumber(guid:match("%-([^-]+)%-[^-]+$"))
end

local function SelectOption(index)
  local options = C_GossipInfo and C_GossipInfo.GetOptions and C_GossipInfo.GetOptions()
  local option = options and options[index]
  if not option then return end
  if C_GossipInfo.SelectOption and option.gossipOptionID then C_GossipInfo.SelectOption(option.gossipOptionID)
  elseif SelectGossipOption then SelectGossipOption(index) end
end

local function HandleGossip()
  if not Enabled("autoGossip") or IsModifierKeyDown() or not C_GossipInfo then return end
  local npcID = GetGossipNPCID()
  -- Leave historian menus to Auto Quest, which selects only recognized quiz answers.
  if core.AnniversaryQuiz and core.AnniversaryQuiz:IsQuizNPC(npcID) then return end
  if npcID and EXCLUDED_GOSSIP_NPCS[npcID] then return end
  if npcID == 18537 then
    local quests = C_GossipInfo.GetAvailableQuests and C_GossipInfo.GetAvailableQuests() or {}
    local quest = quests[2]
    if quest and quest.questID and C_GossipInfo.SelectAvailableQuest then C_GossipInfo.SelectAvailableQuest(quest.questID)
    elseif SelectGossipAvailableQuest then SelectGossipAvailableQuest(2) end
    return
  end
  local available = C_GossipInfo.GetNumAvailableQuests and C_GossipInfo.GetNumAvailableQuests() or 0
  local active = C_GossipInfo.GetNumActiveQuests and C_GossipInfo.GetNumActiveQuests() or 0
  if available > 0 or active > 0 then return end

  local options = C_GossipInfo.GetOptions and C_GossipInfo.GetOptions() or {}
  local count = #options
  if count == 1 then SelectOption(1); return end
  if not npcID or count < 2 then return end
  if OPTION_ONE_NPCS[npcID] then SelectOption(1); return end
  if OPTION_TWO_NPCS[npcID] then SelectOption(2); return end
  if npcID == 6740 then
    if count == 4 then SelectOption(3)
    elseif count == 2 or count == 3 then SelectOption(2) end
  end
end

local function QueueGossip()
  gossipSerial = gossipSerial + 1
  local serial = gossipSerial
  core:Defer("automation.gossip", 0, function()
    if domains.active and serial == gossipSerial then HandleGossip() end
  end, "automation")
end

local function AcceptInvite()
  if not Enabled("autoAcceptInvites") then return end
  if AcceptGroup then AcceptGroup() end
  if StaticPopup_ForEachShownDialog then
    StaticPopup_ForEachShownDialog(function(dialog)
      if dialog.which == "PARTY_INVITE" or dialog.which == "PARTY_INVITE_XREALM" then
        dialog.inviteAccepted = 1
        StaticPopup_Hide(dialog.which)
      end
    end)
  end
  local confirmation = StaticPopup_FindVisible and StaticPopup_FindVisible("GROUP_INVITE_CONFIRMATION")
  if confirmation and confirmation.data and RespondToInviteConfirmation then
    RespondToInviteConfirmation(confirmation.data, true)
  end
end

local function ConfirmRoleCheck()
  if not Enabled("autoConfirmRoles") then return end
  local button = _G.LFDRoleCheckPopupAcceptButton
  if button and button:IsEnabled() then button:Click() end
end

local function ConfirmBind(event, slotOrRoll, rollType, ...)
  if not Enabled("autoConfirmBindLoot") then return end
  if event == "CONFIRM_LOOT_ROLL" and ConfirmLootRoll then
    ConfirmLootRoll(slotOrRoll, rollType)
    StaticPopup_Hide("CONFIRM_LOOT_ROLL")
  elseif event == "LOOT_BIND_CONFIRM" and ConfirmLootSlot then
    ConfirmLootSlot(slotOrRoll)
    StaticPopup_Hide("LOOT_BIND", ...)
  end
end

local function TryNeedRoll(rollID)
  if not Enabled("autoNeedCollectibles") or not rollID or processedRolls[rollID] then return end
  if not select(6, GetLootRollItemInfo(rollID)) then return end
  local itemLink = GetLootRollItemLink(rollID)
  if not itemLink then return end
  local classID, subclassID = select(6, C_Item.GetItemInfoInstant(itemLink))
  if not classID then return end
  processedRolls[rollID] = true
  if classID == 20 or (classID == 15 and subclassID ~= 0) then RollOnLoot(rollID, 1) end
end

local function ScanLootRolls(primaryRollID)
  TryNeedRoll(primaryRollID)
  for index = 1, 4 do
    local frame = _G["GroupLootFrame" .. index]
    local iconFrame = frame and frame.IconFrame
    if iconFrame and iconFrame.rollID then TryNeedRoll(iconFrame.rollID) end
  end
end

local function ExtractPopupItemLink(popup)
  if not core.IsUsableObject(popup) then return nil end
  local succeeded, itemFrame = pcall(function() return popup.ItemFrame end)
  if not succeeded then return nil end
  local gotLink, link = pcall(function() return itemFrame and itemFrame.link end)
  if not gotLink then return nil end
  if link then return link end
  local gotTextObject, textObject = pcall(function() return popup.Text end)
  if not gotTextObject then return nil end
  local gotText, text = core.SafeMethod(textObject, "GetText")
  text = gotText and text or nil
  return type(text) == "string" and text:match("(|c%x+|Hitem:.-|h.-|h|r)") or nil
end

local function HandleDecorPopup(which)
  if not Enabled("autoConfirmDecorPurchases") or not C_Item or not C_Item.IsDecorItem then return end
  if which ~= "CONFIRM_PURCHASE_TOKEN_ITEM" and which ~= "CONFIRM_HIGH_COST_ITEM" and which ~= "CONFIRM_PURCHASE_NONREFUNDABLE_ITEM" then return end
  core:Defer("automation.decor." .. which, 0, function()
    if not domains.active or not Enabled("autoConfirmDecorPurchases") then return end
    local popup = StaticPopup_FindVisible and StaticPopup_FindVisible(which)
    local link = ExtractPopupItemLink(popup)
    if not popup or not link then return end
    local checked, isDecor = core.SafeCall(C_Item.IsDecorItem, link)
    if not checked or isDecor ~= true then return end
    local gotButton, button = core.SafeMethod(popup, "GetButton1")
    if not gotButton then return end
    local gotEnabled, buttonEnabled = core.SafeMethod(button, "IsEnabled")
    if gotEnabled and buttonEnabled then core.SafeMethod(button, "Click") end
  end, "automation")
end

local function HandleDeletePopup(which)
  if core.EasyDestroy then core.EasyDestroy:HandlePopup(which) end
end

local MERCHANT_CONFIRMATIONS = {
  CONFIRM_HIGH_COST_ITEM = { setting="autoConfirmHighCostPurchases", deferred="automation.highCostPurchase" },
  CONFIRM_MERCHANT_TRADE_TIMER_REMOVAL = { setting="autoConfirmTradeTimerRemoval", deferred="automation.tradeTimerRemoval" },
}

local function HandleMerchantPopup(which)
  local definition = MERCHANT_CONFIRMATIONS[which]
  if not definition or not Enabled(definition.setting) then return false end
  local popup = StaticPopup_FindVisible and StaticPopup_FindVisible(which)
  if not popup then return true end
  core:Defer(definition.deferred, 0, function()
    if not Enabled(definition.setting) then return end
    if not StaticPopup_FindVisible or StaticPopup_FindVisible(which) ~= popup or popup.which ~= which then return end
    local checked, merchantOpen = core.SafeMethod(_G.MerchantFrame, "IsShown")
    if not checked or merchantOpen ~= true then return end
    local gotButton, button = core.SafeMethod(popup, "GetButton1")
    if not gotButton or not button then gotButton, button = core.SafeMethod(popup, "GetButton", 1) end
    if not gotButton or not button then return end
    local gotEnabled, enabled = core.SafeMethod(button, "IsEnabled")
    if gotEnabled and enabled == true then core.SafeMethod(button, "Click") end
  end, "automation")
  return true
end

local function HandlePopup(which)
  if HandleMerchantPopup(which) then return end
  HandleDecorPopup(which)
  HandleDeletePopup(which)
end

local function InstallHooks()
  if hooksInstalled then return true end
  if type(StaticPopup_Show) ~= "function" then return false end
  hooksInstalled = pcall(hooksecurefunc, "StaticPopup_Show", HandlePopup)
  return hooksInstalled
end

local function UpdateCombatLogging()
  if not LoggingCombat then return end
  local _, instanceType = GetInstanceInfo()
  local shouldLog = Enabled("autoCombatLog") and (instanceType == "party" or instanceType == "raid" or instanceType == "arena" or instanceType == "pvp")
  if shouldLog then
    core:CancelDeferred("automation.combatLogStop")
    if not LoggingCombat() then LoggingCombat(true) end
  elseif LoggingCombat() then
    core:Defer("automation.combatLogStop", 30, function()
      local _, currentType = GetInstanceInfo()
      local stillInside = currentType == "party" or currentType == "raid" or currentType == "arena" or currentType == "pvp"
      if domains.active and not stillInside and LoggingCombat and LoggingCombat() then LoggingCombat(false) end
    end, "automation")
  end
end

local function KeystoneInteractionOpen()
  local checked, shown = core.SafeMethod(_G.ChallengesKeystoneFrame, "IsShown")
  return checked and shown == true and not InCombatLockdown()
end

local function ConfirmKeystoneInsertion(remaining)
  if not Enabled("autoInsertKeystone") or not KeystoneInteractionOpen() then return end
  local slotted = core.SafeCallValues(C_ChallengeMode and C_ChallengeMode.HasSlottedKeystone)
  if slotted == true then
    if Enabled("closeBagsOnKeystone") then core.SafeCall(CloseAllBags) end
  elseif remaining > 0 then
    core:Defer("automation.keystoneConfirm", 0.1, function() ConfirmKeystoneInsertion(remaining - 1) end, "automation")
  end
end

local function InsertKeystone()
  if not Enabled("autoInsertKeystone") or not KeystoneInteractionOpen() then return end
  local Read = core.SafeCallValues
  if Read(C_ChallengeMode and C_ChallengeMode.HasSlottedKeystone) ~= false then return end
  if GetCursorInfo and Read(GetCursorInfo) ~= nil then return end
  local ownedMap = Read(C_MythicPlus and C_MythicPlus.GetOwnedKeystoneMapID)
  local currentMap = Read(function() return select(8, GetInstanceInfo()) end)
  if type(ownedMap) ~= "number" or ownedMap ~= currentMap or not C_Container then return end
  for bag = BACKPACK_CONTAINER or 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
    for slot = 1, Read(C_Container.GetContainerNumSlots, bag) or 0 do
      local itemID = Read(C_Container.GetContainerItemID, bag, slot)
      local isKey = itemID and Read(C_Item and C_Item.IsItemKeystoneByID, itemID)
      if isKey == nil then isKey = itemID == 180653 or itemID == 151086 end
      if isKey then
        local info = Read(C_Container.GetContainerItemInfo, bag, slot)
        if not info or core.SafeFieldValue(info, "isLocked") ~= false then return end
        -- Validate the key's bag slot and the open receptacle again before insertion.
        if Read(C_Container.GetContainerItemID, bag, slot) ~= itemID
          or Read(C_ChallengeMode.HasSlottedKeystone) ~= false or not KeystoneInteractionOpen() then return end
        if core.SafeCall(C_Container.UseContainerItem, bag, slot) then
          core:Defer("automation.keystoneConfirm", 0.1, function() ConfirmKeystoneInsertion(2) end, "automation")
        end
        return
      end
    end
  end
end

local function DispatchEvent(_, event, ...)
  if not domains.active then return end
  if event == "CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN" then
    core:Defer("automation.keystoneInsert", 0, InsertKeystone, "automation")
  elseif event == "PARTY_INVITE_REQUEST" or event == "GROUP_INVITE_CONFIRMATION" then AcceptInvite()
  elseif event == "LFG_ROLE_CHECK_SHOW" then core:Defer("automation.roleCheck", 0, ConfirmRoleCheck, "automation")
  elseif event == "GOSSIP_SHOW" then QueueGossip()
  elseif event == "CONFIRM_LOOT_ROLL" or event == "LOOT_BIND_CONFIRM" then ConfirmBind(event, ...)
  elseif event == "START_LOOT_ROLL" then
    local rollID = ...
    core:Defer("automation.lootRoll." .. tostring(rollID), 0.05, function() if domains.active then ScanLootRolls(rollID) end end, "automation")
  elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    wipe(processedRolls)
    core:Defer("automation.combatLogging", 0.25, function() if domains.active then UpdateCombatLogging() end end, "automation")
  end
end

eventFrame:SetScript("OnEvent", function(frame, event, ...)
  local arguments={ n=select("#",...), ... }
  core:RunProtected("automation.event." .. tostring(event), "Automation event '" .. tostring(event) .. "'", function()
    DispatchEvent(frame,event,Unpack(arguments,1,arguments.n))
  end)
end)

local function RefreshEvents()
  eventFrame:UnregisterAllEvents()
  if not domains.active then return end
  if Enabled("autoInsertKeystone") then eventFrame:RegisterEvent("CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN") end
  if Enabled("autoAcceptInvites") then
    eventFrame:RegisterEvent("PARTY_INVITE_REQUEST")
    eventFrame:RegisterEvent("GROUP_INVITE_CONFIRMATION")
  end
  if Enabled("autoConfirmRoles") then eventFrame:RegisterEvent("LFG_ROLE_CHECK_SHOW") end
  if Enabled("autoGossip") then eventFrame:RegisterEvent("GOSSIP_SHOW") end
  if Enabled("autoConfirmBindLoot") then
    eventFrame:RegisterEvent("CONFIRM_LOOT_ROLL")
    eventFrame:RegisterEvent("LOOT_BIND_CONFIRM")
  end
  if Enabled("autoNeedCollectibles") then eventFrame:RegisterEvent("START_LOOT_ROLL") end
  if Enabled("autoCombatLog") then
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  end
end

local function ApplyAutomation()
  if Enabled("autoConfirmDecorPurchases") or Enabled("fillDeleteConfirmation")
    or Enabled("autoConfirmHighCostPurchases") or Enabled("autoConfirmTradeTimerRemoval") then InstallHooks() end
  if core.EasyDestroy then core.EasyDestroy:Apply() end
  RefreshEvents()
  UpdateCombatLogging()
end

domains:RegisterController("automation", {
  Initialize = ApplyAutomation,
  Apply = ApplyAutomation,
  Disable = function()
    core:CancelDeferredOwner("automation")
    if core.EasyDestroy then core.EasyDestroy:Disable() end
    eventFrame:UnregisterAllEvents()
    gossipSerial = gossipSerial + 1
  end,
})
-- END FEATURE: WhatevrAutomation.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrEasyDestroy.lua
-- Easy item destroy behavior adapted from Leatrix Plus by Leatrix, with author permission.
local _,core=...
local domains=assert(core.FeatureDomains)
local Read,Method,Field=core.SafeCallValues,core.SafeMethod,core.SafeFieldValue
local Destroy={}
core.EasyDestroy=Destroy
local events=CreateFrame("Frame")
local types={"DELETE_ITEM","DELETE_QUEST_ITEM","DELETE_GOOD_ITEM","DELETE_GOOD_QUEST_ITEM"}
local allowed={}
for _,which in ipairs(types) do allowed[which]=true end
local states=setmetatable({}, {__mode="k"})
local hooked=setmetatable({}, {__mode="k"})
local dialogs={}
local function Enabled() return domains:IsEnabled("automation","fillDeleteConfirmation") end

local function RestorePopup(popup)
  local state=states[popup]
  if not state then return end
  states[popup]=nil
  if state.text and Read(state.text.GetText,state.text)==state.appliedText then Method(state.text,"SetText",state.originalText) end
  if state.height and state.appliedHeight and Read(popup.GetHeight,popup)==state.appliedHeight then Method(popup,"SetHeight",state.height) end
  if state.edit and state.editShown~=nil then Method(state.edit,"SetShown",state.editShown) end
  if state.button and state.buttonEnabled~=nil then Method(state.button,"SetEnabled",state.buttonEnabled) end
end
local function RestoreDialogs()
  for configuration,state in pairs(dialogs) do
    for _,key in ipairs({"OnHyperlinkEnter","OnHyperlinkLeave"}) do
      if configuration[key]==state.applied[key] then configuration[key]=state.original[key] end
    end
  end
  dialogs={}
end
local function ConfigureDialogs()
  if type(StaticPopupDialogs)~="table" then return end
  local source=StaticPopupDialogs.DELETE_GOOD_ITEM
  if not source then return end
  for _,which in ipairs(types) do
    local configuration=StaticPopupDialogs[which]
    if configuration and not dialogs[configuration] then
      local state={original={},applied={}}
      for _,key in ipairs({"OnHyperlinkEnter","OnHyperlinkLeave"}) do
        state.original[key]=configuration[key]
        state.applied[key]=source[key]
        if source[key] then configuration[key]=source[key] end
      end
      dialogs[configuration]=state
    end
  end
end
local function CursorLink()
  local kind,_,link=Read(GetCursorInfo)
  if (kind~="item" and kind~="battlepet") or type(link)~="string" then return end
  local linkType,parameters,name=Read(LinkUtil and LinkUtil.ExtractLink,link)
  if linkType=="battlepet" and type(parameters)=="string" and type(name)=="string" then
    local level,quality=parameters:match("^[^:]+:([^:]+):([^:]+)")
    local color=BAG_ITEM_QUALITY_COLORS and BAG_ITEM_QUALITY_COLORS[tonumber(quality)]
    if color and level then
      return Read(color.WrapTextInColorCode,color,name.." ("..(LEVEL or "Level").." "..level..")") or link
    end
  end
  return link
end
local function RemoveDeleteInstruction(text,which)
  if which~="DELETE_GOOD_ITEM" and which~="DELETE_GOOD_QUEST_ITEM" then return text end
  local template=_G[which] or DELETE_GOOD_ITEM
  if type(template)~="string" then return text end
  local instruction=template:match("[\r\n]+(.*)")
  if not instruction then return text end
  instruction=instruction:gsub("[\r\n]","")
  if instruction=="" then return text end
  local first,last=text:find(instruction,1,true)
  if first then return (text:sub(1,first-1)..text:sub(last+1)):gsub("%s+$","") end
  return text
end
local function Enhance(popup,which,link)
  if states[popup] then return end
  local _,edit=Method(popup,"GetEditBox")
  edit=edit or Field(popup,"editBox")
  local _,button=Method(popup,"GetButton1")
  if not button then _,button=Method(popup,"GetButton",1) end
  local text=Field(popup,"Text") or Field(popup,"text")
  local originalText=text and Read(text.GetText,text)
  local state={edit=edit,editShown=edit and Read(edit.IsShown,edit),button=button,
    buttonEnabled=button and Read(button.IsEnabled,button),text=text,originalText=originalText,height=Read(popup.GetHeight,popup)}
  states[popup]=state
  if not hooked[popup] then
    hooked[popup]=Method(popup,"HookScript","OnHide",RestorePopup)
  end
  if edit then Method(edit,"ClearFocus"); Method(edit,"Hide") end
  if type(originalText)=="string" then
    local updated=RemoveDeleteInstruction(originalText,which)
    if not link then
      link=originalText:match("(|c%x+|Hitem:.-|h.-|h|r)") or originalText:match("(|Hitem:.-|h.-|h)")
    end
    if link and not updated:find(link,1,true) then
      updated=updated.."\n\n"..link
      if state.height then state.appliedHeight=state.height+40; Method(popup,"SetHeight",state.appliedHeight) end
    end
    state.appliedText=updated
    Method(text,"SetText",updated)
  end
  -- Enable the normal destroy button without requiring DELETE text;
  -- destruction still requires the player to click that button.
  if button then Method(button,"Enable") end
end
function Destroy:HandlePopup(which)
  if not Enabled() or not allowed[which] then return end
  local popup=Read(StaticPopup_FindVisible,which)
  if not popup then return end
  local link=CursorLink()
  core:Defer("easyDestroy."..which,0,function()
    if not Enabled() or Read(StaticPopup_FindVisible,which)~=popup or Field(popup,"which")~=which then return end
    ConfigureDialogs()
    Enhance(popup,which,link)
  end,"easyDestroy")
end
function Destroy:Disable()
  events:UnregisterAllEvents(); core:CancelDeferredOwner("easyDestroy")
  for popup in pairs(states) do RestorePopup(popup) end
  RestoreDialogs()
end
function Destroy:Apply()
  if not Enabled() then self:Disable(); return end
  ConfigureDialogs()
  events:RegisterEvent("DELETE_ITEM_CONFIRM")
  for _,which in ipairs(types) do self:HandlePopup(which) end
end
events:SetScript("OnEvent",function()
  core:RunProtected("easyDestroy.popup","Easy item destroy",function()
    for _,which in ipairs(types) do Destroy:HandlePopup(which) end
  end)
end)
-- END FEATURE: WhatevrEasyDestroy.lua
  end
  InitializeFeature(...)
end
