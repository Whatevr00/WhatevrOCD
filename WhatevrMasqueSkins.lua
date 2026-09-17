-- WhatevrMasqueSkins.lua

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
      Texture=[[Interface\Buttons\UI-Quickslot2]],Color={0.38,0.42,0.5,1},
      Width=62,Height=62,OffsetX=0.5,OffsetY=-0.5,UseStates=true,
    },
    ReagentBag={Atlas="bag-reagent-border",Color={0.38,0.42,0.5,1},SetAllPoints=true,UseStates=true},
  },
  Pushed={
    Atlas="UI-HUD-ActionBar-IconFrame-Down",Color={0.26,0.3,0.38,1},
    Width=37,Height=36,OffsetX=1,OffsetY=-0.5,
    Backpack={Atlas="bag-main",Color={0.26,0.3,0.38,1}},
    BagSlot={Atlas="bag-border",Color={0.26,0.3,0.38,1},SetAllPoints=true},
    Item={Texture=[[Interface\Buttons\UI-Quickslot-Depress]],Color={0.26,0.3,0.38,1}},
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
