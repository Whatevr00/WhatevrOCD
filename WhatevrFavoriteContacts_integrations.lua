local _, core = ...

local FavoriteContacts = core.FavoriteContacts
local UI = FavoriteContacts.UI

local Integrations = {}
FavoriteContacts.Integrations = Integrations

local PANEL_SPACING = 3

local function IsAddOnLoaded(name)
  return C_AddOns and type(C_AddOns.IsAddOnLoaded) == "function" and C_AddOns.IsAddOnLoaded(name)
end

local function CapturePoints(frame)
  if not frame then return nil end
  local points = {}
  for index = 1, frame:GetNumPoints() do points[index] = { frame:GetPoint(index) } end
  return points
end

local function RestorePoints(frame, points)
  if not frame or not points then return end
  frame:ClearAllPoints()
  for _, point in ipairs(points) do frame:SetPoint(unpack(point)) end
end

local function ApplyPanelLayout(adapter)
  if adapter.layoutApplied or not adapter.host or not adapter.container then return end
  local host = adapter.host
  adapter.originalExtraWidth = host:GetAttribute("UIPanelLayout-extraWidth")
  local originalWidth = tonumber(adapter.originalExtraWidth) or 0
  host:SetAttribute("UIPanelLayout-extraWidth", originalWidth + adapter.container:GetWidth() + PANEL_SPACING)

  adapter.container:ClearAllPoints()
  adapter.container:SetPoint("TOPLEFT", host, "TOPRIGHT", PANEL_SPACING, 0)
  adapter.container:Show()
  adapter.layoutApplied = true
  UpdateUIPanelPositions(host)
end

local function RestorePanelLayout(adapter)
  if not adapter.layoutApplied or not adapter.host then return end
  adapter.host:SetAttribute("UIPanelLayout-extraWidth", adapter.originalExtraWidth)
  adapter.originalExtraWidth = nil
  adapter.layoutApplied = false
  if adapter.container then adapter.container:Hide() end
  UpdateUIPanelPositions(adapter.host)
end

local mail = { enabled = false, attached = false }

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
  ApplyPanelLayout(mail)
  if OpenMailFrame and InboxFrame then
    if not mail.openMailPoints then mail.openMailPoints = CapturePoints(OpenMailFrame) end
    OpenMailFrame:ClearAllPoints()
    OpenMailFrame:SetPoint("TOPLEFT", InboxFrame, "TOPRIGHT", mail.container:GetWidth() + PANEL_SPACING, 0)
  end
end

local function HideMail()
  UI:HideEditor("mail")
  if OpenMailFrame and mail.openMailPoints then RestorePoints(OpenMailFrame, mail.openMailPoints) end
  mail.openMailPoints = nil
  RestorePanelLayout(mail)
end

local function AttachMail()
  if mail.attached or not mail.enabled or not MailFrame or not InboxFrame or not SendMailFrame then return false end
  mail.host = MailFrame
  mail.container = UI:CreateContainer(
    "mail",
    MailFrame,
    math.max(InboxFrame:GetFrameLevel(), SendMailFrame:GetFrameLevel()),
    SelectMailRecipient,
    DropMailItem
  )
  if not mail.container then return false end
  mail.container:Hide()
  MailFrame:HookScript("OnShow", ShowMail)
  MailFrame:HookScript("OnHide", HideMail)
  mail.attached = true
  if MailFrame:IsShown() then ShowMail() end
  return true
end

local craft = {
  enabled = false,
  attached = false,
  callbackEvents = {
    "ProfessionsCustomerOrders.RecipeSelected",
    "ProfessionsCustomerOrders.RecraftCategorySelected",
  },
}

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

local function RegisterCraftCallbacks()
  if craft.callbacksRegistered or not EventRegistry then return end
  for _, event in ipairs(craft.callbackEvents) do
    EventRegistry:RegisterCallback(event, ShowCraft, craft)
  end
  craft.callbacksRegistered = true
end

local function UnregisterCraftCallbacks()
  if not craft.callbacksRegistered or not EventRegistry then return end
  for _, event in ipairs(craft.callbackEvents) do EventRegistry:UnregisterCallback(event, craft) end
  craft.callbacksRegistered = false
end

local function AttachCraft()
  local form = GetCraftForm()
  if craft.attached or not craft.enabled or not ProfessionsCustomerOrdersFrame or not form then return false end
  craft.host = ProfessionsCustomerOrdersFrame
  craft.container = UI:CreateContainer(
    "craftOrder",
    craft.host,
    craft.host:GetFrameLevel(),
    SelectCraftRecipient
  )
  if not craft.container then return false end
  craft.container:Hide()
  craft.host:HookScript("OnHide", HideCraft)
  form:HookScript("OnShow", ShowCraft)
  form:HookScript("OnHide", HideCraft)
  craft.attached = true
  RegisterCraftCallbacks()
  if craft.host:IsShown() and form:IsShown() then ShowCraft() end
  return true
end

local loader

local function TryAttachLoadedInterfaces()
  if mail.attached then
    if mail.host and mail.host:IsShown() then ShowMail() end
  elseif IsAddOnLoaded("Blizzard_MailUI") then
    AttachMail()
  end

  if craft.attached then
    RegisterCraftCallbacks()
    if craft.host and craft.host:IsShown() then ShowCraft() end
  elseif IsAddOnLoaded("Blizzard_ProfessionsCustomerOrders") then
    AttachCraft()
  end
end

local function CreateLoader()
  if loader then return end
  loader = CreateFrame("Frame")
  loader:SetScript("OnEvent", function(_, event, addon)
    if event == "MAIL_SHOW" or addon == "Blizzard_MailUI" then AttachMail() end
    if addon == "Blizzard_ProfessionsCustomerOrders" then AttachCraft() end
    loader:UnregisterAllEvents()
    if mail.enabled and not mail.attached then loader:RegisterEvent("MAIL_SHOW") end
    if (mail.enabled and not mail.attached) or (craft.enabled and not craft.attached) then
      loader:RegisterEvent("ADDON_LOADED")
    end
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
  HideMail()
  HideCraft()
  UnregisterCraftCallbacks()
  if loader then loader:UnregisterAllEvents() end
end
