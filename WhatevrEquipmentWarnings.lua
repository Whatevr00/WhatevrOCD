local _,core=...
local sheet=core.CharacterSheet
local Model=sheet.Model
local Read=core.SafeCallValues
-- Focused slot policy from the installed EnhanceQoL ItemEnchantData; no tooltip builder or enchant database is copied.
local currentSlots={[1]=true,[3]=true,[5]=true,[7]=true,[8]=true,[11]=true,[12]=true,[16]=true,[17]=true}
local legacySlots={[5]=true,[7]=true,[8]=true,[9]=true,[11]=true,[12]=true,[15]=true,[16]=true,[17]=true}
local function EquipmentInfo(link)
  local name,_,quality,_,_,_,_,_,equip,_,_,_,_,_,expansion=C_Item.GetItemInfo(link)
  return name,quality,equip,expansion
end
function Model:GetEquipmentWarnings(snapshot,slotID)
  if not snapshot or snapshot.pending or not snapshot.itemLink or (sheet.db and sheet.db.equipmentWarnings==false) then return nil end
  local level,maxLevel=Read(UnitLevel,"player"),Read(GetMaxLevelForPlayerExpansion)
  if type(level)~="number" or type(maxLevel)~="number" or level<maxLevel then return nil end
  snapshot.equipmentChecks=snapshot.equipmentChecks or {}
  if snapshot.equipmentChecks[slotID] then return snapshot.equipmentChecks[slotID] end
  local warnings={}
  local function WaitForData()
    snapshot.equipmentPending=true
    if not snapshot.equipmentRequested and snapshot.itemID then
      snapshot.equipmentRequested=true; core.SafeCall(C_Item and C_Item.RequestLoadItemDataByID,snapshot.itemID)
    end
  end
  local loaded,quality,equip,expansion=Read(EquipmentInfo,snapshot.itemLink)
  local currentExpansion=Read(GetExpansionLevel)
  if not loaded then
    WaitForData()
    return nil
  end
  if type(quality)~="number" or quality<2 or (type(expansion)=="number" and type(currentExpansion)=="number" and expansion<currentExpansion) then
    snapshot.equipmentPending=nil; snapshot.equipmentRequested=nil
    snapshot.equipmentChecks[slotID]=warnings; return warnings
  end
  local slots=level>=81 and currentSlots or legacySlots
  local enchant=tonumber(snapshot.itemLink:match("item:%d+:(%d*)")) or 0
  local offhandWeapon=equip=="INVTYPE_WEAPON" or equip=="INVTYPE_WEAPONOFFHAND" or equip=="INVTYPE_2HWEAPON"
  if slots[slotID] and (slotID~=17 or offhandWeapon) and enchant==0 then warnings[#warnings+1]="Missing permanent enchant" end
  local stats=Read(C_Item and C_Item.GetItemStats,snapshot.itemLink)
  if C_Item and type(C_Item.GetItemStats)=="function" and stats==nil then WaitForData(); return nil end
  if type(stats)=="table" then
    local sockets=0
    for stat,count in pairs(stats) do
      if not (issecretvalue and (issecretvalue(stat) or issecretvalue(count))) and type(stat)=="string" and stat:match("^EMPTY_SOCKET_") and type(count)=="number" then sockets=sockets+count end
    end
    local empty=0
    for index=1,math.min(sockets,6) do
      if C_Item and type(C_Item.GetItemGemID)=="function" then
        local ok,gem=core.SafeCall(C_Item.GetItemGemID,snapshot.itemLink,index)
        if ok and (gem==nil or gem==0) then empty=empty+1 end
      elseif C_Item and type(C_Item.GetItemGem)=="function" then
        local ok,_,link=core.SafeCall(C_Item.GetItemGem,snapshot.itemLink,index)
        if ok and not link then empty=empty+1 end
      end
    end
    if empty>0 then warnings[#warnings+1]=empty..(empty==1 and " empty socket" or " empty sockets") end
  end
  snapshot.equipmentPending=nil; snapshot.equipmentRequested=nil
  snapshot.equipmentChecks[slotID]=warnings
  return warnings
end

function sheet.UI:ApplyEquipmentWarnings(view,snapshot,slotID)
  local warnings=Model:GetEquipmentWarnings(snapshot,slotID)
  local marker=view.warningMarker
  view.hasEquipmentWarning=warnings~=nil and #warnings>0
  if not view.hasEquipmentWarning then if marker then marker:Hide() end; return end
  if not marker then
    marker=CreateFrame("Frame",nil,view.button)
    marker:SetSize(10,14); marker:EnableMouse(true)
    local text=marker:CreateFontString(nil,"OVERLAY","GameFontNormal")
    text:SetPoint("CENTER"); text:SetText("!"); text:SetTextColor(1,0,0)
    local font=text:GetFont()
    if font then text:SetFont(font,12,"OUTLINE") end
    -- WoW has no bold font flag; thicken the red glyph with a matching shadow.
    text:SetShadowColor(1,0,0,1); text:SetShadowOffset(0.7,0)
    marker:SetScript("OnEnter",function(self)
      GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetText("Equipment needs attention",1,0.82,0)
      for _,warning in ipairs(self.warnings or {}) do GameTooltip:AddLine(warning,1,0.55,0,true) end
      GameTooltip:Show()
    end)
    marker:SetScript("OnLeave",function(self) if GameTooltip:GetOwner()==self then GameTooltip:Hide() end end)
    marker:SetScript("OnHide",function(self) if GameTooltip:GetOwner()==self then GameTooltip:Hide() end end)
    view.warningMarker=marker
  end
  local anchor=snapshot.rankText and view.rank or view.itemLevel
  if marker.anchorTarget~=anchor then
    marker:ClearAllPoints()
    if view.warningBeforeRank then marker:SetPoint("RIGHT",anchor,"LEFT",-2,0)
    else marker:SetPoint("LEFT",anchor,"RIGHT",2,0) end
    marker.anchorTarget=anchor
  end
  marker.warnings=warnings; marker:Show()
end
