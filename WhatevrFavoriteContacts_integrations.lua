local _, core = ...

local FavoriteContacts = core.FavoriteContacts
local UI = FavoriteContacts.UI

local Integrations = {}
FavoriteContacts.Integrations = Integrations

local PANEL_SPACING = 3
local IsUsableObject = assert(core.IsUsableObject, "WhatevrOCD safe object helpers must load first")
local SafeMethod = assert(core.SafeMethod, "WhatevrOCD safe object helpers must load first")

local function RunIntegration(id, callback)
  return core:RunProtected("favoriteContacts.integration." .. id, "Favorite Contacts integration '" .. id .. "'", callback)
end

local function InstallScriptHook(flags, id, target, event, callback)
  if flags[id] then return true end
  local succeeded = SafeMethod(target, "HookScript", event, callback)
  if succeeded then flags[id] = true end
  return succeeded
end

local function IsAddOnLoaded(name)
  if not C_AddOns or type(C_AddOns.IsAddOnLoaded)~="function" then return false end
  local succeeded,loaded=pcall(C_AddOns.IsAddOnLoaded,name)
  return succeeded and loaded==true
end

local function CapturePoints(frame)
  if not IsUsableObject(frame) then return nil end
  local succeeded, count = SafeMethod(frame, "GetNumPoints")
  if not succeeded or type(count) ~= "number" then return nil end
  local points = {}
  for index = 1, count do
    local values = { SafeMethod(frame, "GetPoint", index) }
    if not table.remove(values, 1) then return nil end
    points[index] = values
  end
  return points
end

local function RestorePoints(frame, points)
  if not frame or not points then return end
  if not SafeMethod(frame, "ClearAllPoints") then return false end
  for _, point in ipairs(points) do
    if not SafeMethod(frame, "SetPoint", unpack(point)) then return false end
  end
  return true
end

local function ApplyPanelLayout(adapter)
  if adapter.layoutApplied then return true end
  if not adapter.host or not adapter.container then return false end
  if InCombatLockdown and InCombatLockdown() then return false end
  local host = adapter.host
  local gotAttribute, originalExtraWidth = SafeMethod(host, "GetAttribute", "UIPanelLayout-extraWidth")
  local gotWidth, containerWidth = SafeMethod(adapter.container, "GetWidth")
  if not gotAttribute or not gotWidth or type(containerWidth) ~= "number" then return false end
  local originalWidth = tonumber(originalExtraWidth) or 0
  local applied = SafeMethod(host, "SetAttribute", "UIPanelLayout-extraWidth", originalWidth + containerWidth + PANEL_SPACING)
    and SafeMethod(adapter.container, "ClearAllPoints")
    and SafeMethod(adapter.container, "SetPoint", "TOPLEFT", host, "TOPRIGHT", PANEL_SPACING, 0)
    and SafeMethod(adapter.container, "Show")
  if applied and type(UpdateUIPanelPositions) == "function" then applied = pcall(UpdateUIPanelPositions, host) end
  if not applied then
    SafeMethod(host, "SetAttribute", "UIPanelLayout-extraWidth", originalExtraWidth)
    SafeMethod(adapter.container, "Hide")
    return false
  end
  adapter.originalExtraWidth = originalExtraWidth
  adapter.layoutApplied = true
  return true
end

local function RestorePanelLayout(adapter)
  if not adapter.layoutApplied or not adapter.host then return end
  local restored = SafeMethod(adapter.host, "SetAttribute", "UIPanelLayout-extraWidth", adapter.originalExtraWidth)
  if not restored then return false end
  adapter.originalExtraWidth = nil
  adapter.layoutApplied = false
  if adapter.container then SafeMethod(adapter.container, "Hide") end
  if type(UpdateUIPanelPositions) == "function" then pcall(UpdateUIPanelPositions, adapter.host) end
  return true
end

local mail = { enabled = false, attached = false, hooks = {} }
local SafeShowMail, SafeHideMail

local function CreateMailManageButton()
  if mail.manageButton then return true end
  if not IsUsableObject(InboxFrame) then return false end
  local succeeded, button = pcall(CreateFrame, "Button", nil, InboxFrame, "UIPanelButtonTemplate")
  if not succeeded or not IsUsableObject(button) then return false end
  local gotLevel, level = SafeMethod(InboxFrame, "GetFrameLevel")
  local configured = SafeMethod(button, "SetSize", 180, 24)
    and SafeMethod(button, "SetPoint", "TOP", InboxFrame, "TOP", 0, -28)
    and SafeMethod(button, "SetText", "Manage Contacts")
    and SafeMethod(button, "SetScript", "OnClick", function()
      RunIntegration("mailManageContacts", function() UI:OpenManager() end)
    end)
  if gotLevel and type(level) == "number" then SafeMethod(button, "SetFrameLevel", level + 10) end
  if not configured then SafeMethod(button, "Hide"); return false end
  mail.manageButton = button
  return true
