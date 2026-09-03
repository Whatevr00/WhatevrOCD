-- WhatevrFriendNotes.lua

local addonName, core = ...
core:RegisterDatabaseRootKey("account", "friendNotes")
local db
local eventFrame
local hooked = false
local refreshScheduled = false
local refreshPending = false
local WOW, BNET = _G.FRIENDS_BUTTON_TYPE_WOW, _G.FRIENDS_BUTTON_TYPE_BNET
local FRIEND_EVENTS = {
  "FRIENDLIST_UPDATE",
  "BN_FRIEND_INFO_CHANGED",
  "BN_FRIEND_ACCOUNT_ONLINE",
  "BN_FRIEND_ACCOUNT_OFFLINE",
}

local function EnsureDatabase()
  WhatevrOCDDB = WhatevrOCDDB or {}
  WhatevrOCDDB.friendNotes = type(WhatevrOCDDB.friendNotes)=="table" and WhatevrOCDDB.friendNotes or {}
  db=WhatevrOCDDB.friendNotes
  if type(db.enabled)~="boolean" then db.enabled=false end
  core:PruneDatabaseTable(db, { enabled=true })
end
local function GetDatabase() if not db then EnsureDatabase() end; return db end

local function GetCurrentRowData(button,elementData)
  if button and button.GetData then
    local data=button:GetData()
    if data then return data end
  end
  return elementData or (button and button.elementData)
end

local function GetRowIdentity(button,data)
  if not button then return nil,nil end
  return (data and (data.buttonType or data.FriendType or data.type)) or button.buttonType or button.FriendType or button.type,
    (data and (data.id or data.index)) or button.id or button.index
end

local function NonEmpty(value)
  return type(value)=="string" and value~="" and value or nil
end

local function GetDisplayName(rowType,index)
  if rowType==WOW and C_FriendList and C_FriendList.GetFriendInfoByIndex then
    local info=C_FriendList.GetFriendInfoByIndex(index)
    if info then return NonEmpty(info.notes) or NonEmpty(info.note),NonEmpty(info.name),info.isFavorite==true end
  elseif rowType==BNET and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
    local account=C_BattleNet.GetFriendAccountInfo(index)
    if account then
      local nativeName
      if account.bnetAccountID and C_BattleNet.GetCustomTitleFriendName then
        local enabled=not C_BattleNet.AreTitleFriendCustomNamesEnabled or C_BattleNet.AreTitleFriendCustomNamesEnabled()
        if enabled then nativeName=C_BattleNet.GetCustomTitleFriendName(account.bnetAccountID) end
      end
      return NonEmpty(nativeName) or NonEmpty(account.note),NonEmpty(account.accountName) or NonEmpty(account.battleTag),account.isFavorite==true
    end
  end
  return nil,nil,nil
end

local function FindFavoriteTexture(button)
  if button.__WhatevrFavoriteTextureResolved then return button.__WhatevrFavoriteTexture end
  local texture=button.Favorite or button.FavoriteIcon or button.FavoriteStar or button.FavoriteIconTexture
  if not (texture and texture.GetObjectType and texture:GetObjectType()=="Texture") then
    for index=1,select("#",button:GetRegions()) do
      local region=select(index,button:GetRegions())
      if region and region.GetObjectType and region:GetObjectType()=="Texture" then
        local atlas=region.GetAtlas and region:GetAtlas()
        local name=region.GetName and region:GetName()
        if (atlas and atlas:lower():find("favorite")) or (name and name:lower():find("favorite")) then texture=region; break end
      end
    end
  end
  button.__WhatevrFavoriteTexture=texture
  button.__WhatevrFavoriteTextureResolved=true
  return texture
end

local function PositionFavorite(button,nameText,isFavorite)
  local texture=FindFavoriteTexture(button)
  if not texture then return end
  texture:SetShown(isFavorite==true)
  if not isFavorite then return end
  texture:ClearAllPoints()
  if nameText then texture:SetPoint("RIGHT",nameText,"LEFT",0,-14)
  else texture:SetPoint("LEFT",button,"LEFT",6,-14) end
  texture:SetDrawLayer("ARTWORK")
end

