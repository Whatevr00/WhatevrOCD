-- Bundled Masque skins and optional Blizzard action-button integration.

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrMasqueSkins.lua
-- Register the bundled Masque skins when Masque is available.

local addonName = ...
local libraryRead, masque = pcall(function() return LibStub and LibStub("Masque", true) or nil end)
masque = libraryRead and masque or nil
if not masque then return end

local metadataRead,version=pcall(C_AddOns and C_AddOns.GetAddOnMetadata,addonName,"Version")
version=metadataRead and version or "1.0.0"
local texturePath = [[Interface\AddOns\WhatevrOCD\Textures\]]
local function AddSkin(name,definition,replace)
  local succeeded=pcall(masque.AddSkin,masque,name,definition,replace)
  return succeeded
end

AddSkin("Cooldown Manager", {
  Shape="Blizzard", API_VERSION=110210,
  Description="Replicates Blizzard's cooldown manager", Version=version, Author="Felicific",
  Mask={Atlas="UI-HUD-CoolDownManager-Mask",SetAllPoints=true},
  Icon={Width=36,Height=36,UseMask=true},
  Normal={Atlas="UI-HUD-CoolDownManager-IconOverlay",Width=48,Height=48},
  Cooldown={
    Texture=[[Interface\HUD\UI-HUD-CoolDownManager-Icon-Swipe]],Color={0,0,0,0.7},SetAllPoints=true,
    EdgeTexture=[[Interface\Cooldown\UI-HUD-ActionBar-SecondaryCooldown]],
  },
})

AddSkin("Blizzard Modern - Dark", {
  API_VERSION=110210, Shape="Blizzard", Template="Blizzard Modern",
  Author="Jeremy Batten", Version=version,
  Description="Blizzard's modern button style with a darker graphite frame.",

  Backdrop={
    Atlas="UI-HUD-ActionBar-IconFrame-Slot",Color={0.16,0.18,0.22,1},
    Backpack={Hide=true},
    BagSlot={
      Texture=[[Interface\AddOns\Masque\Textures\Backdrop\Slot-Modern]],
      Color={0.16,0.18,0.22,1},UseMask=true,SetAllPoints=true,
    },
    Item={Atlas="bags-item-slot64",Color={0.16,0.18,0.22,1}},
  },
  Normal={
    Atlas="UI-HUD-ActionBar-IconFrame",Color={0.38,0.42,0.5,1},
    Width=37,Height=36,OffsetX=1,OffsetY=-0.5,
    Aura={Hide=true},
    Backpack={Atlas="bag-main",Color={0.38,0.42,0.5,1},UseStates=true},
    BagSlot={Atlas="bag-border",Color={0.38,0.42,0.5,1},SetAllPoints=true,UseStates=true},
    Item={
      Atlas="UI-HUD-ActionBar-IconFrame",Color={0.38,0.42,0.5,1},
      Width=37,Height=36,OffsetX=1,OffsetY=-0.5,UseStates=true,
    },
    ReagentBag={Atlas="bag-reagent-border",Color={0.38,0.42,0.5,1},SetAllPoints=true,UseStates=true},
  },
  Pushed={
    Atlas="UI-HUD-ActionBar-IconFrame-Down",Color={0.26,0.3,0.38,1},
    Width=37,Height=36,OffsetX=1,OffsetY=-0.5,
    Backpack={Atlas="bag-main",Color={0.26,0.3,0.38,1}},
    BagSlot={Atlas="bag-border",Color={0.26,0.3,0.38,1},SetAllPoints=true},
    Item={Atlas="UI-HUD-ActionBar-IconFrame-Down",Color={0.26,0.3,0.38,1}},
    ReagentBag={Atlas="bag-reagent-border",Color={0.26,0.3,0.38,1},SetAllPoints=true},
  },
})

