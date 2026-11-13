local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local H=dofile("tests/helpers/InventoryHarness.lua")
local originalCreateFrame=CreateFrame
CreateFrame=function(...)
  local frame=originalCreateFrame(...)
  function frame:GetFrameLevel() return 1 end
  function frame:SetVerticalScroll(value) self.scroll=value end
  function frame:SetDefaultText(text) self.defaultText=text end
  function frame:GenerateMenu()
    self.choices={}
    local root={}
    function root:CreateButton(label,callback) frame.choices[#frame.choices+1]={label=label,callback=callback} end
    self.menu(self,root)
  end
  function frame:SetupMenu(callback) self.menu=callback;self:GenerateMenu() end
  return frame
end
local core={}
assert(loadfile("WhatevrSettings.lua"))("WhatevrOCD",core)
assert(loadfile("WhatevrSettings_pages.lua"))("WhatevrOCD",core)
local api,panel=core.SettingsAPI,core.SettingsPanel
local root=api.RegisterVerticalLayoutCategory("WhatevrOCD")
local originals,controls,writes={}, {},0
local function Add(source,heading,id)
  if heading then api.CreateHeader(source,heading) end
  local setting=api.RegisterProxySetting(source,id,"boolean",id,true,function() return true end,function() writes=writes+1 end)
  local row=api.CreateCheckbox(source,setting,"Description")
  controls[#controls+1]=row
  return row
end
Add(root,"Modules","module")
local inventory
for _,name in ipairs({"General","Action Bars","Appearance","Character Sheet","Dressing Room","Dark Mode",
  "HUD Indicators","Damage Meter","Stack Tracker","Pet Reminder","Inventory Automation","Junk","Deposits",
  "Gold","Auction Mail","Auto Potion","Currency","Map","Integrations","Tooltips","Audio","Automation",
  "Blizzard UI","Feature Overlaps"}) do
  local parent=(name=="Junk" or name=="Deposits" or name=="Gold" or name=="Auction Mail") and inventory or root
  local source=api.RegisterVerticalLayoutSubcategory(parent,name)
  originals[name]=source
  if name=="Inventory Automation" then inventory=source end
end
for name,source in pairs(originals) do
  if name~="Automation" and name~="Blizzard UI" and name~="Integrations" and name~="Action Bars" and name~="Audio" then Add(source,nil,name) end
end
local tooltipHeader=api.CreateHeader(originals.Tooltips,"Enhance Tooltip Details")
table.remove(originals.Tooltips.rows)
table.insert(originals.Tooltips.rows,1,tooltipHeader)
tooltipHeader.layoutFullWidth=true;tooltipHeader.layoutColumnFlow=true
originals.Tooltips.rows[2].sectionMaster=true
Add(originals["HUD Indicators"],"Mountable Area Indicator","mountableIndicator")
Add(originals["HUD Indicators"],nil,"mountHideWhenMounted")
Add(originals["HUD Indicators"],nil,"mountHideInCombat")
local audioOutput=Add(originals.Audio,"General","audioOutput")
originals.Audio.rows[1].layoutFullWidth=true
local audioEmotes=Add(originals.Audio,nil,"audioEmotes")
Add(originals.Audio,"Game Sounds","gameSounds")
Add(originals.Automation,"Groups","invites")
Add(originals.Automation,"Loot","loot")
Add(originals.Automation,"Instances","keystone")
Add(originals.Automation,nil,"WHATEVROCD_AUTO_KEYSTONE_START")
Add(originals.Automation,nil,"WHATEVROCD_KEYSTONE_HELPER")
Add(originals["Blizzard UI"],"Auction House","auction")
Add(originals["Blizzard UI"],nil,"craftingOrders")
Add(originals["Blizzard UI"],"Bags and Micro Menu","bagButtons")
Add(originals["Blizzard UI"],"Vendors","vendors")
Add(originals["Blizzard UI"],nil,"WHATEVROCD_VENDOR_BULK_BUY")
Add(originals["Blizzard UI"],"Trading Post","tradingPost")
Add(originals["Blizzard UI"],"Unit Frames","unitFrames")
Add(originals["Blizzard UI"],"Dungeon Journal","journal")
Add(originals.Map,"Minimap","coordinates")
Add(originals.Tooltips,nil,"unitAppearance")
Add(originals.Tooltips,nil,"WHATEVROCD_TOOLTIP_IDS")
Add(originals.Tooltips,nil,"WHATEVROCD_BLIZZARDUI_CHATLINKTOOLTIPS")
Add(originals.Tooltips,"Group Finder","WHATEVROCD_QUEUE_ENTRY_COUNTDOWN")
Add(originals.Tooltips,nil,"WHATEVROCD_GROUP_DEATH_ALERTS")
Add(originals.Tooltips,nil,"WHATEVROCD_TOOLTIPDETAILS_LFGTOOLTIP")
Add(originals.Tooltips,nil,"WHATEVROCD_TOOLTIPDETAILS_LFGFLAGS")
Add(originals["Blizzard UI"],"Tooltips and Messages","notifications")
Add(originals.Integrations,"BigWigs","bigwigs")
local waypoint=Add(originals.Map,"Waypoints","waypoint")
local zygor=Add(originals.Map,nil,"zygor")
Add(originals["Action Bars"],"General","macro")
originals["Action Bars"].rows[1].layoutFullWidth=true
Add(originals["Action Bars"],"Action Bars On Cooldown Mode","bar")
originals["Action Bars"].rows[3].layoutFullWidth=true
for _,name in ipairs({"Junk","Deposits"}) do
  api.CreateHeader(originals[name],"Manage Lists")
  local export=api.CreateElementInitializer(nil,{})
  function export:GetExtent() return 38 end
  originals[name]:AddInitializer(export)
  controls[#controls+1]=export
end

local pages=panel:GetDisplayPages()
assert(#panel.categories==26 and #pages==13,"feature categories and the command reference must consolidate to thirteen sidebar pages")
local expectedOrder={"General","Action Bars","Appearance","Audio & Sounds","Combat & HUD","Tooltips",
  "Auto Potion","Currency","Inventory Manager","Stack Tracker","Compatibility Checks","/Commands","Modules"}
for index,name in ipairs(expectedOrder) do
  local page=pages[index]
  assert((page.parent and page.name or "Modules")==name,"sidebar page order: "..name)
  assert((page.navigationGap or 0)==((index==7 or index==11) and 8 or 0),"sidebar group gaps: "..name)
end
local seen,locations,headers={},{},{}
for _,page in ipairs(pages) do
  for _,row in ipairs(page.rows) do
    if row.kind~="header" then
      assert(not seen[row],"consolidation must never duplicate a setting")
      seen[row]=true
      if row.data.setting then locations[row.data.setting.id]=page.name end
    else headers[page.name..":"..row.data.text]=row end
  end
end
for _,row in ipairs(controls) do assert(seen[row],"every original setting must remain reachable") end
for _,name in ipairs({"Auto Potion"}) do
  assert(locations[name]==name,name.." must have its own page")
  local page=panel:ResolveCategory(originals[name])
  assert(page.name==name,"legacy links must open the restored "..name.." page")
end
assert(locations["Dark Mode"]=="Appearance" and headers["Appearance:Dark Mode"] and not headers["General:Dark Mode"],"Dark Mode must be an inset in Appearance")
local darkPage=panel:ResolveCategory(originals["Dark Mode"])
assert(darkPage.name=="Appearance","old Dark Mode links must open Appearance")
assert(locations["Damage Meter"]=="General" and headers["General:Damage Meter"],"Damage Meter must be an inset in General")
local meterPage=panel:ResolveCategory(originals["Damage Meter"])
assert(meterPage.name=="General","old Damage Meter links must open General")
assert(locations["Character Sheet"]=="General" and locations["Dressing Room"]=="General"
  and locations.tradingPost=="General" and locations.unitFrames=="General",
  "Character Sheet, Dressing Room, Trading Post and Unit Frames must live in General")
local characterPage=panel:ResolveCategory(originals["Character Sheet"])
assert(characterPage.name=="General","old Character Sheet links must open the moved inset in General")
assert(locations.invites=="General" and locations.loot=="General" and locations.keystone=="Combat & HUD",
  "automation must be grouped by the task it affects")
assert(headers["General:Automations"],"item and loot controls must use the Automations heading")
assert(headers["General:Auction House"] and not headers["General:Auction House And Crafting Orders"] and not headers["General:Crafting Orders"],
  "Auction House and Crafting Orders must share one inset")
assert(headers["General:Vendors"] and headers["General:Bag Buttons"],"other insets must stay separate")
assert(locations.auction=="General" and locations.craftingOrders=="General" and locations.bagButtons=="General" and locations.vendors=="General",
  "Auction House, Crafting Orders, Bag Buttons and Vendors must appear in General")
assert(locations.journal=="General" and locations.coordinates=="General","Dungeon Journal and minimap controls must live in General")
assert(locations.WHATEVROCD_TOOLTIP_IDS=="Tooltips" and locations.notifications=="General","tooltip controls must move out of notifications")
assert(locations.bigwigs=="Combat & HUD" and locations.zygor=="General","integrations must live beside related controls")
assert(headers["General:Group Finder"] and locations.WHATEVROCD_GROUP_DEATH_ALERTS=="General" and locations.WHATEVROCD_QUEUE_ENTRY_COUNTDOWN=="General" and locations.WHATEVROCD_TOOLTIPDETAILS_LFGTOOLTIP=="General" and locations.WHATEVROCD_TOOLTIPDETAILS_LFGFLAGS=="General",
  "Group Finder tooltip controls must move to General")
assert(headers["General:Minimap"] and headers["General:Waypoints"],"both former Maps insets must be in General")
local waypointRows=panel.pageCache.general.rows
local waypointIndex
for index,row in ipairs(waypointRows) do if row==waypoint then waypointIndex=index end end
assert(waypointIndex and waypointRows[waypointIndex+1]==zygor,"waypoint and Zygor controls must share one section")
assert(headers["Action Bars:General"].layoutFullWidth and headers["Action Bars:Action Bars On Cooldown Mode"].layoutFullWidth,
  "Action Bars must preserve full-width insets")
assert(originals.Junk.parent==inventory and originals.Appearance.name=="Appearance","source categories and IDs must remain intact")
local header=headers["Compatibility Checks:Compatibility Checks"]
assert(header and not headers["General:Compatibility Checks"],"Compatibility Checks must have a separate tab")
local previousTitle
for _,block in ipairs(panel.pageCache.general.blocks) do
  local title=block.header.data.text:lower()
  assert(not previousTitle or previousTitle<=title,"General insets must be alphabetized")
  previousTitle=title
end
panel:GetDisplayPages()
assert(panel.pageCache.compatibility.headers[originals["Feature Overlaps"].id..":0:compatibility"]==header,
  "rebuilding navigation must reuse header frames")
assert(locations["Stack Tracker"]=="Stack Tracker","Stack Tracker controls must have their own tab")
assert(panel:ResolveCategory(originals["Stack Tracker"]).name=="Stack Tracker","old Stack Tracker links must open its new tab")
for _,block in ipairs(panel.pageCache.combat.blocks) do
  assert(block.source~=originals["Stack Tracker"],"Stack Tracker must leave Combat & HUD")
end
assert(headers["General:Mountable Area Indicator"] and not headers["Combat & HUD:Mountable Area Indicator"],
  "Mountable Area Indicator inset must move to General")
for _,id in ipairs({"mountableIndicator","mountHideWhenMounted","mountHideInCombat"}) do
  assert(locations[id]=="General","mount indicator and its sub-options must stay together in General")
end
api.OpenToCategory("General")
WhatevrOCD_Settings.content:SetWidth(880)
assert(locations.WHATEVROCD_KEYSTONE_HELPER=="Combat & HUD","keystone helper must be in Combat & HUD")
assert(locations.WHATEVROCD_AUTO_KEYSTONE_START=="Combat & HUD" and headers["Combat & HUD:Instance Automation"],"keystone start must be in Instance Automation")
assert(locations.WHATEVROCD_VENDOR_BULK_BUY=="General" and headers["General:Vendors"],"enhanced vendor purchases must live in General Vendors")
local inventoryPage,target=panel:ResolveCategory(originals.Junk)
assert(inventoryPage.name=="Inventory Manager" and target.data.text=="Junk","old feature links must resolve to their new page and section")

api.OpenToCategory(originals.Junk:GetID())
assert(WhatevrOCD_Settings.heading:GetText()=="Inventory Manager","legacy numeric links must open the consolidated page")
local visible=0
for _,button in ipairs(WhatevrOCD_Settings.navButtons) do if button:IsShown() then visible=visible+1 end end
assert(visible==13,"sidebar must show thirteen pages without nested feature tabs")
for index=2,13 do
  local buttons=WhatevrOCD_Settings.navButtons
  local spacing=buttons[index-1].point[3]-buttons[index].point[3]
  assert(spacing==34+((index==7 or index==11) and 8 or 0),"rendered sidebar group spacing")
end
assert(headers["Tooltips:Enhance Tooltip Details"] and not headers["Tooltips:Unit Tooltips"] and #panel.pageCache.tooltips.blocks==1,
  "all tooltip options must share the Enhance Tooltip Details inset")
api.OpenToCategory("Tooltips")
local tooltipMaster=originals.Tooltips.rows[2]
assert(tooltipMaster.frame.headerDivider,
  "Enhance Tooltip Details must be the checkbox header")
assert(not headers["Tooltips:Enhance Tooltip Details"].frame or not headers["Tooltips:Enhance Tooltip Details"].frame:IsShown(),
  "the checkbox header must replace the redundant text header")
local mapPage=panel:ResolveCategory(originals.Map)
assert(mapPage.name=="General","old Map links must open General")
api.OpenToCategory("Audio & Sounds")
assert(WhatevrOCD_Settings.heading:GetText()=="Audio & Sounds","new page names must open directly")
assert(not target.sectionInset:IsShown(),"merged sections must not leak into another page")
api.OpenToCategory("page:actionBars")
WhatevrOCD_Settings.content:SetWidth(880)
assert(headers["Action Bars:General"].sectionInset.point[2]==0 and headers["Action Bars:Action Bars On Cooldown Mode"].sectionInset.point[2]==0 and headers["Action Bars:Action Bars On Cooldown Mode"].layoutY>headers["Action Bars:General"].layoutY,
  "consolidated Action Bars must stack full-width insets")
api.OpenToCategory("Inventory Manager")
local junkLists=headers["Inventory Manager:Junk"]
local depositLists=headers["Inventory Manager:Deposits"]
assert(junkLists.sectionInset:GetWidth()<440 and depositLists.sectionInset:GetWidth()<440,
  "export buttons must remain inside their column instead of forcing full-width breaks")
local inventoryManager=headers["Inventory Manager:Inventory Manager"]
assert(inventoryManager.sectionInset:GetWidth()==880,"Inventory Manager shortcut must remain full width")
local bottoms={inventoryManager.sectionInset:GetHeight()+16,inventoryManager.sectionInset:GetHeight()+16}
for _,block in ipairs(panel.pageCache.inventory.blocks) do
  local section=block.header
  if section==junkLists or section==depositLists then
    local subsections=0
    for _,row in ipairs(block.rows) do
      assert(not row.sectionInset,"subsections must share their parent feature's inset")
      if row.kind=="subheader" then subsections=subsections+1 end
      assert(row.layoutY>=-section.sectionInset.point[3] and row.layoutY+row.frame:GetHeight()<=-section.sectionInset.point[3]+section.sectionInset:GetHeight(),
        "every feature row must fit inside its single inset")
    end
    assert(subsections==1,"Manage Lists must remain a subsection inside the feature inset")
  end
  if section~=inventoryManager then
    local lane=section.sectionInset.point[2]==0 and 1 or 2
    assert(-section.sectionInset.point[3]==math.min(bottoms[1],bottoms[2]),
      "Inventory sections must fill the shorter column without leaving internal gaps")
    bottoms[lane]=-section.sectionInset.point[3]+section.sectionInset:GetHeight()+16
  end
end
WhatevrOCD_Settings.content:SetWidth(500)
assert(depositLists.sectionInset:GetWidth()==500 and junkLists.sectionInset:GetWidth()==500,
  "Inventory sections must still stack at full width on narrow panels")
WhatevrOCD_Settings.content:SetWidth(880)
api.OpenToCategory("Audio & Sounds")
assert(headers["Audio & Sounds:General"].layoutFullWidth and headers["Audio & Sounds:General"].sectionInset:GetWidth()==880,
  "Audio General must span the page")
assert(audioOutput.layoutY==audioEmotes.layoutY and audioEmotes.frame.point[2]>audioOutput.frame.point[2],
  "Audio General options must sit side by side")
WhatevrOCD_Settings.content:SetWidth(500)
assert(audioEmotes.layoutY>audioOutput.layoutY,"Audio General must stack when the panel is narrow")
assert(writes==0,"reviewing and reorganizing settings must not mutate saved values")
local future=api.RegisterVerticalLayoutSubcategory(root,"Future Feature")
local futureRow=Add(future,nil,"future")
local found=false
for _,page in ipairs(panel:GetDisplayPages()) do
  if page==future and page.rows[1]==futureRow then found=true end
end
assert(found,"unmapped future feature pages must remain accessible")
print("Consolidated settings page tests passed")
