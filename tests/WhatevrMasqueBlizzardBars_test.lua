local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local events, combat, standalone, available = {}, false, false, true
local added, groups, hooks = {}, {}, {}
local function Button()
  return {GetObjectType=function() return "CheckButton" end}
end
CreateFrame=function()
  local frame={}
  function frame:RegisterEvent() end
  function frame:UnregisterAllEvents() self.stopped=true end
  function frame:SetScript(_, fn) self.callback=fn end
  events[#events+1]=frame
  return frame
end
InCombatLockdown=function() return combat end
C_AddOns={IsAddOnLoaded=function(name) return name=="MasqueBlizzBars" and standalone end}
local masque={}
function masque:Group(parent, title, id)
  assert(parent=="Blizzard Action Bars", "saved Masque namespace must survive migration")
  local group={db={Disabled=false}, title=title}
  function group:AddButton(button, regions, kind)
    assert(not combat, "registration must wait for combat to end")
    assert(not added[button], "buttons must not be registered twice")
    added[button]={id=id, regions=regions, kind=kind}
  end
  function group:ReSkin(button) self.reskinned=button end
  groups[id]=group
  return group
end
LibStub=function(name, silent) assert(name=="Masque" and silent); if available then return masque end end
hooksecurefunc=function(frame, method, callback)
  hooks[frame]=hooks[frame] or {}
  assert(not hooks[frame][method], "hooks must be installed only once")
  hooks[frame][method]=callback
end
local function Fire(event, ...)
  local frame=events[#events]
  if not frame.stopped then frame.callback(frame, event, ...) end
end
local function Load()
  local core={}
  assert(loadfile("WhatevrMasqueBlizzardBars.lua"))("WhatevrOCD", core)
  return core.MasqueBlizzardBars
end
ActionButton1=Button(); MultiBarLeftButton1=Button(); MultiBarRightButton1=Button()
PetActionButton1=Button(); StanceButton1=Button(); OverrideActionBarButton1=Button()
SpellFlyout={Toggle=function() end}
local zone=Button(); zone.Icon={}
ZoneAbilityFrame={SpellButtonContainer={GetChildren=function() return zone end},
  UpdateDisplayedZoneAbilities=function() end}
ExtraActionButton1=Button()
local bridge=Load()
assert(not next(groups), "wait for normal addons before selecting an owner")
Fire("PLAYER_LOGIN")
assert(added[ActionButton1].id=="ActionBar")
assert(added[MultiBarLeftButton1].id=="MultiBarLeft", "retain upstream bar IDs, including left/right labels")
assert(added[MultiBarRightButton1].id=="MultiBarRight")
assert(added[PetActionButton1].id=="PetBar")
assert(added[StanceButton1].id=="StanceBar")
assert(added[OverrideActionBarButton1].id=="OverrideActionBar")
assert(added[zone].regions.Icon==zone.Icon)
assert(added[ExtraActionButton1].id=="ExtraAbilityContainer")
SpellFlyoutPopupButton1=Button()
hooks[SpellFlyout].Toggle()
assert(added[SpellFlyoutPopupButton1].id=="SpellFlyout", "discover newly allocated flyout buttons")
combat=true
SpellFlyoutPopupButton2=Button()
hooks[SpellFlyout].Toggle()
assert(not added[SpellFlyoutPopupButton2])
combat=false; Fire("PLAYER_REGEN_ENABLED")
assert(added[SpellFlyoutPopupButton2], "retry deferred flyout registration")
local pet=Button(); pet.Icon={}; pet.Cooldown={}
PetBattleFrame={BottomFrame={GetChildren=function() return pet end}}
combat=true; Fire("PET_BATTLE_OPENING_START")
assert(not added[pet])
combat=false; Fire("PLAYER_REGEN_ENABLED")
assert(added[pet].id=="PetBattleFrame" and not added[pet].regions.Cooldown,
  "pet-battle handler must survive deferred events and omit its nonexistent cooldown")
local overlay={GetAtlas=function() return "UI-HUD-CoolDownManager-IconOverlay" end,
  SetShown=function(self, value) self.shown=value end}
local item=Button()
item.Icon={GetMaskTexture=function() return "mask" end}
item.Cooldown={}; item.ChargeCount={Current={}}
item.SetSize=function() end
item.GetRegions=function() return overlay end
EssentialCooldownViewer={RefreshLayout=function() end,
  itemFramePool={EnumerateActive=function() return ipairs({item}) end}}
-- WoW pool iterators yield the frame as their first result.
EssentialCooldownViewer.itemFramePool.EnumerateActive=function()
  local done=false
  return function() if not done then done=true; return item end end
end
Fire("ADDON_LOADED", "Blizzard_CooldownViewer")
assert(added[item].regions.Count==item.ChargeCount.Current)
assert(added[item].regions.Cooldown==item.Cooldown)
assert(item.IconMask=="mask" and overlay.shown==false)
hooks[item].SetSize()
assert(groups.EssentialCooldownViewer.reskinned==item)
groups.EssentialCooldownViewer.db.Disabled=true
hooks[EssentialCooldownViewer].RefreshLayout()
assert(overlay.shown==true, "restore Blizzard overlay for a disabled Masque group")
local buff={Icon={Icon={}}, Applications={}}
local buffFrame={Icon=buff}
BuffBarCooldownViewer={RefreshLayout=function() end,
  itemFramePool={EnumerateActive=function()
    local done=false
    return function() if not done then done=true; return buffFrame end end
  end}}
Fire("ADDON_LOADED", "Blizzard_CooldownViewer")
assert(added[buff].regions.Icon==buff.Icon and added[buff].regions.Count==buff.Applications)
assert(not added[buff].regions.Cooldown and added[buff].kind=="Debuff")
Fire("ADDON_RESTRICTION_STATE_CHANGED", 1, 1)
ActionButton2=Button(); bridge:Refresh()
assert(not added[ActionButton2])
Fire("ADDON_RESTRICTION_STATE_CHANGED", 1, 0)
assert(added[ActionButton2], "resume registration when restrictions end")
standalone=true; added={}; groups={}
bridge=Load(); Fire("PLAYER_LOGIN")
assert(bridge.standaloneActive and not next(groups), "standalone addon must retain sole ownership")
standalone=false; available=false
bridge=Load(); Fire("PLAYER_LOGIN")
assert(not next(groups), "Masque remains optional")
print("WhatevrMasqueBlizzardBars tests passed")