local function UpdateRow(button,elementData)
  if not db.enabled or not button or not button:IsShown() then return end
  local data=GetCurrentRowData(button,elementData)
  if (data and data.gameAccountInfo) or button.gameAccountInfo then PositionFavorite(button,button.Name or button.name,false); return end
  local nameText=button.Name or button.name
  if not (nameText and nameText.SetText) then return end
  local rowType,index=GetRowIdentity(button,data)
  if not index or (rowType~=WOW and rowType~=BNET) then PositionFavorite(button,nameText,false); return end
  local preferred,defaultName,isFavorite=GetDisplayName(rowType,index)
  nameText:SetText((preferred and preferred~="" and preferred) or defaultName or "")
  PositionFavorite(button,nameText,isFavorite)
end

local function ApplyVisibleRows()
  local scrollBox=_G.FriendsListFrame and _G.FriendsListFrame.ScrollBox
  if scrollBox and scrollBox.ForEachFrame then scrollBox:ForEachFrame(UpdateRow) end
  local legacy=_G.FriendsFrameFriendsScrollFrame
  if legacy and legacy.buttons then for _,button in ipairs(legacy.buttons) do UpdateRow(button) end end
end

local function IsFriendsListVisible()
  local container=_G.FriendsListFrame or _G.FriendsFrame
  return container and container:IsShown()
end

local function RefreshVisibleRows()
  if not db.enabled then return end
  refreshPending=true
  if refreshScheduled or not IsFriendsListVisible() then return end
  refreshScheduled=true
  C_Timer.After(0,function()
    refreshScheduled=false
    if not db.enabled or not refreshPending or not IsFriendsListVisible() then return end
    refreshPending=false
    ApplyVisibleRows()
  end)
end

local function HookFriendsUI()
  if hooked then return true end
  local container=_G.FriendsListFrame or _G.FriendsFrame
  if not container then return false end
  hooked=true
  if type(_G.FriendsFrame_UpdateFriends)=="function" then hooksecurefunc("FriendsFrame_UpdateFriends",RefreshVisibleRows) end
  local scrollBox=_G.FriendsListFrame and _G.FriendsListFrame.ScrollBox
  if scrollBox and scrollBox.RegisterCallback and _G.ScrollBoxListMixin then
    scrollBox:RegisterCallback(_G.ScrollBoxListMixin.Event.OnDataRangeChanged,RefreshVisibleRows,addonName)
  end
  container:HookScript("OnShow",RefreshVisibleRows)
  return true
end

local function UpdateEventRegistrations()
  if not eventFrame then return end
  eventFrame:UnregisterAllEvents()
  if not db.enabled then return end
  for _,event in ipairs(FRIEND_EVENTS) do eventFrame:RegisterEvent(event) end
  if C_BattleNet and C_BattleNet.GetCustomTitleFriendName then
    pcall(eventFrame.RegisterEvent,eventFrame,"BATTLE_NET_TITLE_FRIEND_CUSTOM_NAME_ENABLED_STATUS_UPDATED")
  end
  if not hooked then
    eventFrame:RegisterEvent("PLAYER_LOGIN")
    eventFrame:RegisterEvent("ADDON_LOADED")
  end
end

local function SetEnabled(enabled)
  GetDatabase().enabled=enabled==true
  if db.enabled then
    HookFriendsUI()
    UpdateEventRegistrations()
    RefreshVisibleRows()
  else
    refreshPending=false
    UpdateEventRegistrations()
    if type(_G.FriendsFrame_UpdateFriends)=="function" then _G.FriendsFrame_UpdateFriends() end
  end
end

core:RegisterGeneralSetting({
  id="WHATEVROCD_FEATURE_USEFRIENDNOTESASNAMES",
  label="Use Friend Notes as Names",
  tooltip="Uses native Battle.net custom names or friend notes in the Friends List.",
  default=false,
  order=70,
  settingsCategory="blizzardUI",
  settingsSection="Social",
  get=function() return GetDatabase().enabled end,
  set=SetEnabled,
})

local module={id="friendNotes",name="Friend Notes as Names",defaultEnabled=true,showInModules=false}
function module:OnEnable()
  EnsureDatabase()
  eventFrame=CreateFrame("Frame")
  eventFrame:SetScript("OnEvent",function()
    local wasHooked=hooked
    HookFriendsUI()
    if not wasHooked and hooked then UpdateEventRegistrations() end
    RefreshVisibleRows()
  end)
  if db.enabled then HookFriendsUI() end
  UpdateEventRegistrations()
  RefreshVisibleRows()
end
core:RegisterModule(module.id,module)
