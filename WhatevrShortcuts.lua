local _, core = ...
local domains = assert(core.FeatureDomains)
domains:RegisterDomain("shortcuts", "shortcuts", {editMode=true, quickKeybind=true, cooldownManager=true, reloadUI=true,pullTimer=true,pullSeconds=10})
local events = CreateFrame("Frame")
local registered = {}

local function Toggle(frameName, addonName, kind)
  if InCombatLockdown() then return end
  local frame = _G[frameName]
  if not frame and C_AddOns and C_AddOns.LoadAddOn then
    core.SafeCall(C_AddOns.LoadAddOn, addonName)
    frame = _G[frameName]
  end
  if not frame then return end
  if kind == "edit" then
    if frame.CanEnterEditMode and not frame:CanEnterEditMode() then return end
    if frame:IsShown() then
      if HideUIPanel then HideUIPanel(frame) else frame:Hide() end
    else
      if ShowUIPanel then ShowUIPanel(frame) else frame:Show() end
    end
  elseif kind == "cooldown" and frame.TogglePanel then frame:TogglePanel()
  elseif kind == "cooldown" and frame.ShowUIPanel then
    if frame:IsShown() then frame:Hide() else frame:ShowUIPanel() end
  else frame:SetShown(not frame:IsShown()) end
end

local function PullCountdown(message)
  if InCombatLockdown() then
    if core.PrintWarning then core:PrintWarning("Pull countdowns are unavailable during combat.") end
    return
  end
  local text=type(message)=="string" and message:match("^%s*(.-)%s*$") or ""
  text=text:gsub("^[Pp][Uu][Ll][Ll]%s*","")
  local seconds=tonumber(text)
  if not seconds or seconds~=seconds then seconds=tonumber(domains:Get("shortcuts","pullSeconds")) or 10 end
  if seconds~=seconds then seconds=10 end
  local maximum=Constants and Constants.PartyCountdownConstants and Constants.PartyCountdownConstants.MaxCountdownSeconds
  if type(maximum)~="number" or maximum~=maximum or maximum<0 then maximum=3600 end
  seconds=math.floor(math.max(0,math.min(maximum,seconds)))
  core.SafeCall(C_PartyInfo and C_PartyInfo.DoCountdown,seconds)
end

local definitions = {
  {key="editMode", command="editmode", aliases={"/em","/edit","/editmode"}, action=function() Toggle("EditModeManagerFrame","Blizzard_EditMode","edit") end},
  {key="quickKeybind", command="keybind", aliases={"/kb"}, action=function() Toggle("QuickKeybindFrame","Blizzard_QuickKeybind") end},
  {key="cooldownManager", command="cdm", aliases={"/cdm","/wa"}, action=function() Toggle("CooldownViewerSettings","Blizzard_CooldownViewer","cooldown") end},
  {key="reloadUI", command="reload", aliases={"/rl"}, action=function() core.SafeCall(ReloadUI) end},
  {key="pullTimer", command="pull", aliases={"/pull"}, action=PullCountdown},
}
for _, definition in ipairs(definitions) do
  definition.id = "WHATEVROCDSHORTCUT" .. definition.key:upper()
  definition.handler = function(message)
    if not domains:IsEnabled("shortcuts", definition.key) then return end
    core:RunProtected("shortcuts." .. definition.key, "Settings shortcut",function() definition.action(message) end)
  end
end

local function Claimed(alias)
  for key, value in pairs(_G) do
    if type(key)=="string" and key:match("^SLASH_") and type(value)=="string" and value:lower()==alias then return true end
  end
  return type(hash_SlashCmdList)=="table" and hash_SlashCmdList[alias:upper()] ~= nil
end

local function Remove()
  for definition, aliases in pairs(registered) do
    if core.UnregisterSlashSubcommand then core:UnregisterSlashSubcommand(definition.command, definition.handler) end
    if SlashCmdList[definition.id] == definition.handler then SlashCmdList[definition.id] = nil end
    for index, alias in ipairs(aliases) do
      local key="SLASH_" .. definition.id .. index
      if _G[key] == alias then _G[key] = nil end
      if type(hash_SlashCmdList)=="table" and hash_SlashCmdList[alias:upper()]==definition.handler then
        hash_SlashCmdList[alias:upper()]=nil
      end
    end
  end
  registered={}
end

local function Apply()
  Remove()
  if not domains.active or not SlashCmdList then return end
  for _, definition in ipairs(definitions) do
    if domains:IsEnabled("shortcuts", definition.key) then
      local aliases={}
      registered[definition]=aliases
      if core.RegisterSlashSubcommand then core:RegisterSlashSubcommand(definition.command, definition.handler) end
      for _, alias in ipairs(definition.aliases) do
        local weakAuras = alias=="/wa" and C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("WeakAuras")
        if not weakAuras and not Claimed(alias) then
          aliases[#aliases+1]=alias
          _G["SLASH_" .. definition.id .. #aliases]=alias
        end
      end
      if #aliases>0 then SlashCmdList[definition.id]=definition.handler end
    end
  end
end
events:SetScript("OnEvent",function()
  core:Defer("shortcuts.apply",0,function() if domains.active then Apply() end end,"shortcuts")
end)
domains:RegisterController("shortcuts",{
  Initialize=function() events:RegisterEvent("ADDON_LOADED"); events:RegisterEvent("PLAYER_LOGIN"); Apply() end,
  Apply=Apply,
  Disable=function() events:UnregisterAllEvents(); core:CancelDeferredOwner("shortcuts"); Remove() end,
})