AddSkin("Kenzo", {
  Author="icw82", Version=version, API_VERSION=110210, Shape="Square",
  Description="A clean graphite skin with restrained, modern interaction accents.",

  Mask={Texture=[[Interface\AddOns\Masque\Textures\Square\Mask]],Width=36,Height=36,Anchor="Icon"},
  Icon={Width=36,Height=36,TexCoords={0.07,0.93,0.07,0.93},UseMask=true},
  Backdrop={Width=36,Height=36,Color={1,1,1,1},Texture=texturePath.."Backdrop",UseMask=true},
  Normal={Width=44,Height=44,Texture=texturePath.."Normal"},
  Gloss={Width=64,Height=64,Color={1,1,1,0.7},Texture=texturePath.."Gloss"},
  Highlight={Width=64,Height=64,BlendMode="ADD",Color={0.18,0.72,1,0.85},Texture=texturePath.."Highlight"},
  Checked={Width=64,Height=64,BlendMode="ADD",Color={0.15,0.78,1,0.95},Texture=texturePath.."Checked"},
  SlotHighlight="Checked",
  Border={Width=64,Height=64,BlendMode="ADD",Color={1,1,1,0.8},Texture=texturePath.."Checked"},
  Pushed={Width=64,Height=64,Color={1,1,1,1},Texture=texturePath.."Pushed"},
  Flash={Width=64,Height=64,BlendMode="ADD",Color={1,0.18,0.08,0.8},Texture=texturePath.."Checked"},
  Disabled={Width=36,Height=36,Color={0.12,0.14,0.18,0.62},UseColor=true,UseMask=true},
  NewAction={Width=64,Height=64,BlendMode="ADD",Color={0.3,0.85,1,0.65},Texture=texturePath.."Checked"},
  SpellHighlight="NewAction",
  ContextOverlay={Width=36,Height=36,Color={0,0,0,0.78},UseColor=true,UseMask=true},
  SearchOverlay="ContextOverlay",

  Cooldown={
    Texture=[[Interface\AddOns\Masque\Textures\Square\Mask]],
    EdgeTexture=[[Interface\AddOns\Masque\Textures\Square\Edge]],
    Color={0,0,0,0.78},Width=34,Height=34,Anchor="Icon",
  },
  CooldownLoC={
    Texture=[[Interface\AddOns\Masque\Textures\Square\Mask]],
    EdgeTexture=[[Interface\AddOns\Masque\Textures\Square\Edge-LoC]],
    Color={0.2,0,0,0.82},Width=34,Height=34,Anchor="Icon",
  },
  ChargeCooldown={
    EdgeTexture=[[Interface\AddOns\Masque\Textures\Square\Edge]],
    Width=34,Height=34,Anchor="Icon",
  },

  AutoCastable={Width=64,Height=64,BlendMode="ADD",Color={0.25,0.82,1,1},Texture=texturePath.."AutoCastable"},
  AutoCastShine={Width=36,Height=36},
  AutoCast_Frame={Width=40,Height=40},
  AutoCast_Shine={Width=49,Height=49},
  AutoCast_Mask={Texture=[[Interface\AddOns\Masque\Textures\Square\AutoCast-Mask]],Width=34,Height=34},
  AutoCast_Corners={Atlas="UI-HUD-ActionBar-PetAutoCast-Corners",Width=40,Height=40},

  Name={Width=36,Height=10,Anchor="Icon",OffsetY=3},
  Count={Width=36,Height=10,Anchor="Icon",OffsetX=-3,OffsetY=3},
  HotKey={Width=36,Height=10,Anchor="Icon",OffsetX=-3,OffsetY=-4},
  SpellAlert={
    Width=40,Height=40,
    AltGlow={Width=46,Height=46},
    Classic={Width=34,Height=34},
    Modern={Width=34,Height=34},
    ["Modern-Lite"]={Width=33,Height=33},
  },
  AssistedCombatHighlight={Width=46,Height=46},
}, true)
-- END FEATURE: WhatevrMasqueSkins.lua
  end
  InitializeFeature(...)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrMasqueBlizzardBars.lua
