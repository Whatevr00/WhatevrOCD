local addonName, core = ...

local trackedTooltips = setmetatable({}, { __mode = "k" })
local WhID_Enabled = true

local LABEL_COLOR = { r = 0.60, g = 0.80, b = 1.00 }
local VALUE_COLOR = { r = 1.00, g = 0.82, b = 0.00 }

local GetSpellInfo = GetSpellInfo
local GetCurrencyInfo = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo

local LABELS = {
  item = "Item ID", currency = "Currency ID",
  achievement = "Achievement ID", quest = "Quest ID",
  spell = "Spell ID", aura = "Spell ID",
}

local LINK_KIND = {
  item = "item", currency = "currency", spell = "spell",
  achievement = "achievement", quest = "quest", questid = "quest",
}

local function ClearFlags(tip)
  tip.__WhID_item, tip.__WhID_currency, tip.__WhID_spell = nil, nil, nil
  tip.__WhID_isAura, tip.__WhID_achv, tip.__WhID_quest = nil, nil, nil
  tip.__WhID_link, tip.__WhID_lastLabel = nil, nil
end

local function AlreadyHasIDLine(tip, label)
  if tip.__WhID_lastLabel == label then return true end
  local name = tip.__WhID_name or tip:GetName()
  tip.__WhID_name = name
  if not name then return false end
  local n = tip:NumLines()
  for i = n, 1, -1 do
    local fs = _G[name .. "TextLeft" .. i]
    local txt = fs and fs:GetText()
    if txt and txt:find(label, 1, true) then
      tip.__WhID_lastLabel = label
      return true
    end
  end
  return false
end

local function AddIDLineIfEnabled(tip, kind, id)
  if not WhID_Enabled then return end
  if not tip or not tip:IsShown() then return end
  local numID = tonumber(id)
  if not numID then return end

  local label = LABELS[kind] or "Spell ID"
  if AlreadyHasIDLine(tip, label) then return end

  tip:AddDoubleLine(
    label .. ":",
    numID,
    LABEL_COLOR.r, LABEL_COLOR.g, LABEL_COLOR.b,
    VALUE_COLOR.r, VALUE_COLOR.g, VALUE_COLOR.b
  )
  tip.__WhID_lastLabel = label
  tip:Show()
end

local function RebuildTooltip(tip)
  if not tip or not tip:IsShown() then return end

  if tip.__WhID_link then
    tip:ClearLines()
    tip:SetHyperlink(tip.__WhID_link)
  elseif tip.__WhID_currency then
    tip:ClearLines()
    if tip.SetCurrencyByID then
      tip:SetCurrencyByID(tip.__WhID_currency)
    else
      local info = GetCurrencyInfo and GetCurrencyInfo(tip.__WhID_currency)
      tip:AddLine((info and info.name) or "Currency", 1, 1, 1)
    end
  elseif tip.__WhID_spell then
    local sid = tonumber(tip.__WhID_spell)
    if sid then
      tip:ClearLines()
      if tip.SetSpellByID then
        tip:SetSpellByID(sid)
      else
        tip:AddLine(GetSpellInfo(sid) or "Spell", 1, 1, 1)
      end
    end
  end

  if tip.__WhID_item then AddIDLineIfEnabled(tip, "item", tip.__WhID_item)
  elseif tip.__WhID_currency then AddIDLineIfEnabled(tip, "currency", tip.__WhID_currency)
  elseif tip.__WhID_achv then AddIDLineIfEnabled(tip, "achievement", tip.__WhID_achv)
  elseif tip.__WhID_quest then AddIDLineIfEnabled(tip, "quest", tip.__WhID_quest)
  elseif tip.__WhID_spell then AddIDLineIfEnabled(tip, tip.__WhID_isAura and "aura" or "spell", tip.__WhID_spell)
  end
end

local function RefreshAllTracked()
  for tip in pairs(trackedTooltips) do
    if tip:IsShown() then
      tip.__WhID_lastLabel = nil
      RebuildTooltip(tip)
    end
  end
end

local function OnTooltipCleared(self)
  ClearFlags(self)
  trackedTooltips[self] = nil
end

local function OnTooltipHide(self)
  ClearFlags(self)
  trackedTooltips[self] = nil
end

local function HookTip(tip)
  if not tip or tip.__WhID_hooked then return end
  tip:HookScript("OnTooltipCleared", OnTooltipCleared)
  tip:HookScript("OnHide", OnTooltipHide)
  tip.__WhID_hooked = true
end