end

local function SelectMailRecipient(contact)
  if type(MailFrameTab_OnClick) == "function" then MailFrameTab_OnClick(nil, 2) end
  if SendMailNameEditBox then SendMailNameEditBox:SetText(contact.recipient) end
  if SendMailSubjectEditBox then SendMailSubjectEditBox:SetFocus() end
end

local function DropMailItem()
  if CursorHasItem() and type(SendMailAttachmentButton_OnDropAny) == "function" then
    SendMailAttachmentButton_OnDropAny()
  end
end

local function ShowMail()
  if not mail.enabled or not mail.attached then return end
  if not ApplyPanelLayout(mail) then return end
  if mail.manageButton then SafeMethod(mail.manageButton, "Show") end
  if OpenMailFrame and InboxFrame then
    if not mail.openMailPoints then mail.openMailPoints = CapturePoints(OpenMailFrame) end
    local gotWidth, width = SafeMethod(mail.container, "GetWidth")
    if mail.openMailPoints and gotWidth and type(width) == "number" and SafeMethod(OpenMailFrame, "ClearAllPoints") then
      SafeMethod(OpenMailFrame, "SetPoint", "TOPLEFT", InboxFrame, "TOPRIGHT", width + PANEL_SPACING, 0)
    end
  end
end

local function HideMail()
  UI:HideEditor("mail")
  if OpenMailFrame and mail.openMailPoints and RestorePoints(OpenMailFrame, mail.openMailPoints) then mail.openMailPoints = nil end
  RestorePanelLayout(mail)
end

SafeShowMail = function() RunIntegration("mailShow", ShowMail) end
SafeHideMail = function() RunIntegration("mailHide", HideMail) end

local function SafeSelectMailRecipient(contact)
  RunIntegration("mailRecipient", function() SelectMailRecipient(contact) end)
end

local function SafeDropMailItem()
  RunIntegration("mailDrop", DropMailItem)
end

local function AttachMail()
  if mail.attached or not mail.enabled or not MailFrame or not InboxFrame or not SendMailFrame then return false end
  mail.host = MailFrame
  if not mail.container then
    local gotInboxLevel, inboxLevel = SafeMethod(InboxFrame, "GetFrameLevel")
    local gotSendLevel, sendLevel = SafeMethod(SendMailFrame, "GetFrameLevel")
    if not gotInboxLevel or not gotSendLevel then return false end
    local succeeded, container = pcall(UI.CreateContainer, UI,
      "mail", MailFrame, math.max(inboxLevel, sendLevel), SafeSelectMailRecipient, SafeDropMailItem)
    if not succeeded then return false end
    mail.container = container
  end
  if not mail.container then return false end
  if not CreateMailManageButton() then return false end
  SafeMethod(mail.container, "Hide")
  InstallScriptHook(mail.hooks, "show", MailFrame, "OnShow", SafeShowMail)
  InstallScriptHook(mail.hooks, "hide", MailFrame, "OnHide", SafeHideMail)
  mail.attached = mail.hooks.show and mail.hooks.hide
  local gotShown, shown = SafeMethod(MailFrame, "IsShown")
  if mail.attached and gotShown and shown then SafeShowMail() end
  return mail.attached
end

local craft = {
  enabled = false,
  attached = false,
  hooks = {},
  callbackFlags = {},
  callbackEvents = {
    "ProfessionsCustomerOrders.RecipeSelected",
    "ProfessionsCustomerOrders.RecraftCategorySelected",
  },
}
local SafeShowCraft, SafeHideCraft

local function GetCraftForm()
  return ProfessionsCustomerOrdersFrame and ProfessionsCustomerOrdersFrame.Form
end

local function SelectCraftRecipient(contact)
  local form = GetCraftForm()
  if not form or not form.order or type(form.SetOrderRecipient) ~= "function" then return end
  form:SetOrderRecipient(Enum.CraftingOrderType.Personal)
  if form.OrderRecipientDropdown and type(form.OrderRecipientDropdown.Update) == "function" then
    form.OrderRecipientDropdown:Update()
  end
  if form.OrderRecipientTarget then
    form.OrderRecipientTarget:SetText(contact.recipient)
    form.OrderRecipientTarget:SetFocus()
    form.OrderRecipientTarget:SetCursorPosition(form.OrderRecipientTarget:GetNumLetters())
  end
end

local function ShowCraft()
  if not craft.enabled or not craft.attached then return end
  local form = GetCraftForm()
  if not form or not form:IsShown() or not form.order then return end
  ApplyPanelLayout(craft)
end

local function HideCraft()
  UI:HideEditor("craftOrder")
  RestorePanelLayout(craft)
end

