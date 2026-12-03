local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local function Check(value,message) if not value then error(message,2) end end
WhatevrProfsDB={auctionMailEnabled=true,auctionMailRecipient=" Auctioneer-Realm ",auctionMailItems={100,"100",200,0,-2,"bad"},
  auctionMailIgnoredItems={["Player-Realm"]={[200]=true},["Other-Realm"]={[100]=true}}}
local H=assert(loadfile("tests/helpers/InventoryHarness.lua"))()
local core,mail=H.core,H.core.AuctionMail
UnitFullName=function() return "Player","Realm" end
local settings=mail:GetSettings()
Check(settings.enabled and settings.recipient=="Auctioneer-Realm" and settings.items[100] and settings.items[200],"legacy recipient, enabled state, and items must migrate")
local itemCount=0; for _ in pairs(settings.items) do itemCount=itemCount+1 end
Check(itemCount==2 and mail:GetIgnored()[200] and settings.ignored["Other-Realm"][100],"migration must deduplicate IDs and preserve every character's exclusions")
WhatevrProfsDB.auctionMailRecipient="Stale-Realm"; mail:MigrateLegacy()
Check(settings.recipient=="Auctioneer-Realm","migration must not overwrite new settings on later loads")
MailFrame=CreateFrame("Frame",nil,UIParent); SendMailFrame=CreateFrame("Frame",nil,MailFrame)
SendMailNameEditBox=CreateFrame("EditBox",nil,SendMailFrame)
SendMailSubjectEditBox=CreateFrame("EditBox",nil,SendMailFrame)
SendMailBodyEditBox=CreateFrame("EditBox",nil,SendMailFrame)
local attachments,money,cod,sendCalls={},0,0,0
GetSendMailItem=function(slot) local item=attachments[slot]; if item then return "Item "..item.id,item.id,123,item.count,3 end end
GetSendMailItemLink=function(slot) local item=attachments[slot]; if item then return "item:"..item.id end end
GetSendMailMoney=function() return money end
GetSendMailCOD=function() return cod end
local function Event(event)
  for _,frame in ipairs(H.frames) do if frame.events[event] then frame:Fire("OnEvent",event) end end
