local _, core = ...
local domains = assert(core.FeatureDomains, "WhatevrFeatureDomains.lua must load first")

local DEFAULTS = {
  preferZygorWaypoints = false,
  bigWigsAbilityNameColors = false,
  bigWigsEnhancedBarColors = false,
}

domains:RegisterDomain("integrations", "integrations", DEFAULTS)

local eventFrame = CreateFrame("Frame")
local optionHooksInstalled = false
local barHooksInstalled = false
local widgets = setmetatable({}, { __mode="k" })
local receiver = {}
local lastPreferZygor

local function Enabled(key)
  return domains:IsEnabled("integrations",key)
end

local function ColorsEqual(left,right)
  return type(left)=="table" and type(right)=="table" and left[1]==right[1] and left[2]==right[2] and left[3]==right[3] and left[4]==right[4]
end

local function HasCustomBarColor(colors,module,key)
  local profile=colors.db and colors.db.profile and colors.db.profile.barColor
  local saved=profile and rawget(profile,module.name)
  saved=saved and rawget(saved,key)
  if not saved then return false end
  local defaults=colors.db and colors.db.defaults
  local default=defaults and defaults.profile and defaults.profile.barColor
  default=default and default["*"] and default["*"]["*"]
  if not default then return true end
  return not ColorsEqual(saved,default)
end

local function ResolveColor(module,key,enhanced)
  local bigWigs=_G.BigWigs
  local colors=bigWigs and bigWigs.GetPlugin and bigWigs:GetPlugin("Colors",true)
  if not colors or type(module)~="table" or key==nil then return end
  local r,g,b,a=colors:GetColor("barColor",module,key)
  if not enhanced or HasCustomBarColor(colors,module,key) then return r,g,b,a end
  local options=module.colorOptions and module.colorOptions[key]
  local messageColor=type(options)=="table" and options[1] or options
  if type(messageColor)=="string" then r,g,b=colors:GetColor(messageColor,module,key); a=1 end
  return r,g,b,a
end

local function WidgetContext(widget)
  local bigWigs=_G.BigWigs
  if not bigWigs or not widget or widget.type~="CheckBox" or not widget.text or type(widget.GetUserData)~="function" then return end
  local option,module,key=widget:GetUserData("option"),widget:GetUserData("module"),widget:GetUserData("key")
  if option==nil or type(module)~="table" or key==nil or type(module.moduleName)~="string" or not bigWigs.GetBossModule or bigWigs:GetBossModule(module.moduleName,true)~=module or type(module.toggleOptions)~="table" then return end
  if (type(option)=="table" and option[1] or option)~=key then return end
  for _,registered in next,module.toggleOptions do if (type(registered)=="table" and registered[1] or registered)==key then return module,key end end
end

local function ApplyWidget(widget)
  local module,key=WidgetContext(widget)
  if not module then return end
  widgets[widget]=true
  if not Enabled("bigWigsAbilityNameColors") then widget.text:SetTextColor(1,0.82,0); return end
  local r,g,b,a=ResolveColor(module,key,Enabled("bigWigsEnhancedBarColors"))
  if r then widget.text:SetTextColor(r,g,b,a or 1) end
end

local function RefreshWidgets()
  for widget in pairs(widgets) do ApplyWidget(widget) end
end

local function InstallOptionHooks()
  if optionHooksInstalled or not _G.LibStub then return end
  local aceGUI=LibStub("AceGUI-3.0",true)
  local base=aceGUI and rawget(aceGUI,"WidgetBase")
  if not base then return end
  optionHooksInstalled=true
  hooksecurefunc(base,"SetUserData",function(widget,field)
    if field~="option" or widget.type~="CheckBox" then return end
    local option,module,key=widget:GetUserData("option"),widget:GetUserData("module"),widget:GetUserData("key")
    if not WidgetContext(widget) then return end
    C_Timer.After(0,function()
      if widget:GetUserData("option")==option and widget:GetUserData("module")==module and widget:GetUserData("key")==key then ApplyWidget(widget) end
    end)
  end)
  hooksecurefunc(base,"Fire",function(widget,event)
    if event~="OnValueChanged" and event~="OnValueConfirmed" then return end
    if widget.type=="ColorPicker" then RefreshWidgets(); return end
    ApplyWidget(widget)
    if widget.GetUserData then ApplyWidget(widget:GetUserData("master")) end
  end)
end

local function ApplyBar(_,_,bar,module,key)
  if not Enabled("bigWigsEnhancedBarColors") or not bar then return end
  module=module or (bar.Get and bar:Get("bigwigs:module")); key=key or (bar.Get and bar:Get("bigwigs:option"))
  local r,g,b,a=ResolveColor(module,key,true)
  if r and bar.SetColor then
    bar:SetColor(r,g,b,a or 1)
    local swipe=bar.Get and bar:Get("ToriWhite:swipe")
    if swipe and swipe.SetSwipeColor then swipe:SetSwipeColor(r,g,b,0.9) end
  end
end

local function InstallBarHooks()
  if barHooksInstalled or not _G.BigWigsLoader or type(BigWigsLoader.RegisterMessage)~="function" then return end
  barHooksInstalled=true
  BigWigsLoader.RegisterMessage(receiver,"BigWigs_BarCreated",ApplyBar)
  BigWigsLoader.RegisterMessage(receiver,"BigWigs_BarEmphasized",function(_,_,bar) ApplyBar(nil,nil,bar) end)
end

local function BigWigsEnabled()
  if not C_AddOns or not C_AddOns.GetAddOnEnableState then return true end
  local state=C_AddOns.GetAddOnEnableState("BigWigs",UnitGUID("player"))
  return state and state>Enum.AddOnEnableState.None
end

local function ApplyAll()
  if BigWigsEnabled() then
    if Enabled("bigWigsEnhancedBarColors") and C_AddOns.IsAddOnLoaded("BigWigs") then InstallBarHooks() end
    if Enabled("bigWigsAbilityNameColors") and C_AddOns.IsAddOnLoaded("BigWigs_Options") then InstallOptionHooks() end
  end
  RefreshWidgets()
  local preferZygor = domains:Get("integrations", "preferZygorWaypoints") == true
  if lastPreferZygor ~= preferZygor then
    lastPreferZygor = preferZygor
    domains:Apply("map")
  end
end

eventFrame:SetScript("OnEvent",function(_,_,addonName)
  if not domains.active then return end
  if addonName=="BigWigs" and Enabled("bigWigsEnhancedBarColors") then InstallBarHooks()
  elseif addonName=="BigWigs_Options" and Enabled("bigWigsAbilityNameColors") then InstallOptionHooks()
  elseif addonName=="ZygorGuidesViewer" or addonName=="TomTom" then domains:Apply("map") end
end)

local function RefreshEvents()
  eventFrame:UnregisterAllEvents()
  if not domains.active then return end
  if Enabled("preferZygorWaypoints") or Enabled("bigWigsAbilityNameColors") or Enabled("bigWigsEnhancedBarColors") then
    eventFrame:RegisterEvent("ADDON_LOADED")
  end
end

domains:RegisterController("integrations",{
  Initialize=function() RefreshEvents(); ApplyAll() end,
  Apply=function() RefreshEvents(); ApplyAll() end,
  Disable=function() eventFrame:UnregisterAllEvents(); RefreshWidgets() end,
})
