-- Dressing-room item buttons and model controls adapted from Leatrix Plus by Leatrix.
local _, core = ...
local domains = assert(core.FeatureDomains)
local Read, Field = core.SafeCallValues, core.SafeFieldValue
domains:RegisterDomain("dressingRoom", "dressingRoom", { enabled=true, itemButtons=true, zoomSpeed=3 })
local events = CreateFrame("Frame")
local scenes, controls, buttons = {}, {}, {}
local hookedDressUp
local slots = {"HeadSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "ShirtSlot", "TabardSlot", "WristSlot", "HandsSlot", "WaistSlot", "LegsSlot", "FeetSlot", "MainHandSlot", "SecondaryHandSlot"}
local function Enabled() return domains:IsEnabled("dressingRoom", "enabled") end
local function Actor()
  local scene = DressUpFrame and DressUpFrame.ModelScene
  return scene and Read(scene.GetPlayerActor, scene)
end
local function RefreshButtons()
  local actor = Actor()
  for _, button in ipairs(buttons) do
    button.itemLink = nil
    local transmog = actor and Read(actor.GetItemTransmogInfo, actor, button.slotID)
    local appearance = Field(transmog, "appearanceID")
    local info = appearance and Read(C_TransmogCollection and C_TransmogCollection.GetAppearanceSourceInfo, appearance)
    button.itemLink = Field(info, "itemLink")
    if appearance and Read(C_TransmogCollection and C_TransmogCollection.IsAppearanceHiddenVisual, appearance) == true then
      button.icon:SetAtlas("transmog-icon-hidden")
    else button.icon:SetTexture(Field(info, "icon") or button.slotTexture) end
    button:SetShown(Enabled() and domains:Get("dressingRoom", "itemButtons") == true)
  end
end
local function CreateButtons()
  local frame = DressUpFrame
  if not frame or not frame.ModelScene or not C_PaperDollInfo then return end
  if #buttons == 0 then
    for index, slot in ipairs(slots) do
      local slotID, texture = Read(C_PaperDollInfo.GetInventorySlotInfo, slot)
      if slotID then
        local button = CreateFrame("Button", nil, DressUpFrameResetButton or frame)
        button.slotID, button.slotTexture = slotID, texture
        button:SetSize(35, 35)
        local left = index <= 7
        button:SetPoint(left and "TOPLEFT" or "TOPRIGHT", frame, left and "TOPLEFT" or "TOPRIGHT", left and 10 or -12, -70 - 40 * (left and (index-1) or (index-8)))
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetAllPoints()
        button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
        button:RegisterForClicks("LeftButtonUp")
        button:SetScript("OnClick", function(self)
          if not Enabled() or not domains:Get("dressingRoom", "itemButtons") then return end
          local actor = Actor()
          if actor then core.SafeCall(actor.UndressSlot, actor, self.slotID); core.SafeCall(actor.SetSheathed, actor, true) end
          RefreshButtons()
        end)
        button:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          if self.itemLink then GameTooltip:SetHyperlink(self.itemLink)
          else GameTooltip:SetText(_G[slot:upper()] or slot) end
          GameTooltip:AddLine("Click to remove this item from the preview.", 0.8, 0.8, 0.8)
          GameTooltip:Show()
        end)
        button:SetScript("OnLeave", GameTooltip_Hide)
        buttons[#buttons + 1] = button
      end
    end
  end
  if not hookedDressUp then
    frame:HookScript("OnShow", function() if Enabled() then RefreshButtons() end end)
    local dropdown = frame.CustomSetDropdown
    if dropdown and type(dropdown.UpdateSaveButton) == "function" then
      hooksecurefunc(dropdown, "UpdateSaveButton", function() if Enabled() then RefreshButtons() end end)
    end
    hookedDressUp = true
  end
  RefreshButtons()
end
local function InstallScene(scene)
  if not scene or not scene.GetScript or not scene.SetScript then return end
  if not scenes[scene] then
    local state = { original=scene:GetScript("OnMouseWheel") }
    state.wrapper = function(self, delta, ...)
      local speed = Enabled() and domains:Get("dressingRoom", "zoomSpeed") or 1
      if type(speed) ~= "number" or speed ~= speed then speed=3 end
      speed = math.max(1, math.min(10, math.floor(speed)))
      for _ = 1, speed do
        if state.original then state.original(self, delta, ...)
        elseif self.activeCamera then core.SafeCall(self.activeCamera.OnMouseWheel, self.activeCamera, delta) end
      end
    end
    scenes[scene] = state
    scene:SetScript("OnMouseWheel", state.wrapper)
  end
  local control = scene.ControlFrame
  if control and not controls[control] then
    local state = { shown=control:IsShown(), active=true }
    controls[control] = state
    control:HookScript("OnShow", function(self)
      if Enabled() and state.active then state.shown=true; self:Hide() end
    end)
    control:Hide()
  end
end
local function Restore()
  for scene, state in pairs(scenes) do
    if scene:GetScript("OnMouseWheel") == state.wrapper then scene:SetScript("OnMouseWheel", state.original) end
    scenes[scene] = nil
  end
  for control, state in pairs(controls) do
    if state.active then
      state.active=false
      if state.shown then control:Show() end
    end
  end
  for _, button in ipairs(buttons) do button:Hide() end
end
local function Apply()
  events:UnregisterAllEvents()
  if not Enabled() then Restore(); return end
  -- Existing control hooks are reused, and their callbacks check the current setting.
  for control, state in pairs(controls) do
    if not state.active then state.shown=control:IsShown(); state.active=true end
    control:Hide()
  end
  InstallScene(CharacterModelScene)
  InstallScene(DressUpFrame and DressUpFrame.ModelScene)
  InstallScene(MountJournal and MountJournal.MountDisplay and MountJournal.MountDisplay.ModelScene)
  InstallScene(PetJournalPetCard and PetJournalPetCard.modelScene)
  InstallScene(TransmogFrame and TransmogFrame.CharacterPreview and TransmogFrame.CharacterPreview.ModelScene)
  CreateButtons()
  events:RegisterEvent("ADDON_LOADED")
end
events:SetScript("OnEvent", function()
  core:RunProtected("dressingRoom.load", "Dressing room integration", Apply)
end)
domains:RegisterController("dressingRoom", {
  Initialize=Apply, Apply=Apply,
  Disable=function() events:UnregisterAllEvents(); Restore() end,
})