end
C_Container.GetContainerNumSlots=function(bag) return bag==0 and 18 or bag==5 and 1 or 0 end
H.bags[0]={}; H.bags[5]={[1]={itemID=100,stackCount=3}}
for slot=1,15 do H.bags[0][slot]={itemID=100,stackCount=slot} end
H.bags[0][16]={itemID=200,stackCount=4}
H.bags[0][17]={itemID=100,stackCount=4,isBound=true}
H.bags[0][18]={itemID=100,stackCount=4,isLocked=true}
local counts=mail:GetCounts()
Check(counts[100]==131 and counts[200]==4,"counts must include carried and reagent bags without scanning banks")
C_Container.UseContainerItem=function(bag,slot)
  H.mutations=H.mutations+1
  local info=H.bags[bag][slot]
  attachments[#attachments+1]={id=info.itemID,count=info.stackCount}
  H.bags[bag][slot]=nil
  Event("MAIL_SEND_INFO_UPDATE")
end
SendMail=function(recipient,subject,body)
  Check(recipient==settings.recipient and subject=="Profession materials","Send must use the reviewed recipient and subject")
  sendCalls=sendCalls+1
end
MailFrame:Hide(); SendMailFrame:Hide()
mail:EnableIntegration(); Event("MAIL_SHOW")
Check(not WhatevrOCD_AuctionMailButton:IsShown(),"button must stay hidden until Blizzard shows the mail frame")
MailFrame:Show(); SendMailFrame:Show(); H:Flush(H.now)
Check(WhatevrOCD_AuctionMailButton:IsShown(),"MAIL_SHOW before MailFrame OnShow must still display the mailbox button")
MailFrame:Hide()
Check(not WhatevrOCD_AuctionMailButton:IsShown(),"closing the mail frame must hide and reset the button")
MailFrame:Show()
Check(WhatevrOCD_AuctionMailButton:IsShown(),"reopening the mail frame must restore the button")
attachments[1]={id=999,count=1}
Check(not mail:Prepare() and H.mutations==0,"preparation must preserve existing mail attachments")
attachments={}; money=1
Check(not mail:Prepare() and H.mutations==0,"attached gold must block preparation")
money=0; cod=1
Check(not mail:Prepare(),"COD must block preparation")
cod=0; H.combat=true
Check(not mail:Prepare(),"combat must block preparation"); H.combat=false
Check(mail:Prepare(),"explicit preparation must start a batch")
Event("MAIL_SEND_SUCCESS")
Check(WhatevrOCD_AuctionMailButton:GetText()=="Preparing...","a mail result must not cancel a batch between attachments")
H:Flush(H.now+0.1)
Check(#attachments==12 and H.mutations==12 and sendCalls==0,"preparation must cap at twelve confirmed stacks and never send automatically")
Check(WhatevrOCD_AuctionMailButton:GetText()=="Send Auction Mail","finished preparation must require a separate Send click")
Check(mail:SendPrepared() and sendCalls==1,"explicit send must submit the prepared batch")
Check(not mail:SendPrepared() and sendCalls==1,"pending mail must block duplicate sends")
attachments={}; Event("MAIL_SEND_SUCCESS")
Check(WhatevrOCD_AuctionMailButton:GetText()=="Prepare Auction Mail","successful mail must reset without preparing another batch")
Check(mail:Prepare(),"next batch must be explicitly requested"); H:Flush(H.now+0.1)
Check(#attachments==4,"remaining batch must skip ignored, locked, and bound stacks and include the reagent bag")
SendMailNameEditBox:SetText("Changed-Realm")
Check(not mail:SendPrepared() and sendCalls==1,"changed recipients must block the addon's Send action")
attachments={}; Event("MAIL_CLOSED"); Event("MAIL_SHOW")
H.bags[0][1]={itemID=100,stackCount=5}
local attempts=0
C_Container.UseContainerItem=function() attempts=attempts+1 end
Check(mail:Prepare(),"unconfirmed attach test must start")
Event("MAIL_SEND_SUCCESS")
Check(WhatevrOCD_AuctionMailButton:GetText()=="Preparing...","a mail result must not cancel the current attachment wait")
H:Flush(H.now+2.1)
Check(attempts==1 and WhatevrOCD_AuctionMailButton:GetText()=="Prepare Auction Mail","unconfirmed attachment must time out without retries or additional moves")
C_Container.UseContainerItem=function() error("must not attach after mailbox closes") end
Check(mail:Prepare(),"close-during-prepare test must start")
Event("MAIL_CLOSED"); H:Flush(H.now+3)
mail:SetEnabled(false)
Check(not mail:Prepare() and not WhatevrOCD_AuctionMailButton:IsShown(),"disabled Auction Mail must not prepare or show its mailbox button")
core.InventoryManager:Show("auctionmail")
local page=WhatevrOCD_InventoryManager.pages.auctionmail
Check(page,"Auction Mail must be an Inventory Manager tab")
local scroll
for _,frame in ipairs(H.frames) do if frame.view and frame.parent and frame.parent.parent==page then scroll=frame end end
Check(scroll and #scroll.rows==2,"virtual list must render configured mail items")
Check(scroll.rows[1].itemID==200,"Keep here items must sort before alphabetically earlier mailing items")
local recipientInput,itemInput
for _,frame in ipairs(page.children) do
  if frame.kind=="EditBox" and frame.width==175 then recipientInput=frame end
  if frame.kind=="EditBox" and frame.width==150 then itemInput=frame end
end
recipientInput:SetText("New-Realm"); page:Refresh()
Check(recipientInput:GetText()=="New-Realm","bag refresh must preserve an unsaved recipient")
H:Button("Save",page):Click(); Check(settings.recipient=="New-Realm","recipient Save must persist the new address")
Check(not H:Button("Add Item",page):IsEnabled(),"empty add input must be disabled")
itemInput:SetText("300"); H:Button("Add Item",page):Click(); H:Flush()
Check(mail:GetItems()[300],"Auction Mail must add items through the shared input pattern")
local found
for _,row in ipairs(scroll.rows) do if row.itemID==300 then found=row end end
found.keep:SetChecked(true); found.keep:Fire("OnClick"); H:Flush()
Check(mail:GetIgnored()[300],"Keep here must apply to the current character")
Check(scroll.rows[1].itemID==200 and scroll.rows[2].itemID==300 and scroll.rows[3].itemID==100,
  "checking Keep here must immediately group kept items first and sort each group alphabetically")
scroll.rows[1].keep:SetChecked(false); scroll.rows[1].keep:Fire("OnClick"); H:Flush()
Check(scroll.rows[1].itemID==300 and scroll.rows[2].itemID==100 and scroll.rows[3].itemID==200,
  "unchecking Keep here must return an item to the alphabetically sorted mailing group")
found.remove:Click(); H:Flush()
Check(not mail:GetItems()[300] and not mail:GetIgnored()[300],"Remove must clear the mailing rule and obsolete exclusions")
mail:DisableIntegration()
Check(not WhatevrOCD_AuctionMailButton:IsShown(),"disabling Inventory Manager integration must hide mailbox controls")
print("Whatevr auction mail tests passed")
