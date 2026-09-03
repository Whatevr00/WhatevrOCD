local _, core = ...
local domains = assert(core.FeatureDomains, "WhatevrFeatureDomains.lua must load first")

local DEFAULTS = {
  autoAcceptInvites = false,
  autoConfirmRoles = false,
  autoGossip = false,
  autoConfirmDecorPurchases = false,
  autoNeedCollectibles = false,
  autoConfirmBindLoot = false,
  autoCombatLog = false,
}

domains:RegisterDomain("automation", "automation", DEFAULTS)

local eventFrame = CreateFrame("Frame")
local processedRolls = {}
local combatLogStopTimer
local hooksInstalled = false
local gossipSerial = 0

local EXCLUDED_GOSSIP_NPCS = { [155261] = true, [155264] = true, [155270] = true, [155346] = true }
local OPTION_ONE_NPCS = { [93188] = true, [96782] = true, [97004] = true, [138708] = true, [135614] = true, [131287] = true, [138097] = true, [57850] = true }
local OPTION_TWO_NPCS = { [35004] = true, [35005] = true, [35642] = true }

local function Enabled(key)
  return domains:IsEnabled("automation", key)
end

local function GetTargetNPCID()
  local guid = UnitGUID("target")
  if not guid or issecretvalue(guid) then return end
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
  local npcID = GetTargetNPCID()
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
  C_Timer.After(0, function()
    if domains.active and serial == gossipSerial then HandleGossip() end
  end)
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
  local itemFrame = popup and popup.ItemFrame
  local link = itemFrame and itemFrame.link
  if link then return link end
  local text = popup and popup.Text and popup.Text.GetText and popup.Text:GetText()
  return type(text) == "string" and text:match("(|c%x+|Hitem:.-|h.-|h|r)") or nil
end

local function HandleDecorPopup(which)
  if not Enabled("autoConfirmDecorPurchases") or not C_Item or not C_Item.IsDecorItem then return end
  if which ~= "CONFIRM_PURCHASE_TOKEN_ITEM" and which ~= "CONFIRM_HIGH_COST_ITEM" and which ~= "CONFIRM_PURCHASE_NONREFUNDABLE_ITEM" then return end
  C_Timer.After(0, function()
    if not domains.active or not Enabled("autoConfirmDecorPurchases") then return end
    local popup = StaticPopup_FindVisible and StaticPopup_FindVisible(which)
    local link = ExtractPopupItemLink(popup)
    if not popup or not link or not C_Item.IsDecorItem(link) then return end
    local button = popup.GetButton1 and popup:GetButton1()
    if button and button:IsEnabled() then button:Click() end
  end)
end

local function InstallHooks()
  if hooksInstalled then return end
  hooksInstalled = true
  hooksecurefunc("StaticPopup_Show", HandleDecorPopup)
end

local function UpdateCombatLogging()
  if not LoggingCombat then return end
  local _, instanceType = GetInstanceInfo()
  local shouldLog = Enabled("autoCombatLog") and (instanceType == "party" or instanceType == "raid" or instanceType == "arena" or instanceType == "pvp")
  if shouldLog then
    if combatLogStopTimer then combatLogStopTimer:Cancel(); combatLogStopTimer = nil end
    if not LoggingCombat() then LoggingCombat(true) end
  elseif LoggingCombat() and not combatLogStopTimer then
    combatLogStopTimer = C_Timer.NewTimer(30, function()
      combatLogStopTimer = nil
      local _, currentType = GetInstanceInfo()
      local stillInside = currentType == "party" or currentType == "raid" or currentType == "arena" or currentType == "pvp"
      if domains.active and not stillInside and LoggingCombat and LoggingCombat() then LoggingCombat(false) end
    end)
  end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
  if not domains.active then return end
  if event == "PARTY_INVITE_REQUEST" or event == "GROUP_INVITE_CONFIRMATION" then AcceptInvite()
  elseif event == "LFG_ROLE_CHECK_SHOW" then C_Timer.After(0, ConfirmRoleCheck)
  elseif event == "GOSSIP_SHOW" then QueueGossip()
  elseif event == "CONFIRM_LOOT_ROLL" or event == "LOOT_BIND_CONFIRM" then ConfirmBind(event, ...)
  elseif event == "START_LOOT_ROLL" then
    local rollID = ...
    C_Timer.After(0.05, function() if domains.active then ScanLootRolls(rollID) end end)
  elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    wipe(processedRolls)
    C_Timer.After(0.25, function() if domains.active then UpdateCombatLogging() end end)
  end
end)

local function RefreshEvents()
  eventFrame:UnregisterAllEvents()
  if not domains.active then return end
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

domains:RegisterController("automation", {
  Initialize = function() if Enabled("autoConfirmDecorPurchases") then InstallHooks() end; RefreshEvents(); UpdateCombatLogging() end,
  Apply = function() if Enabled("autoConfirmDecorPurchases") then InstallHooks() end; RefreshEvents(); UpdateCombatLogging() end,
  Disable = function()
    eventFrame:UnregisterAllEvents()
    gossipSerial = gossipSerial + 1
    if combatLogStopTimer then combatLogStopTimer:Cancel(); combatLogStopTimer = nil end
  end,
})