SafeShowCraft = function() RunIntegration("craftShow", ShowCraft) end
SafeHideCraft = function() RunIntegration("craftHide", HideCraft) end

local function SafeSelectCraftRecipient(contact)
  RunIntegration("craftRecipient", function() SelectCraftRecipient(contact) end)
end

local function RegisterCraftCallbacks()
  if craft.callbacksRegistered or not EventRegistry then return end
  for _, event in ipairs(craft.callbackEvents) do
    if not craft.callbackFlags[event] then
      local succeeded = pcall(EventRegistry.RegisterCallback, EventRegistry, event, SafeShowCraft, craft)
      if succeeded then craft.callbackFlags[event] = true end
    end
  end
  craft.callbacksRegistered = true
  for _, event in ipairs(craft.callbackEvents) do
    if not craft.callbackFlags[event] then craft.callbacksRegistered = false; break end
  end
  return craft.callbacksRegistered
end

local function UnregisterCraftCallbacks()
  if not EventRegistry then return end
  for _, event in ipairs(craft.callbackEvents) do
    if craft.callbackFlags[event] then
      local succeeded = pcall(EventRegistry.UnregisterCallback, EventRegistry, event, craft)
      if succeeded then craft.callbackFlags[event] = nil end
    end
  end
  craft.callbacksRegistered = false
end

local function AttachCraft()
  local form = GetCraftForm()
  if craft.attached or not craft.enabled or not ProfessionsCustomerOrdersFrame or not form then return false end
  craft.host = ProfessionsCustomerOrdersFrame
  if not craft.container then
    local gotLevel, level = SafeMethod(craft.host, "GetFrameLevel")
    if not gotLevel then return false end
    local succeeded, container = pcall(UI.CreateContainer, UI, "craftOrder", craft.host, level, SafeSelectCraftRecipient)
    if not succeeded then return false end
    craft.container = container
  end
  if not craft.container then return false end
  SafeMethod(craft.container, "Hide")
  InstallScriptHook(craft.hooks, "hostHide", craft.host, "OnHide", SafeHideCraft)
  InstallScriptHook(craft.hooks, "formShow", form, "OnShow", SafeShowCraft)
  InstallScriptHook(craft.hooks, "formHide", form, "OnHide", SafeHideCraft)
  craft.attached = craft.hooks.hostHide and craft.hooks.formShow and craft.hooks.formHide
  if not craft.attached then return false end
  RegisterCraftCallbacks()
  local gotHostShown, hostShown = SafeMethod(craft.host, "IsShown")
  local gotFormShown, formShown = SafeMethod(form, "IsShown")
  if gotHostShown and hostShown and gotFormShown and formShown then SafeShowCraft() end
  return true
end

local loader

local function TryAttachLoadedInterfaces()
  if mail.attached then
    local gotShown, shown = SafeMethod(mail.host, "IsShown")
    if gotShown and shown then SafeShowMail() end
  elseif IsAddOnLoaded("Blizzard_MailUI") then
    AttachMail()
  end

  if craft.attached then
    RegisterCraftCallbacks()
    local gotShown, shown = SafeMethod(craft.host, "IsShown")
    if gotShown and shown then SafeShowCraft() end
  elseif IsAddOnLoaded("Blizzard_ProfessionsCustomerOrders") then
    AttachCraft()
  end
end

local function CreateLoader()
  if loader then return end
  loader = CreateFrame("Frame")
  loader:SetScript("OnEvent", function(_, event, addon)
    RunIntegration("loader." .. tostring(event),function()
      if event == "MAIL_SHOW" or addon == "Blizzard_MailUI" then AttachMail() end
      if addon == "Blizzard_ProfessionsCustomerOrders" then AttachCraft() end
      loader:UnregisterAllEvents()
      if mail.enabled and not mail.attached then loader:RegisterEvent("MAIL_SHOW") end
      if (mail.enabled and not mail.attached) or (craft.enabled and not craft.attached) then loader:RegisterEvent("ADDON_LOADED") end
    end)
  end)
end

local function RefreshLoaderEvents()
  if not loader then return end
  loader:UnregisterAllEvents()
  if mail.enabled and not mail.attached then loader:RegisterEvent("MAIL_SHOW") end
  if (mail.enabled and not mail.attached) or (craft.enabled and not craft.attached) then
    loader:RegisterEvent("ADDON_LOADED")
  end
end

function Integrations:Initialize()
  mail.enabled, craft.enabled = true, true
  CreateLoader()
  TryAttachLoadedInterfaces()
  RefreshLoaderEvents()
end

function Integrations:Shutdown()
  mail.enabled, craft.enabled = false, false
  SafeHideMail()
  SafeHideCraft()
  if mail.manageButton then SafeMethod(mail.manageButton, "Hide") end
  UnregisterCraftCallbacks()
  if loader then loader:UnregisterAllEvents() end
end