-- Blizzard button support adapted from MasqueBlizzBars 12.1.5.0 by SimGuy.
-- Copyright (c) 2022 - 2026 SimGuy. MIT: licenses/MasqueBlizzBars.txt.
-- Keep its Masque group namespace and IDs so existing saved skins still resolve.
local _, core = ...
local bridge = {}
core.MasqueBlizzardBars = bridge
local masque, started, restricted, pendingPetBattle
local groups, seen, hooked = {}, setmetatable({}, {__mode="k"}), setmetatable({}, {__mode="k"})
local definitions = {
  {"ActionBar", "Action Bar 1", "ActionButton", 12},
  {"MultiBarBottomLeft", "Action Bar 2", "MultiBarBottomLeftButton", 12},
  {"MultiBarBottomRight", "Action Bar 3", "MultiBarBottomRightButton", 12},
  {"MultiBarLeft", "Action Bar 4", "MultiBarLeftButton", 12},
  {"MultiBarRight", "Action Bar 5", "MultiBarRightButton", 12},
  {"MultiBar5", "Action Bar 6", "MultiBar5Button", 12},
  {"MultiBar6", "Action Bar 7", "MultiBar6Button", 12},
  {"MultiBar7", "Action Bar 8", "MultiBar7Button", 12},
  {"PetBar", "Pet Bar", "PetActionButton", 10},
  {"PossessBar", "Possess Bar", "PossessButton", 2},
  {"StanceBar", "Stance Bar", "StanceButton", 10},
  {"OverrideActionBar", "Vehicle Bar", "OverrideActionBarButton", 6},
  {"SpellFlyout", "Spell Flyouts", "SpellFlyoutPopupButton"},
  {"ExtraAbilityContainer", "Extra Ability Buttons"},
  {"PetBattleFrame", "Pet Battle Bar"},
  {"BuffBarCooldownViewer", "Tracked Bars", viewer=true, buff=true, bar=true},
  {"BuffIconCooldownViewer", "Tracked Buffs", viewer=true, buff=true},
  {"EssentialCooldownViewer", "Essential Cooldowns", viewer=true},
  {"UtilityCooldownViewer", "Utility Cooldowns", viewer=true},
}
local function Blocked()
  return restricted or InCombatLockdown()
end
local function Hook(frame, method, callback)
  if not frame or type(frame[method]) ~= "function" then return end
  local methods = hooked[frame]
  if not methods then methods = {}; hooked[frame] = methods end
  if methods[method] then return end
  methods[method] = true
  hooksecurefunc(frame, method, callback)
end
local function Add(id, button, regions, kind)
  if not button or seen[button] or Blocked() then return end
  groups[id]:AddButton(button, regions, kind or "Action")
  seen[button] = true
end
local function SpecialRegions(button)
  return {Icon=button.Icon, Count=button.Count, Cooldown=button.Cooldown,
    Normal=button.NormalTexture,
    Highlight=button.GetHighlightTexture and button:GetHighlightTexture()}
end
local function Children(parent, callback)
  if not parent or not parent.GetChildren then return end
  for _, button in ipairs({parent:GetChildren()}) do
    local kind = button.GetObjectType and button:GetObjectType()
    if kind == "Button" or kind == "CheckButton" then callback(button) end
  end
end
local function RefreshViewer(definition)
  if Blocked() then return end
  local id = definition[1]
  local viewer = _G[id]
  if not viewer or not viewer.itemFramePool then return end
  for frame in viewer.itemFramePool:EnumerateActive() do
    local button = definition.bar and frame.Icon or frame
    if button and button.Icon then
      local count = button.Count or (frame.ChargeCount and frame.ChargeCount.Current)
        or (definition.bar and button.Applications)
        or (frame.Applications and frame.Applications.Applications)
      -- Expose Blizzard's existing mask through the field Masque uses for discovery.
      if not button.IconMask and button.Icon.GetMaskTexture then
        button.IconMask = button.Icon:GetMaskTexture(1)
      end
      Add(id, button, {Icon=button.Icon, Count=count,
        Cooldown=not definition.bar and frame.Cooldown or nil}, definition.buff and "Debuff" or "Action")
      if button.GetRegions then
        for _, region in ipairs({button:GetRegions()}) do
          if region.GetAtlas and region:GetAtlas() == "UI-HUD-CoolDownManager-IconOverlay" then
            region:SetShown(groups[id].db.Disabled == true)
          end
        end
      end
      Hook(button, "SetSize", function()
        if not Blocked() then groups[id]:ReSkin(button) end
      end)
      -- Give the range overlay the same mask as its skinned icon.
      if frame.OutOfRange and button == frame then
        Hook(frame, "RefreshIconColor", function()
          if Blocked() then return end
          local mask = button.Icon.GetMaskTexture and button.Icon:GetMaskTexture(1)
          if groups[id].db.Disabled then mask = nil end
          local previous = frame._WhatevrMasqueRangeMask
          if previous ~= mask then
            if previous then frame.OutOfRange:RemoveMaskTexture(previous) end
            if mask then frame.OutOfRange:AddMaskTexture(mask) end
            frame._WhatevrMasqueRangeMask = mask
          end
        end)
      end
    end
  end