local function OnTooltipSetHyperlink(self, link)
  if not link then return end
  local t, idStr = link:match("^([^:]+):(%d+)")
  local id = tonumber(idStr)
  if not id then return end

  ClearFlags(self)
  self.__WhID_link = link
  trackedTooltips[self] = true

  local kind = LINK_KIND[t] or "spell"
  if kind == "item" then
    self.__WhID_item = id
  elseif kind == "currency" then
    self.__WhID_currency = id
  elseif kind == "spell" then
    self.__WhID_spell, self.__WhID_isAura = id, nil
  elseif kind == "achievement" then
    self.__WhID_achv = id
  elseif kind == "quest" then
    self.__WhID_quest = id
  end

  AddIDLineIfEnabled(self, kind, id)
end

local function InstallTooltipIDHooks()
  HookTip(GameTooltip)
  HookTip(ItemRefTooltip)
  if ShoppingTooltip1 then HookTip(ShoppingTooltip1) end
  if ShoppingTooltip2 then HookTip(ShoppingTooltip2) end

  if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    local function track(tip)
      ClearFlags(tip)
      trackedTooltips[tip] = true
    end

    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
      local id = data and tonumber(data.id)
      if not tip or not id then return end
      track(tip)
      tip.__WhID_item, tip.__WhID_link = id, data.hyperlink
      AddIDLineIfEnabled(tip, "item", id)
    end)

    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Currency, function(tip, data)
      local id = data and tonumber(data.id)
      if not tip or not id then return end
      track(tip)
      tip.__WhID_currency = id
      AddIDLineIfEnabled(tip, "currency", id)
    end)

    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell, function(tip, data)
      if not tip or not data then return end
      local id = tonumber(data.id or data.spellID)
      if not id then return end
      track(tip)
      tip.__WhID_spell, tip.__WhID_isAura, tip.__WhID_link = id, nil, data.hyperlink
      AddIDLineIfEnabled(tip, "spell", id)
    end)

    if Enum.TooltipDataType.UnitAura then
      TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.UnitAura, function(tip, data)
        if not tip or not data then return end
        local id = tonumber(data.spellId or data.spellID)
        if not id then return end
        track(tip)
        tip.__WhID_spell, tip.__WhID_isAura, tip.__WhID_link = id, true, nil
        AddIDLineIfEnabled(tip, "aura", id)
      end)
    end

    if Enum.TooltipDataType.Achievement then
      TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Achievement, function(tip, data)
        local id = data and tonumber(data.id)
        if not tip or not id then return end
        track(tip)
        tip.__WhID_achv, tip.__WhID_link = id, data.hyperlink
        AddIDLineIfEnabled(tip, "achievement", id)
      end)
    end

    if Enum.TooltipDataType.Quest then
      TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Quest, function(tip, data)
        if not tip or not data then return end
        local id = tonumber(data.id or data.questID)
        if not id then return end
        track(tip)
        tip.__WhID_quest, tip.__WhID_link = id, data.hyperlink
        AddIDLineIfEnabled(tip, "quest", id)
      end)
    end
  end

  if GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetHyperlink") then
    GameTooltip:HookScript("OnTooltipSetHyperlink", OnTooltipSetHyperlink)
  end
  if ItemRefTooltip.HasScript and ItemRefTooltip:HasScript("OnTooltipSetHyperlink") then
    ItemRefTooltip:HookScript("OnTooltipSetHyperlink", OnTooltipSetHyperlink)
  end
  if ShoppingTooltip1 and ShoppingTooltip1.HasScript and ShoppingTooltip1:HasScript("OnTooltipSetHyperlink") then
    ShoppingTooltip1:HookScript("OnTooltipSetHyperlink", OnTooltipSetHyperlink)
  end
  if ShoppingTooltip2 and ShoppingTooltip2.HasScript and ShoppingTooltip2:HasScript("OnTooltipSetHyperlink") then
    ShoppingTooltip2:HookScript("OnTooltipSetHyperlink", OnTooltipSetHyperlink)
  end

  RefreshAllTracked()
end

local module = {
  id = "tooltipid",
  name = "Tooltip ID",
  description = "Show item/spell/currency/quest IDs in tooltips.",
  defaultEnabled = false,
  showInModules = false,
}

function module:OnEnable()
  InstallTooltipIDHooks()
end

if core and type(core.RegisterModule) == "function" then
  core:RegisterModule(module.id, module)
else
  local startup = CreateFrame("Frame")
  startup:RegisterEvent("ADDON_LOADED")
  startup:SetScript("OnEvent", function(_, _, loadedAddon)
    if loadedAddon == addonName then
      module:OnEnable()
    end
  end)
end
