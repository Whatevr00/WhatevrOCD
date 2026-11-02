-- Feature bundle. Sections keep independent local scopes and original load order.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrMap.lua
local _, core = ...
local domains = assert(core.FeatureDomains, "WhatevrFeatureDomains.lua must load first")

local DEFAULTS = {
  waypointCommands = false,
}

domains:RegisterDomain("map", "mapTools", DEFAULTS)

local eventFrame = CreateFrame("Frame")
local slashRegistered = false
local coreCommandsRegistered = false
local mapNameCache
local Resolver = {}
core.MapResolver = Resolver
local SafeCall=assert(core.SafeCall,"WhatevrOCD safe call helper must load first")
local SafeField=assert(core.SafeField,"WhatevrOCD safe field helper must load first")

local function Enabled(key)
  return domains:IsEnabled("map", key)
end

function Resolver:BuildMapNameCache()
  if mapNameCache then return mapNameCache end
  local gotChildren,candidates=SafeCall(C_Map and C_Map.GetMapChildrenInfo,946,nil,true)
  if not gotChildren or type(candidates) ~= "table" or #candidates == 0 then return {} end
  mapNameCache = {}
  local gotRoot,root=SafeCall(C_Map and C_Map.GetMapInfo,946)
  if gotRoot and root then candidates[#candidates + 1]=root end
  for _, info in ipairs(candidates) do
    local gotName,name=SafeField(info,"name")
    local gotMapID,mapID=SafeField(info,"mapID")
    if gotName and gotMapID and type(name) == "string" and type(mapID) == "number" then
      name = name:lower()
      local matches = mapNameCache[name]
      if not matches then matches = {}; mapNameCache[name] = matches end
      local duplicate = false
      for _, existingMapID in ipairs(matches) do if existingMapID == mapID then duplicate = true; break end end
      if not duplicate then
        matches[#matches + 1] = mapID
        table.sort(matches)
      end
    end
  end
  return mapNameCache
end

local function CurrentMapID()
  local _,mapID=SafeCall(C_Map and C_Map.GetBestMapForUnit,"player")
  if mapID then return mapID end
  local gotFrameMap,frameMap=core.SafeMethod(_G.WorldMapFrame,"GetMapID")
  return gotFrameMap and frameMap or nil
end

function Resolver:ResolveMapID(zone)
  if not zone or zone == "" then return CurrentMapID() end
  zone = zone:gsub("^#", "")
  local numeric = tonumber(zone)
  local gotInfo,info=false,nil
  if numeric then gotInfo,info=SafeCall(C_Map and C_Map.GetMapInfo,numeric) end
  if numeric and gotInfo and info then return numeric end
  local _, subzone = strsplit(":", zone)
  local query = strtrim(subzone or zone):lower()
  local matches = self:BuildMapNameCache()[query]
  if not matches then return nil end
  if #matches == 1 then return matches[1] end
  return nil, matches
end

local function ParseWaypoint(message)
  message = strtrim((message or ""):gsub(",", " "))
  local zone, x, y, title = message:match("^(.-)%s+(%d+%.?%d*)%s+(%d+%.?%d*)%s*(.*)$")
  if not x then
    x, y, title = message:match("^(%d+%.?%d*)%s+(%d+%.?%d*)%s*(.*)$")
    zone = nil
  end
  if not x or not y then return end
  local mapID, ambiguousMapIDs = Resolver:ResolveMapID(zone)
  return mapID, tonumber(x), tonumber(y), title, zone, ambiguousMapIDs
end

local function UseZygor()
  return domains:IsEnabled("integrations", "preferZygorWaypoints") and _G.ZGV and ZGV.Pointer
end

local function SetWaypoint(message)
  if not Enabled("waypointCommands") and not UseZygor() then return end
  local mapID, x, y, title, zone, ambiguousMapIDs = ParseWaypoint(message)
  if not mapID or not x or not y then
    if ambiguousMapIDs then
      core:PrintWarning(("Map '%s' is ambiguous. Use a numeric map ID: %s."):format(zone, table.concat(ambiguousMapIDs, ", ")))
    elseif zone then core:PrintWarning(("Unknown map '%s'."):format(zone))
    else core:Print("/way [zone or mapID] x y [title]") end
    return
  end
  x, y = math.max(0, math.min(100, x)), math.max(0, math.min(100, y))
  if UseZygor() and ZGV.Pointer.SetWaypoint then
    pcall(ZGV.Pointer.SetWaypoint,ZGV.Pointer,mapID,x/100,y/100,{ title=title })
    return
  end
  if not Enabled("waypointCommands") then return end
  local checked,allowed=SafeCall(C_Map and C_Map.CanSetUserWaypointOnMap,mapID)
  if checked and allowed==false then core:PrintWarning("Blizzard cannot place a waypoint on that map."); return end
  local created,point=SafeCall(UiMapPoint and UiMapPoint.CreateFromCoordinates,mapID,x/100,y/100)
  if not created or not point then return end
  SafeCall(C_Map and C_Map.SetUserWaypoint,point)
  SafeCall(C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint,true)
end

local function ClearWaypoint()
  if UseZygor() and ZGV.Pointer.ClearWaypoints then pcall(ZGV.Pointer.ClearWaypoints,ZGV.Pointer); return end
  SafeCall(C_Map and C_Map.ClearUserWaypoint)
  SafeCall(C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint,false)
end

local function SlashOwner(command)
  command = command:lower()
  for key in pairs(SlashCmdList) do
    if key ~= "WHATEVROCDWAY" and key ~= "WHATEVROCDCLEARWAY" then
      local index = 1
      while _G["SLASH_"..key..index] do
        if tostring(_G["SLASH_"..key..index]):lower() == command then return key end
        index = index + 1
      end
    end
  end
end

local function UnregisterSlashCommands()
  if not slashRegistered then return end
  if SlashCmdList.WHATEVROCDWAY == SetWaypoint then SlashCmdList.WHATEVROCDWAY = nil end
  if SlashCmdList.WHATEVROCDCLEARWAY == ClearWaypoint then SlashCmdList.WHATEVROCDCLEARWAY = nil end
  SLASH_WHATEVROCDWAY1, SLASH_WHATEVROCDWAY2 = nil, nil
  SLASH_WHATEVROCDCLEARWAY1, SLASH_WHATEVROCDCLEARWAY2 = nil, nil
  slashRegistered = false
end

local function RefreshSlashCommands()
  if not Enabled("waypointCommands") and not UseZygor() then UnregisterSlashCommands(); return end
  if slashRegistered then
    SLASH_WHATEVROCDWAY2 = not SlashOwner("/way") and "/way" or nil
    SLASH_WHATEVROCDCLEARWAY2 = not SlashOwner("/clearway") and "/clearway" or nil
    return
  end
  slashRegistered = true
  SLASH_WHATEVROCDWAY1 = "/zway"
  if not SlashOwner("/way") then SLASH_WHATEVROCDWAY2 = "/way" end
  SlashCmdList.WHATEVROCDWAY = SetWaypoint
  SLASH_WHATEVROCDCLEARWAY1 = "/cway"
  if not SlashOwner("/clearway") then SLASH_WHATEVROCDCLEARWAY2 = "/clearway" end
  SlashCmdList.WHATEVROCDCLEARWAY = ClearWaypoint
end

local function CoreSetWaypoint(message)
  SetWaypoint((message or ""):match("^%s*%S+%s*(.-)%s*$") or "")
end

local function RegisterCoreCommands()
  if coreCommandsRegistered or not core.RegisterSlashSubcommand then return coreCommandsRegistered end
  if core:RegisterSlashSubcommand("way", CoreSetWaypoint) ~= true then return false end
  if core:RegisterSlashSubcommand("clearway", ClearWaypoint) ~= true then
    if core.UnregisterSlashSubcommand then core:UnregisterSlashSubcommand("way", CoreSetWaypoint) end
    return false
  end
  coreCommandsRegistered = true
  return true
end

local function UnregisterCoreCommands()
  if not coreCommandsRegistered then return end
  if not core.UnregisterSlashSubcommand then return end
  core:UnregisterSlashSubcommand("way", CoreSetWaypoint)
  core:UnregisterSlashSubcommand("clearway", ClearWaypoint)
  coreCommandsRegistered = false
end

local function ApplyAll()
  RefreshSlashCommands()
end

eventFrame:SetScript("OnEvent",function(_,event,addonName)
  core:RunProtected("map.event." .. tostring(event),"Map event '" .. tostring(event) .. "'",function()
    if not domains.active then return end
    if event=="ADDON_LOADED" and addonName~="ZygorGuidesViewer" then return end
    core:Defer("map.apply", 0, function() if domains.active then ApplyAll() end end, "map")
  end)
end)

local function RefreshEvents()
  eventFrame:UnregisterAllEvents()
  if not domains.active then return end
  if Enabled("waypointCommands") or UseZygor() then
    eventFrame:RegisterEvent("ADDON_LOADED")
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  end
end

domains:RegisterController("map",{
  Initialize=function() RegisterCoreCommands(); ApplyAll(); RefreshEvents() end,
  Apply=function() ApplyAll(); RefreshEvents() end,
  Disable=function() core:CancelDeferredOwner("map"); eventFrame:UnregisterAllEvents(); UnregisterSlashCommands(); UnregisterCoreCommands() end,
})
-- END FEATURE: WhatevrMap.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrMinimap.lua
-- Selected minimap behavior adapted from Leatrix Plus by Leatrix, with author permission.
local _, core = ...
local domains = assert(core.FeatureDomains)
local Read = core.SafeCallValues
domains:RegisterDomain("minimap", "minimap", {
  enabled=true, square=true, mouseoverButtons=true, unclamp=true,
})

local events = CreateFrame("Frame")
local original, border, library, libraryRadius, shape, applying
local buttons, rings, anchors = {}, {}, {}
local SQUARE_MASK = "Interface\\ChatFrame\\ChatFrameBackground"
local CLUSTER_SCALE, BORDER_WIDTH = 1.1, 3
local function Enabled(key) return domains:IsEnabled("minimap", key) end
local function LTPEnabled()
  return Read(C_AddOns and C_AddOns.IsAddOnLoaded, "Leatrix_Plus") == true
    and type(LeaPlusDB)=="table" and LeaPlusDB.MinimapModder=="On"
end
local function SaveAnchor(frame)
  if not frame or anchors[frame] then return end
  local points={}
  for index=1,frame:GetNumPoints() do points[index]={frame:GetPoint(index)} end
  anchors[frame]=points
end
local function SquareActive()
  return original and original.square and Enabled("enabled") and Enabled("square") and not LTPEnabled()
    and Minimap:GetParent()==original.parent
end
local function SquareLook()
  if applying or not SquareActive() then return end
  applying=true
  Minimap:SetMaskTexture(SQUARE_MASK)
  for ring in pairs(rings) do ring:Hide() end
  applying=false
end
local function RestoreSquare()
  if not original or not original.square then return end
  original.square=false
  if GetMinimapShape==shape then GetMinimapShape=original.shape end
  Minimap:SetMaskTexture(original.mask)
  for ring,shown in pairs(rings) do if shown then ring:Show() end end
  for frame,points in pairs(anchors) do
    if Minimap:GetParent()==original.parent then
      frame:ClearAllPoints()
      for _,point in ipairs(points) do frame:SetPoint(unpack(point)) end
    end
  end
  anchors={}
  if border then border:Hide() end
  if library and libraryRadius and library.SetButtonRadius then library:SetButtonRadius(libraryRadius) end
  libraryRadius=nil
end
local function RestoreButtons()
  for button,state in pairs(buttons) do
    if state.library then state.library:ShowOnEnter(state.name,state.mouseover) end
    button:SetAlpha(state.alpha)
  end
  buttons={}
end
local function Release()
  events:SetScript("OnUpdate",nil)
  RestoreButtons()
  if not original then return end
  RestoreSquare()
  if MinimapCluster:GetScale()==original.appliedScale then MinimapCluster:SetScale(original.scale) end
  if original.appliedClamp~=nil and MinimapCluster:IsClampedToScreen()==original.appliedClamp then
    MinimapCluster:SetClampedToScreen(original.clamp)
  end
  original=nil
end
local function TrackButton(button, name, lib)
  if not button or buttons[button] or (button.IsProtected and button:IsProtected()) then return end
  buttons[button]={alpha=button:GetAlpha(),name=name,library=lib,mouseover=button.showOnMouseover==true}
  if lib then lib:ShowOnEnter(name,true) end
end
local function ScanButtons()
  if not Enabled("mouseoverButtons") then return end
  local lib=LibStub and LibStub("LibDBIcon-1.0",true)
  if lib and lib.GetButtonList and lib.ShowOnEnter then
    for _,name in ipairs(lib:GetButtonList()) do TrackButton(lib:GetMinimapButton(name),name,lib) end
  end
  -- Keep original custom buttons and their click/tooltip handlers; no proxy icons.
  for _,button in ipairs({Minimap:GetChildren()}) do
    local name=button:GetName()
    if button:IsObjectType("Button") and name and not name:find("^LibDBIcon")
      and (name:lower():find("minimapbutton",1,true) or name=="ZygorGuidesViewerMapIcon"
        or name=="ChoreTrackerMinimapButton" or name=="EllesmereUIMinimapButton") then
      if name~="Narci_MinimapButton" then TrackButton(button) end
    end
  end
  -- These installed addons can place their original icon outside Minimap or use
  -- a LibDBIcon-looking name without registering it with the library.
  for _,name in ipairs({"ZygorGuidesViewerMapIcon","BtWQuestsMinimapButton",
    "ChoreTrackerMinimapButton","EllesmereUIMinimapButton","LibDBIcon10_MethodRaidTools","WIM3MinimapButton"}) do
    TrackButton(_G[name])
  end
end
local function UpdateButtons()
  local hovered=Read(Minimap.IsMouseOver,Minimap)==true
  if not hovered then
    for button in pairs(buttons) do
      if button:IsShown() and Read(button.IsMouseOver,button)==true then hovered=true; break end
    end
  end
  for button,state in pairs(buttons) do
    -- Stop the library fade so the whole cluster remains visible while hovered.
    local fade=button.fadeOut
    if fade and Read(fade.IsPlaying,fade)==true then Read(fade.Stop,fade) end
    local alpha=hovered and state.alpha or 0
    if Read(button.GetAlpha,button)~=alpha then button:SetAlpha(alpha) end
  end
end
local function Apply()
  if InCombatLockdown() then return end
  if not Enabled("enabled") or LTPEnabled() then Release(); return end
  if not Minimap or not MinimapCluster then return end
  if not original then
    original={scale=MinimapCluster:GetScale(),clamp=MinimapCluster:IsClampedToScreen(),
      shape=GetMinimapShape,mask=Read(Minimap.GetMaskTexture,Minimap) or "Textures\\MinimapMask",
      parent=Minimap:GetParent()}
    rings={}
    for _,ring in pairs({MinimapCompassTexture,MinimapCompassTextureUnderlay}) do
      rings[ring]=ring:IsShown()
    end
  end
  original.appliedScale=CLUSTER_SCALE
  MinimapCluster:SetScale(original.appliedScale)
  original.appliedClamp=original.clamp
  if Enabled("unclamp") then original.appliedClamp=false end
  MinimapCluster:SetClampedToScreen(original.appliedClamp)
  library=LibStub and LibStub("LibDBIcon-1.0",true)
  if Enabled("square") then
    original.square=true
    shape=shape or function() return "SQUARE" end
    GetMinimapShape=shape
    if library and library.SetButtonRadius then
      libraryRadius=libraryRadius or library.radius
      library:SetButtonRadius(0.165)
    end
    SaveAnchor(Minimap)
    if Minimap:GetParent()==original.parent then
      Minimap:ClearAllPoints(); Minimap:SetPoint("CENTER",MinimapCluster,"TOP",14,-124)
      if Minimap.ZoomIn and Minimap.ZoomOut then
        SaveAnchor(Minimap.ZoomIn); SaveAnchor(Minimap.ZoomOut)
        Minimap.ZoomIn:ClearAllPoints(); Minimap.ZoomIn:SetPoint("BOTTOMRIGHT",Minimap,"BOTTOMRIGHT",0,0)
        Minimap.ZoomOut:ClearAllPoints(); Minimap.ZoomOut:SetPoint("RIGHT",Minimap.ZoomIn,"LEFT",-6,0)
      end
    end
    if not border then
      border=CreateFrame("Frame",nil,Minimap,"BackdropTemplate")
      border:EnableMouse(false)
    end
    local width=BORDER_WIDTH
    border:ClearAllPoints()
    border:SetPoint("TOPLEFT",Minimap,"TOPLEFT",-width,width)
    border:SetPoint("BOTTOMRIGHT",Minimap,"BOTTOMRIGHT",width,-width)
    border:SetBackdrop({edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=width})
    border:SetBackdropBorderColor(0,0,0,1)
    if SquareActive() then border:Show() else border:Hide() end
    SquareLook()
  else RestoreSquare() end
  if Enabled("mouseoverButtons") then ScanButtons(); UpdateButtons()
  else RestoreButtons() end
  if not Enabled("mouseoverButtons") then events:SetScript("OnUpdate",nil); return end
  local elapsed, scan=0,0
  events:SetScript("OnUpdate",function(_,delta)
    elapsed=elapsed+delta; scan=scan+delta
    if elapsed<0.1 then return end
    elapsed=0
    if InCombatLockdown() then return end
    if scan>=2 then scan=0; ScanButtons() end
    if Enabled("mouseoverButtons") then UpdateButtons() end
  end)
end
local hooked=false
local function Initialize()
  if not hooked and Minimap then
    hooked=true
    hooksecurefunc(Minimap,"SetMaskTexture",SquareLook)
    hooksecurefunc(Minimap,"SetParent",function()
      if not original or not border then return end
      if SquareActive() then border:Show(); SquareLook() else border:Hide() end
    end)
    for _,ring in pairs({MinimapCompassTexture,MinimapCompassTextureUnderlay}) do
      hooksecurefunc(ring,"Show",SquareLook)
    end
  end
  events:RegisterEvent("PLAYER_ENTERING_WORLD")
  events:RegisterEvent("PLAYER_REGEN_ENABLED")
  events:RegisterEvent("ADDON_LOADED")
  events:RegisterEvent("CVAR_UPDATE")
  Apply()
end
events:SetScript("OnEvent",function(_,event,value)
  if event=="CVAR_UPDATE" and (type(value)~="string" or value:lower()~="rotateminimap") then return end
  core:RunProtected("minimap.apply","Minimap enhancements",function()
    if domains.active then Apply() else Release() end
  end)
end)
domains:RegisterController("minimap",{
  Initialize=Initialize,Apply=Apply,
  Disable=function()
    -- Retain the combat-end event until protected frame changes can be restored.
    events:UnregisterAllEvents()
    if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED")
    else Release() end
  end,
})
-- END FEATURE: WhatevrMinimap.lua
  end
  InitializeFeature(...)
end