end
local function RefreshFlyout()
  if Blocked() then return end
  -- Visit allocated flyout buttons because Blizzard reuses them across
  -- flyouts; the known-spell count does not bound the allocated button pool.
  local index = 1
  while _G["SpellFlyoutPopupButton"..index] do
    Add("SpellFlyout", _G["SpellFlyoutPopupButton"..index])
    index = index + 1
  end
end
local function RefreshExtra()
  if Blocked() then return end
  local button = ExtraActionButton1
  if button then
    Add("ExtraAbilityContainer", button)
    if button.style then button.style:SetDrawLayer("ARTWORK", -1) end
  end
  Children(ZoneAbilityFrame and ZoneAbilityFrame.SpellButtonContainer, function(zone)
    Add("ExtraAbilityContainer", zone, SpecialRegions(zone))
  end)
end
local function RefreshPetBattle()
  if Blocked() then pendingPetBattle = true; return end
  pendingPetBattle = nil
  Children(PetBattleFrame and PetBattleFrame.BottomFrame, function(button)
    local regions = SpecialRegions(button)
    regions.Cooldown = nil
    Add("PetBattleFrame", button, regions)
  end)
end
function bridge:Refresh()
  if not started or Blocked() then return end
  for _, definition in ipairs(definitions) do
    if definition.viewer then
      local current = definition
      Hook(_G[current[1]], "RefreshLayout", function() RefreshViewer(current) end)
      RefreshViewer(current)
    elseif definition[4] then
      for index = 1, definition[4] do Add(definition[1], _G[definition[3]..index]) end
    end
  end
  Hook(SpellFlyout, "Toggle", RefreshFlyout)
  Hook(ZoneAbilityFrame, "UpdateDisplayedZoneAbilities", RefreshExtra)
  RefreshFlyout()
  RefreshExtra()
  if pendingPetBattle then RefreshPetBattle() end
end
local events = CreateFrame("Frame")
for _, event in ipairs({"PLAYER_LOGIN", "ADDON_LOADED", "PLAYER_REGEN_ENABLED",
  "UPDATE_EXTRA_ACTIONBAR", "PET_BATTLE_OPENING_START", "ADDON_RESTRICTION_STATE_CHANGED"}) do
  events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, _, state)
  if event == "ADDON_RESTRICTION_STATE_CHANGED" then restricted = state ~= 0 end
  if event == "PLAYER_LOGIN" then
    -- Choose the Masque bridge owner after normal addon loading completes.
    if C_AddOns.IsAddOnLoaded("MasqueBlizzBars") then
      bridge.standaloneActive = true
      events:UnregisterAllEvents()
      return
    end
    masque = LibStub and LibStub("Masque", true)
    if not masque then events:UnregisterAllEvents(); return end
    for _, definition in ipairs(definitions) do
      groups[definition[1]] = masque:Group("Blizzard Action Bars", definition[2], definition[1])
    end
    started = true
  elseif event == "PET_BATTLE_OPENING_START" and started then
    RefreshPetBattle()
  end
  bridge:Refresh()
end)
-- END FEATURE: WhatevrMasqueBlizzardBars.lua
  end
  InitializeFeature(...)
end
