-- Manage configured BigWigs colors and Zygor waypoint preference integration.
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
local optionHookFlags = {}
local barHookFlags = {}
local widgets = setmetatable({}, { __mode="k" })
local receiver = {}
local lastPreferZygor
local SafeCall=assert(core.SafeCall,"WhatevrOCD safe call helper must load first")
local function RunIntegration(id, callback)
  return core:RunProtected("integration." .. id, "integration '" .. id .. "'", callback)
end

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

local function SafeApplyWidget(widget)
  RunIntegration("bigWigsWidget", function() ApplyWidget(widget) end)
end

local function RefreshWidgets()
  for widget in pairs(widgets) do SafeApplyWidget(widget) end
end

local function InstallOptionHooks()
  if optionHooksInstalled or not _G.LibStub then return end
  local aceGUI=LibStub("AceGUI-3.0",true)
  local base=aceGUI and rawget(aceGUI,"WidgetBase")
  if not base then return end
  if not optionHookFlags.setUserData then
    optionHookFlags.setUserData=pcall(hooksecurefunc,base,"SetUserData",function(widget,field)
      RunIntegration("bigWigsSetUserData", function()
        if field~="option" or widget.type~="CheckBox" then return end
        local option,module,key=widget:GetUserData("option"),widget:GetUserData("module"),widget:GetUserData("key")
        if not WidgetContext(widget) then return end
        core:Defer("integrations.widget." .. tostring(widget), 0, function()
          RunIntegration("bigWigsDeferredWidget", function()
            if widget:GetUserData("option")==option and widget:GetUserData("module")==module and widget:GetUserData("key")==key then SafeApplyWidget(widget) end
          end)
        end, "integrations")
      end)
    end)
  end
  if not optionHookFlags.fire then
    optionHookFlags.fire=pcall(hooksecurefunc,base,"Fire",function(widget,event)
      RunIntegration("bigWigsFire", function()
        if event~="OnValueChanged" and event~="OnValueConfirmed" then return end
        if widget.type=="ColorPicker" then RefreshWidgets(); return end
        SafeApplyWidget(widget)
        if widget.GetUserData then SafeApplyWidget(widget:GetUserData("master")) end
      end)
    end)
  end
  optionHooksInstalled=optionHookFlags.setUserData and optionHookFlags.fire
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

local function SafeApplyBar(_, _, bar, module, key)
  RunIntegration("bigWigsBar", function() ApplyBar(nil, nil, bar, module, key) end)
end

local function InstallBarHooks()
  if barHooksInstalled or not _G.BigWigsLoader or type(BigWigsLoader.RegisterMessage)~="function" then return end
  if not barHookFlags.created then
    barHookFlags.created=pcall(BigWigsLoader.RegisterMessage,receiver,"BigWigs_BarCreated",SafeApplyBar)
  end
  if not barHookFlags.emphasized then
    barHookFlags.emphasized=pcall(BigWigsLoader.RegisterMessage,receiver,"BigWigs_BarEmphasized",SafeApplyBar)
  end
  barHooksInstalled=barHookFlags.created and barHookFlags.emphasized
end

local function BigWigsEnabled()
  if not C_AddOns or not C_AddOns.GetAddOnEnableState then return true end
  local _,guid=SafeCall(UnitGUID,"player")
  local succeeded,state=SafeCall(C_AddOns.GetAddOnEnableState,"BigWigs",guid)
  return succeeded and type(state)=="number" and state>(Enum and Enum.AddOnEnableState and Enum.AddOnEnableState.None or 0)
end

local function ApplyAll()
  RunIntegration("bigWigsApply",function()
    if BigWigsEnabled() then
      local _,barsLoaded=SafeCall(C_AddOns and C_AddOns.IsAddOnLoaded,"BigWigs")
      local _,optionsLoaded=SafeCall(C_AddOns and C_AddOns.IsAddOnLoaded,"BigWigs_Options")
      if Enabled("bigWigsEnhancedBarColors") and barsLoaded then InstallBarHooks() end
      if Enabled("bigWigsAbilityNameColors") and optionsLoaded then InstallOptionHooks() end
    end
    RefreshWidgets()
  end)
  RunIntegration("waypointApply",function()
    local preferZygor = domains:Get("integrations", "preferZygorWaypoints") == true
    if lastPreferZygor ~= preferZygor then
      lastPreferZygor = preferZygor
      domains:Apply("map")
    end
  end)
end

eventFrame:SetScript("OnEvent",function(_,event,addonName)
  RunIntegration("event." .. tostring(event) .. "." .. tostring(addonName),function()
    if not domains.active then return end
    if addonName=="BigWigs" and Enabled("bigWigsEnhancedBarColors") then InstallBarHooks()
    elseif addonName=="BigWigs_Options" and Enabled("bigWigsAbilityNameColors") then InstallOptionHooks()
    elseif addonName=="ZygorGuidesViewer" or addonName=="TomTom" then domains:Apply("map") end
  end)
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
  Disable=function() core:CancelDeferredOwner("integrations"); eventFrame:UnregisterAllEvents(); RefreshWidgets() end,
})
