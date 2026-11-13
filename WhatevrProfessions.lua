-- WhatevrProfs runtime, owned by WhatevrOCD's Professions module.
local addonName,core=...
local Profs={}
core.Professions=Profs
WhatevrOCDProfessions=Profs
local WhatevrProfsDB
local active,initialized=false,false
local generation=0
local lifecycles={}
local nativeTimers=C_Timer
local C_Timer=setmetatable({After=function(delay,callback)
    local token=generation
    nativeTimers.After(delay,function()
        if active and token==generation then callback() end
    end)
end},{__index=nativeTimers})
function Profs.IsRuntimeEnabled() return active end
function Profs.RegisterProfessionLifecycle(enable,disable)
    lifecycles[#lifecycles+1]={enable=enable,disable=disable}
end
core:RegisterDatabaseRootKey("account","professions")

-- Include old item formats until LoadComponents converts them to useItems.
local DATABASE_KEYS={
    standaloneImported=true,useItems=true,useItemIDs=true,useItemID=true,useItemName=true,
    itemButtonPos=true,itemButtonHidden=true,itemHideEmpty=true,moxieAutoBuyEnabled=true,
    professionTracker=true,reagentTracker=true,
}

local function Copy(value,seen)
    if type(value)~="table" then return value end
    seen=seen or {}
    if seen[value] then return seen[value] end
    local result={};seen[value]=result
    for key,entry in pairs(value) do result[key]=Copy(entry,seen) end
    return result
end
local function ImportMissing(destination,source,seen)
    seen=seen or {}
    if seen[source] then return end
    seen[source]=true
    for key,value in pairs(source) do
        if destination[key]==nil then destination[key]=Copy(value)
        elseif type(destination[key])=="table" and type(value)=="table" then
            ImportMissing(destination[key],value,seen)
        end
    end
end
local function InitializeDatabase()
    local root=WhatevrOCDDB.professions
    if type(root)~="table" then root={};WhatevrOCDDB.professions=root end
    if not root.standaloneImported then
        local legacy=_G.WhatevrProfsDB
        if type(legacy)=="table" then
            for key,value in pairs(legacy) do
                if DATABASE_KEYS[key] and key~="standaloneImported" then
                    ImportMissing(root,{[key]=value})
                end
            end
            root.standaloneImported=true
        end
    end
    for key in pairs(root) do
        if not DATABASE_KEYS[key] then root[key]=nil end
    end
    WhatevrProfsDB=root
end

local function LoadComponents()
do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrProfs.lua
local ADDON_NAME, Addon = ...

WhatevrProfsDB = WhatevrProfsDB or {}

local useItems        = {}

local BUTTON_SIZE = 44
local ITEM_BUTTON_DEFAULT_POINT = {"TOPLEFT", UIParent, "CENTER", 34, 22}
local ITEM_BUTTON_SPACING = 8

local itemAnchor
local itemButtons = {}
local Masque
local itemMasqueGroup

-----------------------------------------------------------------------
-- Utility
-----------------------------------------------------------------------

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff00ff7f[WhatevrProfs]|r " .. msg)
end

local function GetItemIDFromInput(input)
    if not input or input == "" then return nil end

    local numID = tonumber(input)
    if numID then return numID end

    local link = input:match("(|c%x+|Hitem:%d+:[^|]+|h%[[^]]+%]|h|r)")
    if link then return tonumber(link:match("item:(%d+)")) end

    local bare = input:match("|Hitem:%d+:[^|]+|h%[[^]]+%]|h")
    if bare then return tonumber(bare:match("item:(%d+)")) end

    return nil
end

-----------------------------------------------------------------------
-- Masque + Button
-----------------------------------------------------------------------

local function EnsureMasque()
    if Masque then return end
    if LibStub then
        Masque = LibStub("Masque", true)
        if Masque then
            itemMasqueGroup = Masque:Group("WhatevrProfs")
        end
    end
end

local function SaveButtonPosition(targetButton, posKey)
    if not targetButton then return end
    local point, relTo, relPoint, x, y = targetButton:GetPoint(1)
    WhatevrProfsDB[posKey] = {
        point = point, relPoint = relPoint, x = x, y = y,
    }
end

local function ApplyButtonPosition(targetButton, posKey, defaultPoint)
    if not targetButton then return end
    targetButton:ClearAllPoints()
    local pos = WhatevrProfsDB[posKey]
    if pos then
        targetButton:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    else
        targetButton:SetPoint(unpack(defaultPoint))
    end
end

local function SaveUseItems()
    WhatevrProfsDB.useItems = {}
    for index, entry in ipairs(useItems) do
        WhatevrProfsDB.useItems[index] = {
            itemID = entry.itemID,
            glowCount = entry.glowCount,
        }
    end

    WhatevrProfsDB.useItemIDs = nil
    WhatevrProfsDB.useItemID = nil
    WhatevrProfsDB.useItemName = nil
end

local function SetButtonGlow(targetButton, enabled)
    if not targetButton or not targetButton.glow then return end

    if enabled then
        targetButton.glow:Show()
        if targetButton.glowAnim and not targetButton.glowAnim:IsPlaying() then
            targetButton.glowAnim:Play()
        end
    else
        if targetButton.glowAnim then
            targetButton.glowAnim:Stop()
        end
        targetButton.glow:SetAlpha(0)
        targetButton.glow:Hide()
    end
end

local function UpdateButtonItemVisual(targetButton, itemID, count, hidden)
    if not targetButton then return end

    if not itemID then
        targetButton:Hide()
        return
    end

    local itemName, itemLink, _, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
    if icon then
        targetButton.icon:SetTexture(icon)
    else
        targetButton.icon:SetTexture(nil)
    end

    if count and count > 0 then
        targetButton.count:SetText(count)
    else
        targetButton.count:SetText("")
    end

    -- Protected cooldowns cannot be changed by addon code during combat.
    -- PLAYER_REGEN_ENABLED refreshes them as soon as lockdown ends.
    if targetButton.cooldown and itemID and not InCombatLockdown() then
        local start, duration, enable = C_Item.GetItemCooldown(itemID)
        if start and duration then
            CooldownFrame_Set(targetButton.cooldown, start, duration, enable)
        else
            CooldownFrame_Set(targetButton.cooldown, 0, 0, 0)
        end
    end

    if targetButton.isSecureItemButton then
        targetButton.itemName = itemName
        targetButton.itemLink = itemLink
    end

    SetButtonGlow(targetButton, targetButton.glowCount ~= nil and count == targetButton.glowCount)

    if hidden then
        if (not targetButton.isSecureItemButton or not InCombatLockdown()) and targetButton:IsShown() then
            targetButton:Hide()
        end
    elseif not targetButton.isSecureItemButton or not InCombatLockdown() then
        targetButton:Show()
    end
end

local function AnchorItemBarFromTopLeft()
    if not itemAnchor then return end

    local left = itemAnchor:GetLeft()
    local top = itemAnchor:GetTop()
    local parentLeft = UIParent:GetLeft() or 0
    local parentBottom = UIParent:GetBottom() or 0
    if not left or not top then return end

    itemAnchor:ClearAllPoints()
    itemAnchor:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left - parentLeft, top - parentBottom)
end

local function CreateItemAnchor()
    if itemAnchor then return end

    itemAnchor = CreateFrame("Frame", "WhatevrProfsItemAnchor", UIParent)
    -- The anchor remains one button wide. The leftmost visible item occupies
    -- this position and every other item grows to its right.
    itemAnchor:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    itemAnchor:SetMovable(true)
    itemAnchor:SetClampedToScreen(true)
    itemAnchor:SetUserPlaced(false)

    ApplyButtonPosition(itemAnchor, "itemButtonPos", ITEM_BUTTON_DEFAULT_POINT)
    AnchorItemBarFromTopLeft()
end

local function CreateItemButton(index)
    CreateItemAnchor()

    if itemButtons[index] then
        return itemButtons[index]
    end

    local newButton = CreateFrame(
        "Button",
        "WhatevrProfsItemButton" .. index,
        itemAnchor,
        "SecureActionButtonTemplate"
    )
    newButton.isSecureItemButton = true
    newButton:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    newButton:RegisterForClicks("LeftButtonUp")
    newButton:RegisterForDrag("RightButton")
    newButton:SetAttribute("useOnKeyDown", false)
    newButton:SetAttribute("type", "macro")

    newButton:SetScript("OnDragStart", function()
        if not InCombatLockdown() then itemAnchor:StartMoving() end
    end)

    newButton:SetScript("OnDragStop", function()
        itemAnchor:StopMovingOrSizing()
        itemAnchor:SetUserPlaced(false)
        AnchorItemBarFromTopLeft()
        SaveButtonPosition(itemAnchor, "itemButtonPos")
    end)

    newButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.itemLink then
            GameTooltip:SetHyperlink(self.itemLink)
        elseif self.itemName then
            GameTooltip:SetText(self.itemName)
        else
            GameTooltip:SetText("No item tracked")
        end
        GameTooltip:AddLine("Left-click: use item", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Right-drag: move row", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)

    newButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    newButton.icon = newButton:CreateTexture(nil, "ARTWORK")
    newButton.icon:SetPoint("TOPLEFT", newButton, "TOPLEFT", 2, -2)
    newButton.icon:SetPoint("BOTTOMRIGHT", newButton, "BOTTOMRIGHT", -2, 2)
    newButton.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    newButton.count = newButton:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    newButton.count:SetPoint("BOTTOMRIGHT", newButton, "BOTTOMRIGHT", -2, 2)

    newButton.cooldown = CreateFrame("Cooldown", nil, newButton, "CooldownFrameTemplate")
    newButton.cooldown:SetAllPoints(newButton.icon)

    newButton.FloatingBG = newButton:CreateTexture(nil, "BACKGROUND")
    newButton.FloatingBG:SetAllPoints(newButton)
    newButton.FloatingBG:SetColorTexture(0, 0, 0, 0.85)

    newButton:SetNormalAtlas("UI-HUD-ActionBar-IconFrame")
    newButton.normalTexture = newButton:GetNormalTexture()
    newButton.normalTexture:SetAllPoints(newButton)

    newButton.glow = newButton:CreateTexture(nil, "OVERLAY")
    newButton.glow:SetPoint("TOPLEFT", newButton, "TOPLEFT", 0, 0)
    newButton.glow:SetPoint("BOTTOMRIGHT", newButton, "BOTTOMRIGHT", 0, 0)
    newButton.glow:SetAtlas("UI-HUD-ActionBar-IconFrame-Border")
    newButton.glow:SetBlendMode("ADD")
    newButton.glow:SetAlpha(0)
    newButton.glow:Hide()

    newButton.glowAnim = newButton.glow:CreateAnimationGroup()
    newButton.glowAnim:SetLooping("REPEAT")

    local fadeIn = newButton.glowAnim:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0.35)
    fadeIn:SetToAlpha(1)
    fadeIn:SetDuration(0.45)
    fadeIn:SetOrder(1)

    local fadeOut = newButton.glowAnim:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1)
    fadeOut:SetToAlpha(0.35)
    fadeOut:SetDuration(0.45)
    fadeOut:SetOrder(2)

    local font, _, flags = newButton.count:GetFont()
    newButton.count:SetFont(font, 24, flags)
    newButton.count:SetShadowColor(0, 0, 0, 1)
    newButton.count:SetShadowOffset(1, -1)

    EnsureMasque()
    if itemMasqueGroup then
        itemMasqueGroup:AddButton(newButton, {
            Backdrop = newButton.FloatingBG,
            Icon = newButton.icon,
            Normal = newButton.normalTexture,
            Cooldown = newButton.cooldown,
            Count = newButton.count,
        })
    end

    itemButtons[index] = newButton
    return newButton
end

local function LayoutItemButtons()
    CreateItemAnchor()

    for index, entry in ipairs(useItems) do
        local currentButton = CreateItemButton(index)
        currentButton:ClearAllPoints()
        if index == 1 then
            currentButton:SetPoint("LEFT", itemAnchor, "LEFT", 0, 0)
        else
            currentButton:SetPoint("LEFT", itemButtons[index - 1], "RIGHT", ITEM_BUTTON_SPACING, 0)
        end

        currentButton.itemID = entry.itemID
        currentButton.glowCount = entry.glowCount
        currentButton:SetAttribute("macrotext", "/use item:" .. entry.itemID)
    end

    for index = #useItems + 1, #itemButtons do
        local currentButton = itemButtons[index]
        currentButton.itemID = nil
        currentButton.itemName = nil
        currentButton.itemLink = nil
        currentButton.glowCount = nil
        currentButton:SetAttribute("macrotext", nil)
        SetButtonGlow(currentButton, false)
        currentButton:Hide()
    end

    if itemMasqueGroup then
        itemMasqueGroup:ReSkin()
    end
end

local function ReflowVisibleItemButtons(visibleFlags)
    if InCombatLockdown() then return end

    local previousVisibleButton = nil
    for index, isVisible in ipairs(visibleFlags) do
        local currentButton = itemButtons[index]
        if currentButton and isVisible then
            currentButton:ClearAllPoints()
            if previousVisibleButton then
                currentButton:SetPoint("LEFT", previousVisibleButton, "RIGHT", ITEM_BUTTON_SPACING, 0)
            else
                currentButton:SetPoint("LEFT", itemAnchor, "LEFT", 0, 0)
            end
            previousVisibleButton = currentButton
        end
    end
end

-----------------------------------------------------------------------
-- Update Button
-----------------------------------------------------------------------

local function UpdateItemButtonVisual()
    if (Addon.IsRuntimeEnabled and not Addon.IsRuntimeEnabled()) or #useItems == 0 or WhatevrProfsDB.itemButtonHidden or not IsResting() then
        for _, currentButton in ipairs(itemButtons) do
            if not InCombatLockdown() then
                currentButton:Hide()
            end
        end
        if itemAnchor and not InCombatLockdown() then
            itemAnchor:Hide()
        end
    else
        if not InCombatLockdown() then
            itemAnchor:Show()
        end
        local visibleFlags = {}
        for index, entry in ipairs(useItems) do
            local count = C_Item.GetItemCount(entry.itemID) or 0
            local hideForEmpty = WhatevrProfsDB.itemHideEmpty and count == 0
            visibleFlags[index] = not hideForEmpty
            UpdateButtonItemVisual(itemButtons[index], entry.itemID, count, hideForEmpty)
        end
        ReflowVisibleItemButtons(visibleFlags)
    end

end

local function SetUseItem(itemID)
    CreateItemAnchor()

    if not itemID then
        if InCombatLockdown() then
            Print("Cannot clear item buttons while in combat.")
            return
        end

        wipe(useItems)
        SaveUseItems()
        LayoutItemButtons()
        Print("Item buttons cleared.")
        UpdateItemButtonVisual()
        return
    end

    if InCombatLockdown() then
        Print("Cannot change item buttons while in combat.")
        return
    end

    for _, entry in ipairs(useItems) do
        if entry.itemID == itemID then
            Print("Item button already exists for item ID: " .. itemID)
            UpdateItemButtonVisual()
            return
        end
    end

    local name = C_Item.GetItemInfo(itemID)
    table.insert(useItems, {
        itemID = itemID,
        itemName = name or nil,
        glowCount = nil,
    })

    SaveUseItems()
    LayoutItemButtons()

    if name then
        Print("Added item button: " .. name .. " (ID " .. itemID .. ")")
    else
        Print("Added item button for item ID: " .. itemID .. " (name not cached)")
    end

    UpdateItemButtonVisual()
end

local function RemoveUseItem(itemID)
    if InCombatLockdown() then
        Print("Cannot change item buttons while in combat.")
        return
    end

    for index, entry in ipairs(useItems) do
        if entry.itemID == itemID then
            table.remove(useItems, index)
            SaveUseItems()
            LayoutItemButtons()
            Print("Removed item button for item ID: " .. itemID)
            UpdateItemButtonVisual()
            return
        end
    end

    Print("Item button not found for item ID: " .. itemID)
end

local function SetUseItemGlow(itemID, glowCount)
    for _, entry in ipairs(useItems) do
        if entry.itemID == itemID then
            entry.glowCount = glowCount
            SaveUseItems()
            UpdateItemButtonVisual()
            if glowCount == nil then
                Print(string.format("Glow count for item ID %d cleared", itemID))
            else
                Print(string.format("Glow count for item ID %d set to %d", itemID, glowCount))
            end
            return
        end
    end

    Print("Item button not found for item ID: " .. itemID)
end

-----------------------------------------------------------------------
-- Settings API
-----------------------------------------------------------------------

function Addon.GetTrackedItems()
    local items = {}
    for index, entry in ipairs(useItems) do
        local itemName, _, _, _, _, _, _, _, _, icon = C_Item.GetItemInfo(entry.itemID)
        items[index] = {
            itemID = entry.itemID,
            itemName = itemName or entry.itemName,
            icon = icon,
            glowCount = entry.glowCount,
            count = C_Item.GetItemCount(entry.itemID) or 0,
        }
    end
    return items
end

function Addon.AddTrackedItem(input)
    local itemID = GetItemIDFromInput(input)
    if not itemID then
        Print("Invalid item input. Use itemID or shift-click an item.")
        return false
    end
    if InCombatLockdown() then
        Print("Cannot change item buttons while in combat.")
        return false
    end
    SetUseItem(itemID)
    return true
end

function Addon.RemoveTrackedItem(itemID)
    itemID = tonumber(itemID)
    if itemID then
        RemoveUseItem(itemID)
    end
end

function Addon.SetTrackedItemGlow(itemID, glowCount)
    itemID = tonumber(itemID)
    if itemID then
        SetUseItemGlow(itemID, glowCount ~= nil and tonumber(glowCount) or nil)
    end
end

function Addon.ClearTrackedItems()
    SetUseItem(nil)
end

function Addon.AreItemButtonsEnabled()
    return not WhatevrProfsDB.itemButtonHidden
end

function Addon.SetItemButtonsEnabled(enabled)
    WhatevrProfsDB.itemButtonHidden = not enabled
    UpdateItemButtonVisual()
end

function Addon.GetHideEmptyItems()
    return WhatevrProfsDB.itemHideEmpty == true
end

function Addon.SetHideEmptyItems(enabled)
    WhatevrProfsDB.itemHideEmpty = enabled == true
    UpdateItemButtonVisual()
end

-----------------------------------------------------------------------
-- Slash Commands
-----------------------------------------------------------------------

local function SlashHandler(msg)
    if Addon.IsRuntimeEnabled and not Addon.IsRuntimeEnabled() then return end
    msg = msg and msg:match("^%s*(.-)%s*$") or ""
    local lower = msg:lower()

    if msg == "" then
        if Addon.OpenSettings then
            Addon.OpenSettings()
        else
            Print("Settings are not available yet.")
        end
        return
    elseif lower == "help" then
        Print("Usage:")
        Print("/whatevrprofs                - Open settings panel")
        Print("/whatevrprofs <item>         - Add usable item button")
        Print("/whatevrprofs <item> glow <#> - Set glow threshold for one item")
        Print("/whatevrprofs remove <item>  - Remove one usable item button")
        Print("/whatevrprofs status         - Show current item buttons")
        Print("/whatevrprofs show empty     - Show zero-count item buttons")
        Print("/whatevrprofs hide empty     - Hide zero-count item buttons")
        Print("/whatevrprofs clear          - Clear usable item buttons")
        Print("/whatevrprofs show           - Enable item buttons while resting")
        Print("/whatevrprofs hide           - Hide item buttons")
        Print("/whatevrprofs concentration|dundun|fused - Open a profession tracker")
        Print("/whatevrprofs open           - Toggle all profession trackers")
        Print("/whatevrprofs reagents       - Toggle the reagent tracker")
        Print("/whatevrprofs launcher show  - Enable the launcher while resting")
        Print("/whatevrprofs launcher hide  - Hide the launcher")
        Print("/whatevrprofs scan           - Save this character's profession snapshot")
        Print("/whatevrprofs reset          - Clear profession tracker snapshots")
        Print("/whatevrprofs unhide         - Restore hidden profession tracker rows")
        return
    end

    if lower == "status" then
        if #useItems > 0 then
            for _, entry in ipairs(useItems) do
                local count = C_Item.GetItemCount(entry.itemID) or 0
                if entry.glowCount then
                    Print(string.format("Item button: %s (%d) x%d glow=%d", entry.itemName or entry.itemID, entry.itemID, count, entry.glowCount))
                else
                    Print(string.format("Item button: %s (%d) x%d", entry.itemName or entry.itemID, entry.itemID, count))
                end
            end
        else
            Print("No usable items are assigned.")
        end
        Print("Hide empty: " .. (WhatevrProfsDB.itemHideEmpty and "on" or "off"))
        return

    elseif msg:match("^.-%s+[Gg][Ll][Oo][Ww]%s+%d+%s*$") then
        local itemText, glowText = msg:match("^(.-)%s+[Gg][Ll][Oo][Ww]%s+(%d+)%s*$")
        local itemID = GetItemIDFromInput(itemText)
        local glowCount = tonumber(glowText)
        if not itemID or glowCount == nil then
            Print("Invalid item or glow count.")
            return
        end
        SetUseItemGlow(itemID, glowCount)
        return

    elseif lower:match("^remove%s+") then
        local removeTarget = msg:match("^%s*[Rr][Ee][Mm][Oo][Vv][Ee]%s+(.+)$")
        local itemID = GetItemIDFromInput(removeTarget)
        if not itemID then
            Print("Invalid item input. Use itemID or shift-click an item.")
            return
        end
        RemoveUseItem(itemID)
        return

    elseif lower == "clear" then
        SetUseItem(nil)
        return

    elseif lower == "show empty" then
        WhatevrProfsDB.itemHideEmpty = false
        UpdateItemButtonVisual()
        return

    elseif lower == "hide empty" then
        WhatevrProfsDB.itemHideEmpty = true
        UpdateItemButtonVisual()
        return

    elseif lower == "show" then
        WhatevrProfsDB.itemButtonHidden = false
        UpdateItemButtonVisual()
        return

    elseif lower == "hide" then
        WhatevrProfsDB.itemButtonHidden = true
        UpdateItemButtonVisual()
        return
    end

    if lower=="reagents" and Addon.ToggleReagentTracker then
        Addon.ToggleReagentTracker()
        return
    end

    if Addon.HandleProfessionCommand and Addon.HandleProfessionCommand(msg) then
        return
    end

    local itemID = GetItemIDFromInput(msg)
    if not itemID then
        Print("Invalid item input. Use itemID or shift-click an item.")
        return
    end

    SetUseItem(itemID)
end

SLASH_WHATEVRPROFS1 = "/whatevrprofs"
SLASH_WHATEVRPROFS2 = "/profs"
SlashCmdList["WHATEVRPROFS"] = SlashHandler

-----------------------------------------------------------------------
-- Events
-----------------------------------------------------------------------

local frame = CreateFrame("Frame")

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        local addon = ...
        if addon == ADDON_NAME then
            WhatevrProfsDB = WhatevrProfsDB or {}
            if WhatevrProfsDB.itemHideEmpty == nil then
                WhatevrProfsDB.itemHideEmpty = false
            end

            if WhatevrProfsDB.useItems then
                for _, entry in ipairs(WhatevrProfsDB.useItems) do
                    table.insert(useItems, {
                        itemID = entry.itemID,
                        itemName = C_Item.GetItemInfo(entry.itemID),
                        glowCount = entry.glowCount,
                    })
                end
            elseif WhatevrProfsDB.useItemIDs then
                for _, itemID in ipairs(WhatevrProfsDB.useItemIDs) do
                    table.insert(useItems, {
                        itemID = itemID,
                        itemName = C_Item.GetItemInfo(itemID),
                        glowCount = nil,
                    })
                end
            elseif WhatevrProfsDB.useItemID then
                table.insert(useItems, {
                    itemID = WhatevrProfsDB.useItemID,
                    itemName = WhatevrProfsDB.useItemName,
                    glowCount = nil,
                })
            end

            SaveUseItems()

            CreateItemAnchor()
            LayoutItemButtons()
            UpdateItemButtonVisual()
        end

    elseif event == "GET_ITEM_INFO_RECEIVED" then
        local itemID, success = ...
        if success then
            for _, entry in ipairs(useItems) do
                if entry.itemID == itemID then
                    entry.itemName = C_Item.GetItemInfo(itemID)
                    UpdateItemButtonVisual()
                    break
                end
            end
        end
    elseif event == "BAG_UPDATE_DELAYED"
        or event == "BAG_UPDATE_COOLDOWN"
        or event == "PLAYER_UPDATE_RESTING"
        or event == "PLAYER_REGEN_ENABLED"
    then
        if #useItems > 0 then
            UpdateItemButtonVisual()
        end
    end
end)

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
frame:RegisterEvent("BAG_UPDATE_DELAYED")
frame:RegisterEvent("BAG_UPDATE_COOLDOWN")
frame:RegisterEvent("PLAYER_UPDATE_RESTING")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")

if Addon.RegisterProfessionLifecycle then
    local events={"ADDON_LOADED","GET_ITEM_INFO_RECEIVED","BAG_UPDATE_DELAYED","BAG_UPDATE_COOLDOWN","PLAYER_UPDATE_RESTING","PLAYER_REGEN_ENABLED"}
    local initialized=false
    Addon.RegisterProfessionLifecycle(function()
        for _,event in ipairs(events) do frame:RegisterEvent(event) end
        if not initialized then
            initialized=true
            frame:GetScript("OnEvent")(frame,"ADDON_LOADED",ADDON_NAME)
        else
            LayoutItemButtons();UpdateItemButtonVisual()
        end
    end,function()
        frame:UnregisterAllEvents()
        if itemAnchor then itemAnchor:StopMovingOrSizing() end
        UpdateItemButtonVisual()
        for _,button in ipairs(itemButtons) do SetButtonGlow(button,false) end
    end)
end

-- END FEATURE: WhatevrProfs.lua
  end
  InitializeFeature(addonName,Profs,core)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrProfs_ProfessionTracker.lua
local ADDON_NAME, Addon = ...

local MODULE_KEY = "professionTracker"
local SHARD_OF_DUNDUN_CURRENCY_ID = 3376
local FUSED_VITALITY_ITEM_ID = 245345
local DEFAULT_SHARD_WEEKLY_CAP = 8
local DEFAULT_SHARD_TOTAL_CAP = 8
local CONCENTRATION_PER_HOUR = 10

local PROFESSION_NAMES = {
    [164] = "Blacksmithing",
    [165] = "Leatherworking",
    [171] = "Alchemy",
    [182] = "Herbalism",
    [185] = "Cooking",
    [186] = "Mining",
    [197] = "Tailoring",
    [202] = "Engineering",
    [333] = "Enchanting",
    [356] = "Fishing",
    [393] = "Skinning",
    [755] = "Jewelcrafting",
    [773] = "Inscription",
    [794] = "Archaeology",
}

local PROFESSION_LABELS = {
    [164] = "BS",
    [165] = "LW",
    [171] = "Alch",
    [182] = "Herb",
    [185] = "Cook",
    [186] = "Mine",
    [197] = "Tail",
    [202] = "Eng",
    [333] = "Ench",
    [356] = "Fish",
    [393] = "Skin",
    [755] = "JC",
    [773] = "Insc",
    [794] = "Arch",
}

local concentrationCurrencyIDs
local windows = {}
local windowRows = {}
local professionWindowHooks = {}
local launcherButton
local editModeHooked = false

local function Print(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cff00ff7f[WhatevrProfs]|r " .. tostring(message))
end

local function GetModuleDB()
    WhatevrProfsDB = WhatevrProfsDB or {}
    WhatevrProfsDB[MODULE_KEY] = WhatevrProfsDB[MODULE_KEY] or {}
    WhatevrProfsDB[MODULE_KEY].characters = WhatevrProfsDB[MODULE_KEY].characters or {}
    WhatevrProfsDB[MODULE_KEY].windowPositions = WhatevrProfsDB[MODULE_KEY].windowPositions or {}
    WhatevrProfsDB[MODULE_KEY].launcherButton = WhatevrProfsDB[MODULE_KEY].launcherButton or {}
    WhatevrProfsDB[MODULE_KEY].hiddenRows = WhatevrProfsDB[MODULE_KEY].hiddenRows or {}
    return WhatevrProfsDB[MODULE_KEY]
end

local function GetCharacterKey()
    return UnitName("player") .. "-" .. GetRealmName()
end

local function SortedKeys(source)
    local keys = {}
    for key in pairs(source or {}) do
        table.insert(keys, key)
    end
    table.sort(keys)
    return keys
end

local function GetCurrencyQuantity(currencyID)
    if not C_CurrencyInfo or not C_CurrencyInfo.GetCurrencyInfo then
        return 0, nil, nil, nil
    end

    local info = C_CurrencyInfo.GetCurrencyInfo(currencyID)
    if not info then
        return 0, nil, nil, nil
    end

    return info.quantity or 0, info.quantityEarnedThisWeek, info.maxWeeklyQuantity, info.maxQuantity
end

local function DiscoverConcentrationCurrencies()
    if concentrationCurrencyIDs then
        return concentrationCurrencyIDs
    end

    concentrationCurrencyIDs = {}
    if not C_CurrencyInfo or not C_CurrencyInfo.GetCurrencyInfo then
        return concentrationCurrencyIDs
    end

    for currencyID = 3000, 3300 do
        local info = C_CurrencyInfo.GetCurrencyInfo(currencyID)
        local name = info and info.name
        if name and name:find("Concentration") then
            for skillLine, professionName in pairs(PROFESSION_NAMES) do
                if name:find(professionName) then
                    concentrationCurrencyIDs[skillLine] = currencyID
                end
            end
        end
    end

    return concentrationCurrencyIDs
end

local function ScanProfessions()
    local professions = {}
    local apiWorking = false

    local function scanProfession(professionIndex, isPrimary)
        if not professionIndex then
            return
        end

        local name, icon, skillLevel, maxSkillLevel, _, _, skillLine, _, _, _, currentLevelName = GetProfessionInfo(professionIndex)
        if skillLine then
            apiWorking = true
        end
        if not skillLine then
            return
        end

        professions[skillLine] = {
            name = name or PROFESSION_NAMES[skillLine] or ("Profession " .. skillLine),
            label = PROFESSION_LABELS[skillLine] or tostring(skillLine),
            icon = icon,
            isPrimary = isPrimary == true,
            skillLine = skillLine,
            skillLevel = skillLevel or 0,
            maxSkillLevel = maxSkillLevel or 0,
            currentLevelName = currentLevelName,
        }
    end

    local p1, p2, p3, p4, p5 = GetProfessions()
    scanProfession(p1, true)
    scanProfession(p2, true)
    scanProfession(p3, false)
    scanProfession(p4, false)
    scanProfession(p5, false)

    return professions, apiWorking
end

local function CountItemInBags(itemID)
    local total = 0
    if not C_Container or not C_Container.GetContainerNumSlots or not C_Container.GetContainerItemInfo then
        return total, false
    end

    local bagScanValid = (C_Container.GetContainerNumSlots(0) or 0) > 0
    for bag = 0, 5 do
        local numSlots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, numSlots do
            local slotInfo = C_Container.GetContainerItemInfo(bag, slot)
            if slotInfo and slotInfo.itemID == itemID then
                total = total + (slotInfo.stackCount or 1)
            end
        end
    end

    return total, bagScanValid
end

local function ScanConcentration(professions)
    local concentration = {}
    local currencyIDs = DiscoverConcentrationCurrencies()

    for skillLine in pairs(professions or {}) do
        local currencyID = currencyIDs[skillLine]
        if currencyID then
            local quantity, _, _, maxQuantity = GetCurrencyQuantity(currencyID)
            concentration[skillLine] = {
                currencyID = currencyID,
                quantity = quantity,
                maxQuantity = maxQuantity or 1000,
            }
        end
    end

    return concentration
end

local function SaveCurrentCharacter()
    if Addon.IsRuntimeEnabled and not Addon.IsRuntimeEnabled() then return end
    local db = GetModuleDB()
    local key = GetCharacterKey()
    local previous = db.characters[key]

    local professions, apiWorking = ScanProfessions()
    if not apiWorking and previous and previous.professions then
        professions = previous.professions
    end

    local shardQuantity, shardWeeklyEarned, shardWeeklyCap, shardTotalCap = GetCurrencyQuantity(SHARD_OF_DUNDUN_CURRENCY_ID)
    local fusedVitality, bagScanValid = CountItemInBags(FUSED_VITALITY_ITEM_ID)
    if not bagScanValid and previous then
        fusedVitality = previous.fusedVitality or 0
    end

    db.characters[key] = {
        name = UnitName("player"),
        realm = GetRealmName(),
        class = select(2, UnitClass("player")),
        level = UnitLevel("player"),
        lastSaved = GetServerTime(),
        professions = professions,
        concentration = ScanConcentration(professions),
        shardOfDundun = {
            quantity = shardQuantity,
            weeklyEarned = shardWeeklyEarned or 0,
            weeklyCap = shardWeeklyCap or DEFAULT_SHARD_WEEKLY_CAP,
            totalCap = shardTotalCap or DEFAULT_SHARD_TOTAL_CAP,
        },
        fusedVitality = fusedVitality,
    }
end

local function TrimCellText(text, maxChars)
    text = tostring(text or "")
    if #text <= maxChars then
        return text
    end
    return text:sub(1, maxChars - 3) .. "..."
end

local function FormatUpdatedTime(character)
    if not character.lastSaved then
        return "n/a"
    end

    local age = GetServerTime() - character.lastSaved
    if age < 60 then
        return "now"
    elseif age < 3600 then
        return string.format("%dm", math.floor(age / 60))
    elseif age < 86400 then
        return string.format("%dh", math.floor(age / 3600))
    end

    return string.format("%dd", math.floor(age / 86400))
end

local function FormatProfessionList(character)
    local parts = {}
    for _, skillLine in ipairs(SortedKeys(character.professions)) do
        local profession = character.professions[skillLine]
        table.insert(parts, profession.label or profession.name or tostring(skillLine))
    end

    if #parts == 0 then
        return "n/a"
    end

    return table.concat(parts, ", ")
end

local function FormatConcentrationList(character)
    local parts = {}
    for _, skillLine in ipairs(SortedKeys(character.professions)) do
        local profession = character.professions[skillLine]
        local concentration = character.concentration and character.concentration[skillLine]
        if concentration then
            table.insert(parts, string.format(
                "%s %d/%d",
                profession.label or profession.name,
                concentration.quantity or 0,
                concentration.maxQuantity or 1000
            ))
        end
    end

    if #parts == 0 then
        return "n/a"
    end

    return table.concat(parts, ", ")
end

local function FormatTimeToMax(current, maxQuantity)
    current = current or 0
    maxQuantity = maxQuantity or 1000
    if current >= maxQuantity then
        return "|cff00ff00MAX|r"
    end

    local remaining = maxQuantity - current
    local hours = math.ceil(remaining / CONCENTRATION_PER_HOUR)
    if hours <= 0 then
        return "|cff00ff00MAX|r"
    end

    return string.format("|cff00ccff%dh|r", hours)
end

local function CalculateConcentration(character, concentration)
    local snapshotQuantity = concentration.quantity or 0
    local maxQuantity = concentration.maxQuantity or 1000
    local lastSaved = character.lastSaved
    if not lastSaved or snapshotQuantity >= maxQuantity then
        return math.min(snapshotQuantity, maxQuantity), 0
    end

    local elapsedSeconds = math.max(0, GetServerTime() - lastSaved)
    local regenerated = math.floor(elapsedSeconds * CONCENTRATION_PER_HOUR / 3600)
    local calculatedQuantity = math.min(maxQuantity, snapshotQuantity + regenerated)
    return calculatedQuantity, calculatedQuantity - snapshotQuantity
end

local function GetClassTextColor(character)
    local classFile = character and character.class
    local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if color then
        return { r = color.r, g = color.g, b = color.b }
    end

    return { r = 1, g = 1, b = 1 }
end

local function CreateCell(parent, width, height, justify)
    local cell = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    cell:SetSize(width, height)
    cell:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 8,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    cell:SetBackdropColor(0.06, 0.06, 0.07, 0.86)
    cell:SetBackdropBorderColor(0.22, 0.22, 0.24, 1)

    cell.text = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cell.text:SetPoint("LEFT", cell, "LEFT", 5, 0)
    cell.text:SetPoint("RIGHT", cell, "RIGHT", -5, 0)
    cell.text:SetJustifyH(justify or "LEFT")
    cell.text:SetWordWrap(false)

    return cell
end

local function SetCellText(cell, text, maxChars, icon, color)
    cell.fullText = tostring(text or "")
    cell.text:SetText(TrimCellText(cell.fullText, maxChars or 24))

    if color then
        cell.text:SetTextColor(color.r or 1, color.g or 1, color.b or 1, color.a or 1)
    else
        cell.text:SetTextColor(1, 1, 1, 1)
    end

    if icon then
        if not cell.icon then
            cell.icon = cell:CreateTexture(nil, "ARTWORK")
            cell.icon:SetSize(18, 18)
            cell.icon:SetPoint("LEFT", cell, "LEFT", 5, 0)
        end
        cell.icon:SetTexture(icon)
        cell.icon:Show()
        cell.text:ClearAllPoints()
        cell.text:SetPoint("LEFT", cell.icon, "RIGHT", 5, 0)
        cell.text:SetPoint("RIGHT", cell, "RIGHT", -5, 0)
    elseif cell.icon then
        cell.icon:Hide()
        cell.text:ClearAllPoints()
        cell.text:SetPoint("LEFT", cell, "LEFT", 5, 0)
        cell.text:SetPoint("RIGHT", cell, "RIGHT", -5, 0)
    end
end

local function SaveWindowPosition(kind, frame)
    if not kind or not frame then
        return
    end

    local point, _, relativePoint, x, y = frame:GetPoint(1)
    local db = GetModuleDB()
    db.windowPositions[kind] = {
        point = point,
        relativePoint = relativePoint,
        x = x,
        y = y,
    }
end

local function ApplyWindowPosition(kind, frame, defaultPoint)
    if not kind or not frame then
        return
    end

    local db = GetModuleDB()
    local position = db.windowPositions[kind]
    frame:ClearAllPoints()

    if position then
        frame:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
    else
        frame:SetPoint(unpack(defaultPoint))
    end
end

local function GetHiddenRowKey(kind, rowData)
    return kind .. ":" .. tostring(rowData.rowID or rowData.character or "")
end

local function IsRowHidden(kind, rowData)
    local db = GetModuleDB()
    return db.hiddenRows[GetHiddenRowKey(kind, rowData)] == true
end

local function HideTrackerRow(kind, rowData)
    local db = GetModuleDB()
    db.hiddenRows[GetHiddenRowKey(kind, rowData)] = true
end

local function ConfirmHideTrackerRow(kind, rowData, refreshCallback)
    local rowLabel = rowData.character or "this row"
    if kind == "Concentration" and rowData.profession then
        rowLabel = rowLabel .. " (" .. rowData.profession .. ")"
    end

    StaticPopupDialogs["WHATEVR_PROFS_HIDE_ROW"] = StaticPopupDialogs["WHATEVR_PROFS_HIDE_ROW"] or {
        text = "Hide this tracker row?",
        button1 = YES,
        button2 = NO,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
        OnAccept = function(self, data)
            HideTrackerRow(data.kind, data.rowData)
            if data.refreshCallback then
                data.refreshCallback()
            end
        end,
    }

    StaticPopupDialogs["WHATEVR_PROFS_HIDE_ROW"].text = "Hide " .. rowLabel .. "?"
    StaticPopup_Show("WHATEVR_PROFS_HIDE_ROW", nil, nil, {
        kind = kind,
        rowData = rowData,
        refreshCallback = refreshCallback,
    })
end

local function ClearHiddenRows()
    local db = GetModuleDB()
    db.hiddenRows = {}
end

local function CreateSpreadsheetWindow(kind, title, columns, rowBuilder, tooltipBuilder, defaultPoint)
    local rowHeight = 24
    local headerHeight = 26
    local useDefaultFrameStyle = kind == "Concentration" or kind == "Dundun" or kind == "FusedVitality"
    local hideScrollBar = useDefaultFrameStyle
    local width = hideScrollBar and 0 or 28
    for _, column in ipairs(columns) do
        width = width + column.width
    end

    local frameTemplate = "ButtonFrameTemplate"
    local frame = CreateFrame("Frame", "WhatevrProfs" .. kind .. "Window", UIParent, frameTemplate)
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetSize(width + 32, 360)
    ApplyWindowPosition(kind, frame, defaultPoint)
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveWindowPosition(kind, self)
    end)
    frame:SetClampedToScreen(true)
    frame:SetTitle(title)

    if not useDefaultFrameStyle then
        frame.refreshButton = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
        frame.refreshButton:SetSize(72, 22)
        frame.refreshButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -42, -13)
        frame.refreshButton:SetText("Refresh")
        frame.refreshButton:SetScript("OnClick", function()
            SaveCurrentCharacter()
            frame:Refresh()
        end)
    end

    frame.closeButton = frame.CloseButton or CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    if not frame.CloseButton then
        frame.closeButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -6)
    end

    frame.header = CreateFrame("Frame", nil, frame)
    frame.header:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, useDefaultFrameStyle and -32 or -44)
    frame.header:SetSize(width, headerHeight)

    local previousHeader
    for _, column in ipairs(columns) do
        local header = CreateCell(frame.header, column.width, headerHeight, "CENTER")
        header:SetBackdropColor(0.12, 0.13, 0.15, 1)
        header.text:SetFontObject("GameFontNormalSmall")
        header.text:SetText(column.label)
        if previousHeader then
            header:SetPoint("LEFT", previousHeader, "RIGHT", 0, 0)
        else
            header:SetPoint("LEFT", frame.header, "LEFT", 0, 0)
        end
        previousHeader = header
    end

    frame.scrollFrame = CreateFrame("ScrollFrame", nil, frame)
    frame.scrollFrame:SetPoint("TOPLEFT", frame.header, "BOTTOMLEFT", 0, -4)
    frame.scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", hideScrollBar and -16 or -32, 16)

    frame.content = CreateFrame("Frame", nil, frame.scrollFrame)
    frame.content:SetSize(width, 1)
    frame.scrollFrame:SetScrollChild(frame.content)

    if not hideScrollBar then
        frame.scrollBar = CreateFrame("EventFrame", nil, frame.scrollFrame, "MinimalScrollBar")
        frame.scrollBar:SetPoint("TOPLEFT", frame.scrollFrame, "TOPRIGHT", 5, 0)
        frame.scrollBar:SetPoint("BOTTOMLEFT", frame.scrollFrame, "BOTTOMRIGHT", 5, 0)
        ScrollUtil.InitScrollFrameWithScrollBar(frame.scrollFrame, frame.scrollBar)
    end

    if hideScrollBar then
        frame.scrollFrame:EnableMouseWheel(true)
        frame.scrollFrame:SetScript("OnMouseWheel", function(self, delta)
            local maxScroll = math.max(0, frame.content:GetHeight() - self:GetHeight())
            local nextScroll = self:GetVerticalScroll() - (delta * rowHeight * 3)
            self:SetVerticalScroll(math.max(0, math.min(maxScroll, nextScroll)))
        end)
    end

    frame.emptyText = frame.content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    frame.emptyText:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 8, -8)
    frame.emptyText:SetText("No character snapshots yet. Log into each alt once.")
    frame.emptyText:Hide()

    windowRows[kind] = {}

    function frame:Refresh()
        local db = GetModuleDB()
        local keys = SortedKeys(db.characters)
        local rows = windowRows[kind]
        local displayRows = {}
        local yOffset = 0

        for _, characterKey in ipairs(keys) do
            local character = db.characters[characterKey]
            local rowData = rowBuilder(characterKey, character)
            if rowData and rowData[1] then
                for _, childRow in ipairs(rowData) do
                    childRow._characterKey = characterKey
                    childRow._character = character
                    if not IsRowHidden(kind, childRow) then
                        table.insert(displayRows, childRow)
                    end
                end
            elseif rowData then
                rowData._characterKey = characterKey
                rowData._character = character
                if not IsRowHidden(kind, rowData) then
                    table.insert(displayRows, rowData)
                end
            end
        end

        table.sort(displayRows, function(left, right)
            local leftValue = left.sortValue
            local rightValue = right.sortValue
            if leftValue ~= nil or rightValue ~= nil then
                leftValue = leftValue or 0
                rightValue = rightValue or 0
                if leftValue ~= rightValue then
                    return leftValue > rightValue
                end
            end
            return tostring(left.character or "") < tostring(right.character or "")
        end)

        for rowIndex, rowData in ipairs(displayRows) do
            local characterKey = rowData._characterKey
            local character = rowData._character
            local row = rows[rowIndex]
            if not row then
                row = CreateFrame("Frame", nil, frame.content)
                row:SetSize(width, rowHeight)
                row:EnableMouse(true)
                row.cells = {}

                local previousCell
                for _, column in ipairs(columns) do
                    local cell = CreateCell(row, column.width, rowHeight, column.justify)
                    if previousCell then
                        cell:SetPoint("LEFT", previousCell, "RIGHT", 0, 0)
                    else
                        cell:SetPoint("LEFT", row, "LEFT", 0, 0)
                    end
                    row.cells[column.key] = cell
                    previousCell = cell
                end

                rows[rowIndex] = row
            end

            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 0, -yOffset)
            row:SetScript("OnEnter", function(self)
                if tooltipBuilder then
                    tooltipBuilder(self, characterKey, character, rowData)
                end
            end)
            row:SetScript("OnLeave", GameTooltip_Hide)
            row:SetScript("OnMouseUp", function(_, button)
                if button == "RightButton" then
                    GameTooltip:Hide()
                    ConfirmHideTrackerRow(kind, rowData, function()
                        frame:Refresh()
                    end)
                end
            end)

            local isCurrentCharacter = characterKey == GetCharacterKey()
            for _, column in ipairs(columns) do
                local cell = row.cells[column.key]
                SetCellText(cell, rowData[column.key], column.maxChars, rowData[column.key .. "Icon"], rowData[column.key .. "Color"])
                if isCurrentCharacter then
                    cell:SetBackdropColor(0.30, 0.28, 0.18, 0.95)
                    cell:SetBackdropBorderColor(0.55, 0.50, 0.30, 1)
                else
                    cell:SetBackdropColor(0.06, 0.06, 0.07, 0.86)
                    cell:SetBackdropBorderColor(0.22, 0.22, 0.24, 1)
                end
            end

            row:Show()
            yOffset = yOffset + rowHeight
        end

        for rowIndex = #displayRows + 1, #rows do
            rows[rowIndex]:Hide()
        end

        frame.content:SetHeight(math.max(1, yOffset))
        frame.emptyText:SetShown(#displayRows == 0)
    end

    frame:Hide()
    tinsert(UISpecialFrames, frame:GetName())
    return frame
end

local function BuildConcentrationRow(characterKey, character)
    local rows = {}

    for _, skillLine in ipairs(SortedKeys(character.professions)) do
        local profession = character.professions[skillLine]
        local concentration = character.concentration and character.concentration[skillLine]
        if profession and profession.isPrimary ~= false and concentration then
            local maxQuantity = concentration.maxQuantity or 1000
            local current, estimatedGain = CalculateConcentration(character, concentration)
            local currentColor = nil
            if current >= maxQuantity then
                currentColor = { r = 0, g = 1, b = 0 }
            end

            table.insert(rows, {
                character = characterKey,
                characterIcon = profession.icon,
                characterColor = GetClassTextColor(character),
                rowID = characterKey .. ":" .. tostring(skillLine),
                profession = profession.label or profession.name,
                current = tostring(current),
                currentColor = currentColor,
                timeToMax = FormatTimeToMax(current, maxQuantity),
                sortValue = current,
                estimatedGain = estimatedGain,
            })
        end
    end

    return rows
end

local function BuildDundunRow(characterKey, character)
    local shard = character.shardOfDundun or {}
    local weeklyEarned = shard.weeklyEarned or 0
    local weeklyCap = shard.weeklyCap or DEFAULT_SHARD_WEEKLY_CAP
    local heldQuantity = shard.quantity or 0
    local totalCap = shard.totalCap or DEFAULT_SHARD_TOTAL_CAP

    if weeklyEarned >= weeklyCap and heldQuantity == 0 then
        return nil
    end

    local weeklyColor = nil
    local heldColor = nil
    if weeklyEarned >= weeklyCap then
        weeklyColor = { r = 1, g = 0, b = 0 }
    end
    if heldQuantity >= totalCap then
        heldColor = { r = 0, g = 1, b = 0 }
    end

    return {
        character = characterKey,
        characterColor = GetClassTextColor(character),
        rowID = characterKey,
        weekly = string.format("%d/%d", weeklyEarned, weeklyCap),
        weeklyColor = weeklyColor,
        held = string.format("%d/%d", heldQuantity, totalCap),
        heldColor = heldColor,
        updated = FormatUpdatedTime(character),
    }
end

local function BuildFusedRow(characterKey, character)
    local fusedVitality = character.fusedVitality or 0
    return {
        character = characterKey,
        characterColor = GetClassTextColor(character),
        rowID = characterKey,
        fusedVitality = tostring(fusedVitality),
        sortValue = fusedVitality,
        updated = FormatUpdatedTime(character),
    }
end

local function ShowStandardTooltip(row, characterKey, character, rowData)
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetText(characterKey)
    for key, value in pairs(rowData) do
        if key ~= "character"
            and key ~= "rowID"
            and key ~= "sortValue"
            and key:sub(1, 1) ~= "_"
            and not key:match("Color$")
            and not key:match("Icon$")
        then
            GameTooltip:AddLine(key .. ": " .. tostring(value), 0.8, 0.8, 0.8, true)
        end
    end
    GameTooltip:AddLine("Right-click: Hide this row with confirmation", 0.55, 0.8, 1)
    GameTooltip:Show()
end

local function ShowConcentrationTooltip(row, characterKey, character, rowData)
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetText(characterKey)
    GameTooltip:AddLine("Profession: " .. tostring(rowData.profession or "n/a"), 1, 1, 1)
    GameTooltip:AddLine("Current: " .. tostring(rowData.current or "0"), 0.8, 0.8, 0.8)
    GameTooltip:AddLine("Time to max: " .. tostring(rowData.timeToMax or "n/a"), 0.8, 0.8, 0.8)
    if (rowData.estimatedGain or 0) > 0 then
        GameTooltip:AddLine("Estimated: +" .. tostring(rowData.estimatedGain) .. " since the last snapshot", 1, 0.82, 0.3)
    end
    GameTooltip:AddLine("Updated: " .. FormatUpdatedTime(character), 0.55, 0.8, 1)
    GameTooltip:AddLine("Right-click: Hide this row with confirmation", 0.55, 0.8, 1)
    GameTooltip:Show()
end

local function EnsureWindows()
    if windows.concentration then
        return
    end

    windows.concentration = CreateSpreadsheetWindow(
        "Concentration",
        "Account Concentration",
        {
            { key = "character", label = "Crafter", width = 230, maxChars = 27 },
            { key = "current", label = "Current", width = 95, justify = "CENTER", maxChars = 8 },
            { key = "timeToMax", label = "Time to max", width = 95, justify = "CENTER", maxChars = 20 },
        },
        BuildConcentrationRow,
        ShowConcentrationTooltip,
        { "CENTER", UIParent, "CENTER", -260, 100 }
    )

    windows.dundun = CreateSpreadsheetWindow(
        "Dundun",
        "Shard of Dundun",
        {
            { key = "character", label = "Character", width = 150, maxChars = 22 },
            { key = "weekly", label = "Weekly", width = 80, justify = "CENTER", maxChars = 10 },
            { key = "held", label = "Held", width = 80, justify = "CENTER", maxChars = 10 },
            { key = "updated", label = "Updated", width = 70, justify = "CENTER", maxChars = 8 },
        },
        BuildDundunRow,
        ShowStandardTooltip,
        { "CENTER", UIParent, "CENTER", 260, 100 }
    )

    windows.fused = CreateSpreadsheetWindow(
        "FusedVitality",
        "Fused Vitality",
        {
            { key = "character", label = "Character", width = 150, maxChars = 22 },
            { key = "fusedVitality", label = "Fused Vitality", width = 105, justify = "CENTER", maxChars = 12 },
            { key = "updated", label = "Updated", width = 70, justify = "CENTER", maxChars = 8 },
        },
        BuildFusedRow,
        ShowStandardTooltip,
        { "CENTER", UIParent, "CENTER", 260, -190 }
    )
end

local function RefreshVisibleWindows()
    for _, frame in pairs(windows) do
        if frame and frame:IsShown() then
            frame:Refresh()
        end
    end
end

local function OpenWindow(kind)
    if Addon.IsRuntimeEnabled and not Addon.IsRuntimeEnabled() then return end
    SaveCurrentCharacter()
    EnsureWindows()

    local frame = windows[kind]
    if not frame then
        return
    end

    frame:Refresh()
    frame:Show()
end

local function OpenConcentrationWindow()
    if Addon.IsRuntimeEnabled and not Addon.IsRuntimeEnabled() then return end
    OpenWindow("concentration")
end

local function CloseConcentrationWindow()
    if windows.concentration then
        windows.concentration:Hide()
    end
end

local function OpenDundunAndFusedWindows()
    if Addon.IsRuntimeEnabled and not Addon.IsRuntimeEnabled() then return end
    OpenWindow("dundun")
    OpenWindow("fused")
end

local function CloseDundunAndFusedWindows()
    if windows.dundun then
        windows.dundun:Hide()
    end
    if windows.fused then
        windows.fused:Hide()
    end
end

local function ToggleDundunAndFusedWindows()
    local dundunShown = windows.dundun and windows.dundun:IsShown()
    local fusedShown = windows.fused and windows.fused:IsShown()

    if dundunShown or fusedShown then
        CloseDundunAndFusedWindows()
    else
        OpenDundunAndFusedWindows()
    end
end

local function OpenAllWindows()
    if Addon.IsRuntimeEnabled and not Addon.IsRuntimeEnabled() then return end
    OpenWindow("concentration")
    OpenWindow("dundun")
    OpenWindow("fused")
end

local function IsLauncherEditModeActive()
    return EditModeManagerFrame and EditModeManagerFrame:IsShown()
end

local function GetLauncherLayoutKey()
    if C_EditMode and C_EditMode.GetLayouts then
        local ok, info = pcall(C_EditMode.GetLayouts)
        local layout = ok and info and info.layouts and info.layouts[info.activeLayout]
        if layout then
            -- Names survive layout deletion/reordering; character layouts need
            -- a character namespace because their names can overlap.
            local scope = tostring(layout.layoutType)
            if Enum and Enum.EditModeLayoutType and layout.layoutType == Enum.EditModeLayoutType.Character then
                scope = scope .. ":" .. GetCharacterKey()
            end
            return scope .. ":" .. tostring(layout.layoutName)
        elseif ok and info and info.activeLayout then
            return "layout:" .. tostring(info.activeLayout)
        end
    end
    return "default"
end

local function SaveLauncherButtonPosition(layoutKey)
    if not launcherButton then
        return
    end

    local point, _, relativePoint, x, y = launcherButton:GetPoint(1)
    local db = GetModuleDB()
    db.launcherButton.positions = db.launcherButton.positions or {}
    db.launcherButton.positions[layoutKey or GetLauncherLayoutKey()] = {
        point = point,
        relativePoint = relativePoint,
        x = x,
        y = y,
    }
end

local function ApplyLauncherButtonPosition()
    if not launcherButton then
        return
    end

    local db = GetModuleDB()
    local positions = db.launcherButton.positions
    -- Keep the old shared position as the starting point for unsaved layouts.
    local position = (positions and positions[GetLauncherLayoutKey()]) or db.launcherButton.position
    launcherButton:ClearAllPoints()
    if position then
        launcherButton:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
    else
        launcherButton:SetPoint("CENTER", UIParent, "CENTER", 340, 0)
    end
end

local function FinishLauncherButtonDrag()
    if not launcherButton or not launcherButton.dragLayoutKey then
        return
    end
    launcherButton:StopMovingOrSizing()
    launcherButton:SetUserPlaced(false)
    SaveLauncherButtonPosition(launcherButton.dragLayoutKey)
    launcherButton.dragLayoutKey = nil
end

local function UpdateLauncherButtonEditMode()
    if not launcherButton then
        return
    end

    if IsLauncherEditModeActive() then
        launcherButton:SetAlpha(1)
        launcherButton.editBorder:Show()
    else
        launcherButton:SetAlpha(1)
        launcherButton.editBorder:Hide()
    end
end

local function CreateLauncherButton()
    local db = GetModuleDB()
    if (Addon.IsRuntimeEnabled and not Addon.IsRuntimeEnabled()) or db.launcherButton.hidden or (not IsResting() and not IsLauncherEditModeActive()) then
        if launcherButton then
            launcherButton:Hide()
        end
        return
    end

    if launcherButton then
        launcherButton:Show()
        if not launcherButton.dragLayoutKey then
            ApplyLauncherButtonPosition()
        end
        UpdateLauncherButtonEditMode()
        return
    end

    launcherButton = CreateFrame("Button", "WhatevrProfsLauncherButton", UIParent)
    launcherButton:SetSize(42, 42)
    launcherButton:SetFrameStrata("MEDIUM")
    launcherButton:SetFrameLevel(80)
    launcherButton:SetMovable(true)
    launcherButton:SetClampedToScreen(true)
    launcherButton:SetUserPlaced(false)
    launcherButton:EnableMouse(true)
    launcherButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    launcherButton:RegisterForDrag("LeftButton")
    launcherButton:SetHighlightAtlas("UI-HUD-ActionBar-IconFrame-Mouseover")

    launcherButton.icon = launcherButton:CreateTexture(nil, "ARTWORK")
    launcherButton.icon:SetTexture("Interface\\Icons\\Inv_misc_gem_bloodgem_01")
    launcherButton.icon:SetAlpha(1)
    launcherButton.icon:SetVertexColor(1, 1, 1, 1)
    launcherButton.icon:SetAllPoints(launcherButton)
    launcherButton.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    -- Match modern action buttons: fill the icon, then clip its rounded corners.
    launcherButton.iconMask = launcherButton:CreateMaskTexture()
    launcherButton.iconMask:SetAtlas("UI-HUD-ActionBar-IconFrame-Mask")
    launcherButton.iconMask:SetAlpha(1)
    -- The atlas includes transparent padding; fitting it to the button shrinks
    -- the visible icon. Preserve its native size relative to a 45-pixel button.
    local maskInfo = C_Texture.GetAtlasInfo("UI-HUD-ActionBar-IconFrame-Mask")
    launcherButton.iconMask:SetSize(maskInfo.width * 42 / 45, maskInfo.height * 42 / 45)
    launcherButton.iconMask:SetPoint("CENTER", launcherButton.icon, "CENTER", 0, 0)
    launcherButton.icon:AddMaskTexture(launcherButton.iconMask)


    launcherButton.normalTexture = launcherButton:CreateTexture(nil, "OVERLAY", nil, 1)
    launcherButton.normalTexture:SetAtlas("UI-HUD-ActionBar-IconFrame")
    launcherButton.normalTexture:SetPoint("TOPLEFT", launcherButton, "TOPLEFT", 0, 0)
    -- Blizzard's frame is 46 by 45 around a 45-pixel button.
    launcherButton.normalTexture:SetSize(42 * 46 / 45, 42)
    launcherButton.normalTexture:SetVertexColor(0.38, 0.42, 0.5)

    launcherButton.editBorder = launcherButton:CreateTexture(nil, "OVERLAY")
    launcherButton.editBorder:SetAtlas("UI-HUD-ActionBar-IconFrame-Border")
    launcherButton.editBorder:SetBlendMode("ADD")
    launcherButton.editBorder:SetPoint("TOPLEFT", launcherButton, "TOPLEFT", 0, 0)
    launcherButton.editBorder:SetPoint("BOTTOMRIGHT", launcherButton, "BOTTOMRIGHT", 0, 0)
    launcherButton.editBorder:SetVertexColor(1, 0.15, 0.15)
    launcherButton.editBorder:Hide()

    launcherButton:SetScript("OnClick", function(_, button)
        if EditModeManagerFrame and EditModeManagerFrame:IsShown() then
            return
        end

        if button == "RightButton" then
            if Addon.OpenAuctionMailSettings then
                Addon.OpenAuctionMailSettings()
            end
        else
            ToggleDundunAndFusedWindows()
        end
    end)

    launcherButton:SetScript("OnDragStart", function(self)
        if IsLauncherEditModeActive() and not InCombatLockdown() then
            self.dragLayoutKey = GetLauncherLayoutKey()
            self:StartMoving()
        end
    end)

    launcherButton:SetScript("OnDragStop", FinishLauncherButtonDrag)
    launcherButton:SetScript("OnHide", FinishLauncherButtonDrag)

    launcherButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("WhatevrProfs")
        GameTooltip:AddLine("Left-click: Toggle Dundun and Fused Vitality", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Right-click: Open Auction Mail settings", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Game Edit Mode: drag to move (saved per layout)", 0.55, 0.8, 1)
        if EditModeManagerFrame and EditModeManagerFrame:IsShown() then
            GameTooltip:AddLine("Edit Mode active", 1, 0.25, 0.25)
        end
        GameTooltip:Show()
    end)

    launcherButton:SetScript("OnLeave", GameTooltip_Hide)
    ApplyLauncherButtonPosition()
    UpdateLauncherButtonEditMode()
    launcherButton:Show()
end

local function HideLauncherButton()
    local db = GetModuleDB()
    db.launcherButton.hidden = true
    if launcherButton then
        launcherButton:Hide()
    end
end

local function ShowLauncherButton()
    local db = GetModuleDB()
    db.launcherButton.hidden = false
    CreateLauncherButton()
end

local function HookGameEditMode()
    if editModeHooked or not EditModeManagerFrame or not EditModeManagerFrame.HookScript then
        return
    end

    EditModeManagerFrame:HookScript("OnShow", CreateLauncherButton)
    EditModeManagerFrame:HookScript("OnHide", function()
        FinishLauncherButtonDrag()
        CreateLauncherButton()
    end)
    editModeHooked = true
    CreateLauncherButton()
end

local function HookProfessionWindow(frameName)
    if professionWindowHooks[frameName] then
        return
    end

    local targetFrame = _G[frameName]
    if not targetFrame or not targetFrame.HookScript then
        return
    end

    targetFrame:HookScript("OnShow", OpenConcentrationWindow)
    targetFrame:HookScript("OnHide", CloseConcentrationWindow)
    professionWindowHooks[frameName] = true
end

local function HookProfessionWindows()
    HookProfessionWindow("ProfessionsFrame")
end

local function ToggleAllWindows()
    if Addon.IsRuntimeEnabled and not Addon.IsRuntimeEnabled() then return end
    SaveCurrentCharacter()
    EnsureWindows()

    local anyShown = false
    for _, frame in pairs(windows) do
        if frame:IsShown() then
            anyShown = true
            break
        end
    end

    for _, frame in pairs(windows) do
        frame:Refresh()
        if anyShown then
            frame:Hide()
        else
            frame:Show()
        end
    end
end

-----------------------------------------------------------------------
-- Settings API
-----------------------------------------------------------------------

function Addon.IsProfessionLauncherEnabled()
    return not GetModuleDB().launcherButton.hidden
end

function Addon.SetProfessionLauncherEnabled(enabled)
    if enabled then
        ShowLauncherButton()
    else
        HideLauncherButton()
    end
end

function Addon.OpenProfessionWindow(kind)
    if kind == "all" then
        OpenAllWindows()
    elseif kind == "concentration" or kind == "dundun" or kind == "fused" then
        OpenWindow(kind)
    end
end

function Addon.RestoreHiddenProfessionRows()
    ClearHiddenRows()
    RefreshVisibleWindows()
    Print("Hidden tracker rows restored.")
end

function Addon.ClearProfessionSnapshots()
    local db = GetModuleDB()
    db.characters = {}
    RefreshVisibleWindows()
    Print("Profession tracker snapshots cleared.")
end

function Addon.HandleProfessionCommand(message)
    local command = message and message:match("^%s*(.-)%s*$") or ""
    local lower = command:lower()

    if lower == "open" then
        ToggleAllWindows()
    elseif lower == "concentration" then
        OpenWindow("concentration")
    elseif lower == "dundun" then
        OpenWindow("dundun")
    elseif lower == "fused" then
        OpenWindow("fused")
    elseif lower == "launcher hide" then
        HideLauncherButton()
        Print("Floating button hidden.")
    elseif lower == "launcher show" then
        ShowLauncherButton()
        Print("Floating button enabled while resting.")
    elseif lower == "scan" then
        SaveCurrentCharacter()
        RefreshVisibleWindows()
        Print("Current character snapshot saved.")
    elseif lower == "reset" then
        Addon.ClearProfessionSnapshots()
    elseif lower == "unhide" then
        ClearHiddenRows()
        RefreshVisibleWindows()
        Print("Hidden tracker rows restored.")
    else
        return false
    end
    return true
end

local frame = CreateFrame("Frame")

local function SafeRegisterEvent(eventName)
    pcall(frame.RegisterEvent, frame, eventName)
end

SafeRegisterEvent("ADDON_LOADED")
SafeRegisterEvent("PLAYER_LOGIN")
SafeRegisterEvent("PLAYER_ENTERING_WORLD")
SafeRegisterEvent("PLAYER_LOGOUT")
SafeRegisterEvent("BAG_UPDATE_DELAYED")
SafeRegisterEvent("CURRENCY_DISPLAY_UPDATE")
SafeRegisterEvent("SKILL_LINES_CHANGED")
SafeRegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
SafeRegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
SafeRegisterEvent("PLAYER_UPDATE_RESTING")

local initialRefreshPending = false
local function QueueInitialRefresh()
    if initialRefreshPending then return end
    initialRefreshPending = true
    C_Timer.After(2, function()
        initialRefreshPending = false
        SaveCurrentCharacter()
        HookProfessionWindows()
        CreateLauncherButton()
        HookGameEditMode()
        RefreshVisibleWindows()
    end)
end

frame:SetScript("OnEvent", function(_, event, addon)
    if event == "ADDON_LOADED" and addon ~= ADDON_NAME then
        if addon == "Blizzard_Professions" then
            C_Timer.After(0, HookProfessionWindows)
        elseif addon == "Blizzard_EditMode" then
            C_Timer.After(0, HookGameEditMode)
        end
        return
    end

    if event == "ADDON_LOADED" or event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        QueueInitialRefresh()
    elseif event == "EDIT_MODE_LAYOUTS_UPDATED" or event == "PLAYER_SPECIALIZATION_CHANGED" then
        if event == "PLAYER_SPECIALIZATION_CHANGED" and addon ~= "player" then return end
        FinishLauncherButtonDrag()
        -- Refresh after Blizzard has applied the selected layout.
        C_Timer.After(0, function()
            HookGameEditMode()
            CreateLauncherButton()
        end)
    elseif event == "PLAYER_UPDATE_RESTING" then
        CreateLauncherButton()
    else
        SaveCurrentCharacter()
        RefreshVisibleWindows()
    end
end)

if Addon.RegisterProfessionLifecycle then
    local events={"ADDON_LOADED","PLAYER_LOGIN","PLAYER_ENTERING_WORLD","PLAYER_LOGOUT","BAG_UPDATE_DELAYED","CURRENCY_DISPLAY_UPDATE","SKILL_LINES_CHANGED","EDIT_MODE_LAYOUTS_UPDATED","PLAYER_SPECIALIZATION_CHANGED","PLAYER_UPDATE_RESTING"}
    Addon.RegisterProfessionLifecycle(function()
        for _,event in ipairs(events) do SafeRegisterEvent(event) end
        initialRefreshPending=false
        QueueInitialRefresh()
    end,function()
        frame:UnregisterAllEvents()
        initialRefreshPending=false
        FinishLauncherButtonDrag()
        if launcherButton then launcherButton:Hide() end
        for _,window in pairs(windows) do window:StopMovingOrSizing();window:Hide() end
    end)
end

-- END FEATURE: WhatevrProfs_ProfessionTracker.lua
  end
  InitializeFeature(addonName,Profs,core)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrProfs_MoxieVendor.lua
local ADDON_NAME, Addon = ...

local APPROVED_NPCS = {
    [241451] = true,
    [241453] = true,
    [243346] = true,
    [243350] = true,
    [243353] = true,
    [243359] = true,
    [243531] = true,
    [243555] = true,
    [256009] = true,
}

local PROFESSION_BAGS = {
    [164] = { name = "Blacksmithing", currencyID = 3257, itemID = 260536 },
    [165] = { name = "Leatherworking", currencyID = 3263, itemID = 260542 },
    [171] = { name = "Alchemy", currencyID = 3256, itemID = 260534 },
    [197] = { name = "Tailoring", currencyID = 3266, itemID = 260545 },
    [202] = { name = "Engineering", currencyID = 3259, itemID = 260538 },
    [333] = { name = "Enchanting", currencyID = 3258, itemID = 260537 },
    [755] = { name = "Jewelcrafting", currencyID = 3262, itemID = 260541 },
    [773] = { name = "Inscription", currencyID = 3261, itemID = 260540 },
}

local merchantSession = 0
local attemptedItems = {}
local retryCount = 0
local MAX_RETRIES = 5

local function Print(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cff00ff7f[WhatevrProfs]|r " .. message)
end

local function IsEnabled()
    return WhatevrProfsDB.moxieAutoBuyEnabled ~= false
end

local function GetNPCID()
    local guid = UnitGUID("npc")
    if not guid then return nil end
    if type(issecretvalue) == "function" and issecretvalue(guid) then
        return nil
    end
    local npcID = select(6, strsplit("-", guid))
    return tonumber(npcID)
end

local function GetCharacterBagRules()
    local rules = {}
    local profession1, profession2 = GetProfessions()

    for _, professionIndex in pairs({ profession1, profession2 }) do
        if professionIndex then
            local skillLineID = select(7, GetProfessionInfo(professionIndex))
            local rule = PROFESSION_BAGS[skillLineID]
            if rule then
                rules[rule.itemID] = rule
            end
        end
    end

    return rules
end

local function GetMerchantCost(index, expectedCurrencyID)
    local costCount = GetMerchantItemCostInfo(index) or 0
    if costCount ~= 1 then return nil end

    local _, amount, link, currencyName = GetMerchantItemCostItem(index, 1)
    amount = tonumber(amount)
    if not amount or amount <= 0 then return nil end

    local currencyID = link and tonumber(link:match("currency:(%d+)")) or nil
    if not currencyID and currencyName then
        local expectedInfo = C_CurrencyInfo.GetCurrencyInfo(expectedCurrencyID)
        if expectedInfo and expectedInfo.name == currencyName then
            currencyID = expectedCurrencyID
        end
    end

    if currencyID ~= expectedCurrencyID then return nil end
    return amount
end

local function FindMerchantOffer(itemID)
    for index = 1, (GetMerchantNumItems() or 0) do
        if GetMerchantItemID(index) == itemID then
            return index, C_MerchantFrame.GetItemInfo(index)
        end
    end
end

local function BuyMaximum(index, rule, info, currencyCost)
    if attemptedItems[rule.itemID] then return end
    attemptedItems[rule.itemID] = true

    if not info or info.isPurchasable == false then return end

    local currencyInfo = C_CurrencyInfo.GetCurrencyInfo(rule.currencyID)
    local currencyQuantity = currencyInfo and tonumber(currencyInfo.quantity) or nil
    if not currencyQuantity then
        Print(rule.name .. " material bag skipped: Moxie information is unavailable.")
        return
    end

    local purchases = math.floor(currencyQuantity / currencyCost)
    if purchases < 1 then return end

    local stackCount = math.max(1, tonumber(info.stackCount) or 1)
    local quantity = purchases * stackCount
    local available = tonumber(info.numAvailable)
    if available and available >= 0 then
        quantity = math.min(quantity, available)
    end

    local maximumStack = GetMerchantItemMaxStack and GetMerchantItemMaxStack(index)
    if maximumStack and maximumStack > 0 then
        quantity = math.min(quantity, maximumStack)
    end

    if quantity < 1 then return end

    BuyMerchantItem(index, quantity)
    Print(string.format(
        "Buying %d %s material bag%s with available Moxie.",
        math.ceil(quantity / stackCount),
        rule.name,
        quantity == stackCount and "" or "s"
    ))
end

local function ProcessMerchant(session)
    if Addon.IsRuntimeEnabled and not Addon.IsRuntimeEnabled() then return end
    if session ~= merchantSession or not IsEnabled() then return end

    local npcID = GetNPCID()
    if not npcID or not APPROVED_NPCS[npcID] then return end

    local rules = GetCharacterBagRules()
    if not next(rules) then return end

    local waitingForData = false
    for _, rule in pairs(rules) do
        if not attemptedItems[rule.itemID] then
            local index, info = FindMerchantOffer(rule.itemID)
            if index then
                if not info or not info.name then
                    waitingForData = true
                else
                    local currencyCost = GetMerchantCost(index, rule.currencyID)
                    if currencyCost then
                        BuyMaximum(index, rule, info, currencyCost)
                    else
                        attemptedItems[rule.itemID] = true
                        Print(rule.name .. " material bag skipped: merchant cost did not match its Moxie currency.")
                    end
                end
            else
                waitingForData = true
            end
        end
    end

    if waitingForData and retryCount < MAX_RETRIES then
        retryCount = retryCount + 1
        C_Timer.After(0.1, function()
            ProcessMerchant(session)
        end)
    end
end

function Addon.IsMoxieAutoBuyEnabled()
    return IsEnabled()
end

function Addon.SetMoxieAutoBuyEnabled(enabled)
    WhatevrProfsDB.moxieAutoBuyEnabled = enabled == true
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("MERCHANT_SHOW")
frame:RegisterEvent("MERCHANT_UPDATE")
frame:RegisterEvent("MERCHANT_CLOSED")

frame:SetScript("OnEvent", function(_, event, addon)
    if event == "ADDON_LOADED" then
        if addon == ADDON_NAME and WhatevrProfsDB.moxieAutoBuyEnabled == nil then
            WhatevrProfsDB.moxieAutoBuyEnabled = true
        end
    elseif event == "MERCHANT_SHOW" then
        merchantSession = merchantSession + 1
        attemptedItems = {}
        retryCount = 0
        local session = merchantSession
        C_Timer.After(0, function()
            ProcessMerchant(session)
        end)
    elseif event == "MERCHANT_UPDATE" then
        local session = merchantSession
        C_Timer.After(0, function()
            ProcessMerchant(session)
        end)
    elseif event == "MERCHANT_CLOSED" then
        merchantSession = merchantSession + 1
        attemptedItems = {}
        retryCount = 0
    end
end)

if Addon.RegisterProfessionLifecycle then
    Addon.RegisterProfessionLifecycle(function()
        for _,event in ipairs({"ADDON_LOADED","MERCHANT_SHOW","MERCHANT_UPDATE","MERCHANT_CLOSED"}) do frame:RegisterEvent(event) end
        frame:GetScript("OnEvent")(frame,"ADDON_LOADED",ADDON_NAME)
    end,function()
        frame:UnregisterAllEvents();merchantSession=merchantSession+1;attemptedItems={};retryCount=0
    end)
end

-- END FEATURE: WhatevrProfs_MoxieVendor.lua
  end
  InitializeFeature(addonName,Profs,core)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrProfs_ReagentTracker.lua
-- Reagent window migrated from the personal TestFlight standalone tracker.
-- WhatevrProfs owns the UI and saved preferences; TestFlight supplies tracked
-- recipe/order allocations. No Blizzard objective-tracker frames are modified.
local ADDON_NAME,Profs=...
local Addon,GUI,Reagents,Util
local Self={rows={},missingNames={}}
Profs.ReagentTracker=Self
WhatevrProfsReagentTracker=Self

local function Settings()
    WhatevrProfsDB=WhatevrProfsDB or {}
    local root=WhatevrProfsDB.reagentTracker
    if type(root)~="table" then root={};WhatevrProfsDB.reagentTracker=root end
    local legacy=Addon and Addon.DB
    if root.enabled==nil and legacy then root.enabled=legacy.Account.reagents~=false end
    root.characters=type(root.characters)=="table" and root.characters or {}
    local key=UnitGUID and UnitGUID("player")
    if type(key)~="string" then
        key=(UnitName and UnitName("player") or "Player").."-"..(GetRealmName and GetRealmName() or "Realm")
    end
    local character=root.characters[key]
    if type(character)~="table" then character={};root.characters[key]=character end
    if not character.legacyImported and legacy then
        local old=legacy.Char or {}
        if character.trackerCollapsed==nil then character.trackerCollapsed=old.trackerCollapsed==true end
        if character.trackerPosition==nil and type(old.trackerPosition)=="table" then
            character.trackerPosition={x=old.trackerPosition.x,y=old.trackerPosition.y}
        end
        character.legacyImported=true
    end
    return root,character
end
local function Character() local _,character=Settings();return character end
function Self:IsEnabled() local db=Settings();return (not Profs.IsRuntimeEnabled or Profs.IsRuntimeEnabled()) and db.enabled~=false end
function Self:SetEnabled(value)
    local db=Settings();db.enabled=value==true
    self:Refresh()
end
function Self:Toggle()
    if Profs.IsRuntimeEnabled and not Profs.IsRuntimeEnabled() then
        DEFAULT_CHAT_FRAME:AddMessage("Enable WhatevrOCD's Professions module to use the reagent tracker.")
        return
    end
    self:SetEnabled(not self:IsEnabled())
end
Profs.IsReagentTrackerEnabled=function() return Self:IsEnabled() end
Profs.SetReagentTrackerEnabled=function(value) Self:SetEnabled(value) end
Profs.ToggleReagentTracker=function() Self:Toggle() end

local function Restricted()
    return (Profs.IsRuntimeEnabled and not Profs.IsRuntimeEnabled()) or Addon.instanceSuspended or InCombatLockdown() or UnitAffectingCombat("player") or Util:IsRestricted()
end

local function CanSearch()
    return not Restricted() and AuctionHouseFrame and AuctionHouseFrame:IsShown()
        and Auctionator and Auctionator.API and Auctionator.API.v1
        and type(Auctionator.API.v1.MultiSearchAdvanced) == "function"
        and not (TSM_API and TSM_API.IsUIVisible("AUCTION"))
end

function Self:Search(itemID, quantity)
    if not CanSearch() then return end
    local needed={}
    if itemID then needed[itemID]=quantity else
        local _,missing=Reagents:GetTrackedBySource()
        needed=missing or {}
    end
    local ids={}
    for id,amount in pairs(needed) do if type(amount)=="number" and (amount>0 or itemID and amount==0) then ids[#ids+1]=id end end
    table.sort(ids)
    local terms={}
    for _,id in ipairs(ids) do
        local name=C_Item.GetItemInfo(id)
        if not name then C_Item.RequestLoadItemDataByID(id);return end
        terms[#terms+1]={searchString=name,quantity=needed[id],isExact=true,
            tier=C_TradeSkillUI.GetItemReagentQualityByItemInfo(id)}
    end
    if #terms>0 then Auctionator.API.v1.MultiSearchAdvanced("WhatevrProfs",terms) end
end

function Self:HookWindows()
    self.windowHooks = self.windowHooks or {}
    for _, name in ipairs({ "AuctionHouseFrame", "ProfessionsFrame", "ProfessionsCustomerOrdersFrame" }) do
        local window = _G[name]
        if window and not self.windowHooks[window] then
            self.windowHooks[window] = true
            window:HookScript("OnShow", function() self:QueueRefresh() end)
            window:HookScript("OnHide", function() self:QueueRefresh() end)
        end
    end
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local results = page and page.CraftingOutputLog
    if results and not self.windowHooks[results] then
        self.windowHooks[results] = true
        results:HookScript("OnShow", function() self:QueueRefresh() end)
        results:HookScript("OnHide", function() self:QueueRefresh() end)
        results:HookScript("OnSizeChanged", function() self:QueueRefresh() end)
    end
end

function Self:UpdateWidth()
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local results = page and page.CraftingOutputLog
    -- Before the first craft the native log is only 76 units wide; panelWidth
    -- is its intended width. Once resized, include its scrollbar allowance.
    local width = results and math.max(results.panelWidth or 220, results:GetWidth()) or 220
    if results then width = width * results:GetEffectiveScale() / self.frame:GetEffectiveScale() end
    self.frame:SetWidth(width)
    self.rowWidth = width - 40
    self.content:SetWidth(self.rowWidth)
end

function Self:UpdateAnchor()
    local anchor
    for _, name in ipairs({ "AuctionHouseFrame", "ProfessionsFrame", "ProfessionsCustomerOrdersFrame" }) do
        local window = _G[name]
        if window and window:IsShown() then anchor = window; break end
    end
    if self.anchorInitialized and self.anchor == anchor then return end
    self.anchorInitialized, self.anchor = true, anchor
    local frame = self.frame
    frame:ClearAllPoints()
    if anchor then
        frame:StopMovingOrSizing()
        if anchor == ProfessionsFrame or anchor == ProfessionsCustomerOrdersFrame then
            -- Fix the bottom edge beside the main window so result-log and
            -- reagent-content height changes cannot move this docking point.
            frame:SetPoint("BOTTOMLEFT", anchor, "BOTTOMRIGHT", 20, 0)
        else
            frame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 20, 0)
        end
        return
    end
    local position = Character().trackerPosition
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
        and math.abs(position.x) < 10000 and math.abs(position.y) < 10000 then
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", position.x, position.y)
    else
        frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -320, -220)
    end
end

function Self:Create()
    -- Same base frame, flat background, and title as Crafting Results, without
    -- its crafting-result data provider or animation lifecycle.
    local frame = CreateFrame("Frame", "WhatevrProfsReagentsPanel", UIParent, "DefaultPanelFlatTemplate")
    self.frame = frame
    frame:SetSize(220, 120)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    -- Keep the panel above HUD elements such as the micro menu.
    frame:SetFrameStrata("DIALOG")
    frame:SetTitle("Reagents")
    self:UpdateAnchor()

    local title = CreateFrame("Button", nil, frame)
    title:SetPoint("TOPLEFT", 8, -2)
    title:SetPoint("TOPRIGHT", -55, -4)
    title:SetHeight(26)
    title:RegisterForDrag("LeftButton")
    self.dragHandle = title
    title:SetScript("OnDragStart", function()
        if not self.anchor then frame:StartMoving() end
    end)
    title:SetScript("OnDragStop", function()
        if self.anchor then return end
        frame:StopMovingOrSizing()
        local left, top = frame:GetLeft(), frame:GetTop()
        if left and top then
            local y = top - UIParent:GetTop()
            Character().trackerPosition = { x = left, y = y }
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left, y)
        end
    end)

    local collapse = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
    collapse:SetSize(18, 18)
    collapse:SetPoint("TOPRIGHT", -28, -2)
    collapse:SetScript("OnClick", function()
        Character().trackerCollapsed = not Character().trackerCollapsed
        self:Refresh()
    end)
    self.collapse = collapse
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButtonDefaultAnchors")
    frame.CloseButton = close
    close:SetScript("OnClick", function() self:SetEnabled(false) end)

    local scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", 10, -28)
    scroll:SetPoint("BOTTOMRIGHT", -28, 10)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(240, 1)
    scroll:SetScrollChild(content)
    local scrollBar = CreateFrame("EventFrame", nil, scroll, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 5, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 5, 0)
    ScrollUtil.InitScrollFrameWithScrollBar(scroll, scrollBar)
    self.scroll, self.content = scroll, content
    local search = CreateFrame("Button", nil, frame, "SharedButtonTemplate")
    search:SetSize(150, 22)
    search:SetPoint("BOTTOMLEFT", 10, 8)
    search:SetText("Shop missing reagents")
    search:SetScript("OnClick", function() self:Search() end)
    search:Hide()
    self.searchButton = search
    return frame
end

function Self:QueueRefresh()
    if Profs.IsRuntimeEnabled and not Profs.IsRuntimeEnabled() then return end
    if self.queued then return end
    self.queued = true
    C_Timer.After(0.1, function() self.queued = nil; self:Refresh() end)
end

function Self:Refresh()
    if Profs.IsRuntimeEnabled and not Profs.IsRuntimeEnabled() then
        if self.frame then self.frame:Hide() end
        return
    end
    if not Addon or not Addon.DB then
        if self.frame then self.frame:Hide() end
        return
    end
    self:HookWindows()
    if not self:IsEnabled() or Restricted() then
        if self.frame then self.frame:Hide() end
        return
    end
    -- Test actual recipe/order tracking rather than whether names or materials
    -- are loaded yet. This also applies while the panel is collapsed.
    local recipes = Addon.Recipes
    local tracked = next(recipes:GetTrackedIDs(false) or {}) ~= nil
        or next(recipes:GetTrackedIDs(true) or {}) ~= nil or Addon.Orders:HasTracked()
    if not tracked then
        self.missingNames = {}
        if self.frame then self.frame:Hide() end
        return
    end
    local frame = self.frame or self:Create()
    self:UpdateWidth()
    self:UpdateAnchor()
    frame:Show()
    self.collapse:SetText(Character().trackerCollapsed and "+" or "-")
    if Character().trackerCollapsed then
        self.searchButton:Hide()
        self.scroll:Hide()
        frame.Bg:Hide()
        frame:SetHeight(36)
        return
    end
    self.scroll:Show()
    frame.Bg:Show()
    local required, missing, owned, crafting, provided = Reagents:GetTrackedBySource()
    local canShop = false
    if CanSearch() then
        for _, amount in pairs(missing or {}) do
            if amount > 0 then canShop = true; break end
        end
    end
    if canShop then self.searchButton:Show() else self.searchButton:Hide() end
    self.scroll:ClearAllPoints()
    self.scroll:SetPoint("TOPLEFT", 10, -28)
    self.scroll:SetPoint("BOTTOMRIGHT", -28, canShop and 36 or 10)
    local index, y = 0, 0
    self.missingNames = {}
    local function Line(label, itemID, color, quantity, icon, isHeader)
        index = index + 1
        local row = self.rows[index]
        if not row then
            row = CreateFrame("Button", nil, self.content)
            local highlight = row:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints(row)
            highlight:SetColorTexture(1, 1, 1, 0.12)
            row:SetHighlightTexture(highlight)
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(18, 18)
            row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
            row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.text:SetPoint("TOPLEFT")
            row.text:SetWidth(238)
            row.text:SetJustifyH("LEFT")
            row.text:SetWordWrap(true)
            row.count = row:CreateFontString(nil, "ARTWORK", "Number14FontWhite")
            row.count:SetPoint("RIGHT", row, "RIGHT", -2, 0)
            row.count:SetJustifyH("RIGHT")
            row.count:SetTextColor(0.6, 0.6, 0.6)
            row.divider = row:CreateTexture(nil, "ARTWORK")
            row.divider:SetHeight(1)
            row:EnableMouse(true)
            row:RegisterForClicks("LeftButtonUp")
            row:SetScript("OnClick", function(button)
                if button.itemID then self:Search(button.itemID, button.quantity) end
            end)
            row:SetScript("OnEnter", function(button)
                if not button.itemID or Restricted() then return end
                GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                GameTooltip:SetItemByID(button.itemID)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", GameTooltip_Hide)
            self.rows[index] = row
        end
        row.itemID = itemID
        row:SetWidth(self.rowWidth)
        row.quantity = quantity
        row:EnableMouse(itemID ~= nil)
        row.text:SetFontObject(isHeader and "GameFontNormalLarge" or (itemID and "Number14FontWhite" or "GameFontHighlight"))
        row.text:ClearAllPoints()
        row.count:SetText(itemID and ("x%d"):format(quantity) or "")
        if itemID then
            row.text:SetPoint("LEFT", row, "LEFT", 24, 0)
            row.text:SetWidth(math.max(1, self.rowWidth - 26 - row.count:GetStringWidth() - 8))
            row.count:Show()
        else
            row.text:SetPoint("LEFT", row, "LEFT", 0, 0)
            row.text:SetWidth(self.rowWidth - 2)
            row.count:Hide()
        end
        if itemID then
            row.icon:SetTexture(icon or 134400)
            row.icon:Show()
        else
            row.icon:SetTexture(nil)
            row.icon:Hide()
        end
        row.text:SetText(label)
        row.text:SetTextColor(unpack(color))
        row.divider:Hide()
        if isHeader then
            local textWidth = row.text:GetStringWidth()
            if textWidth <= self.rowWidth - 24 then
                row.divider:ClearAllPoints()
                row.divider:SetPoint("LEFT", row, "LEFT", textWidth + 10, 0)
                row.divider:SetWidth(self.rowWidth - 12 - textWidth)
                row.divider:SetColorTexture(color[1], color[2], color[3], 0.3)
                row.divider:Show()
            end
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        local height = math.max(isHeader and 26 or (itemID and 23 or 18), row.text:GetStringHeight() + 5)
        row:SetHeight(height)
        row:Show()
        y = y + height
    end
    local function Group(title, items, color, limits)
        local ids = {}
        for id, count in pairs(items or {}) do if count > 0 then ids[#ids + 1] = id end end
        table.sort(ids)
        if #ids == 0 then return end
        if index > 0 then y = y + 10 end
        Line(title, nil, color, nil, nil, true)
        for _, id in ipairs(ids) do
            local name, _, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(id)
            icon = icon or C_Item.GetItemIconByID(id)
            if not name or quality == nil or not icon then
                self.missingNames[id] = true
                C_Item.RequestLoadItemDataByID(id)
            end
            local itemColor = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
            local nameColor = itemColor and { itemColor.r, itemColor.g, itemColor.b } or { 0.92, 0.92, 0.92 }
            local label = name or ("Item " .. id)
            local rankIcon = Reagents:GetQualityIcon(id)
            if rankIcon then label = label .. " " .. rankIcon end
            -- Inventory counts include surplus stock. Display only the part
            -- allocated to the tracked crafts, alongside any missing balance.
            local quantity = limits and math.min(items[id], limits[id] or 0) or items[id]
            Line(label, id, nameColor, quantity, icon)
        end
    end
    Group("Missing", missing, { 1, 0.45, 0.35 })
    Group("To craft", crafting, { 1, 0.82, 0.25 })
    Group("From inventory", owned, { 0.35, 0.85, 0.5 }, required)
    Group("Customer provided", provided, { 0.35, 0.75, 1 })
    if index == 0 then Line("No item reagents required for tracked recipes.", nil, { 0.65, 0.65, 0.65 }) end
    for i = index + 1, #self.rows do self.rows[i]:Hide(); self.rows[i].itemID = nil end
    self.content:SetHeight(math.max(1, y))
    frame:SetHeight(math.min(350, math.max(85, y + 40 + (canShop and 26 or 0))))
end

function Self:OnLoaded()
    if Profs.IsRuntimeEnabled and not Profs.IsRuntimeEnabled() then return end
    if self.events then return end
    self:HookWindows()
    local events = CreateFrame("Frame")
    self.events = events
    for _, event in ipairs({ "BAG_UPDATE_DELAYED", "TRACKED_RECIPE_UPDATE", "CURRENCY_DISPLAY_UPDATE",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
        "GET_ITEM_INFO_RECEIVED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "ADDON_LOADED",
        "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE",
        "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" }) do events:RegisterEvent(event) end
    events:SetScript("OnEvent", function(_, event, itemID)
        if event == "PLAYER_REGEN_DISABLED" then
            if self.frame then self.frame:Hide() end
        elseif event ~= "GET_ITEM_INFO_RECEIVED" or self.missingNames[itemID] then
            self:QueueRefresh()
        end
    end)
    Reagents:RegisterCallback(Reagents.Event.TrackedUpdated, self.QueueRefresh, self)
    self:QueueRefresh()
end

local function Attach()
    if (Profs.IsRuntimeEnabled and not Profs.IsRuntimeEnabled()) or Self.backendAttached then return end
    local backend=_G.TestFlight
    if type(backend)~="table" or not backend.Reagents or not backend.GUI or not backend.Util then return end
    Addon,GUI,Reagents,Util=backend,backend.GUI,backend.Reagents,backend.Util
    Self.backendAttached=true
    Addon:RegisterCallback(Addon.Event.Loaded,Self.OnLoaded,Self)
    Addon:RegisterCallback(Addon.Event.InstanceSuspended,Self.Refresh,Self)
    Addon:RegisterCallback(Addon.Event.InstanceResumed,Self.QueueRefresh,Self)
    GUI:RegisterCallback(GUI.Event.Refresh,Self.QueueRefresh,Self)
    if Addon.DB then Self:OnLoaded() end
end
local lifecycle=CreateFrame("Frame")
Self.lifecycle=lifecycle
lifecycle:RegisterEvent("ADDON_LOADED")
lifecycle:RegisterEvent("PLAYER_LOGIN")
lifecycle:SetScript("OnEvent",function(_,event,name)
    if event=="PLAYER_LOGIN" or name==ADDON_NAME or name=="TestFlight" then Attach() end
end)

if Profs.RegisterProfessionLifecycle then
    Profs.RegisterProfessionLifecycle(function()
        lifecycle:RegisterEvent("ADDON_LOADED");lifecycle:RegisterEvent("PLAYER_LOGIN")
        Attach()
        if Addon and Addon.DB then Self:OnLoaded() end
        if Self.events then
            for _,event in ipairs({"BAG_UPDATE_DELAYED","TRACKED_RECIPE_UPDATE","CURRENCY_DISPLAY_UPDATE","PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","GET_ITEM_INFO_RECEIVED","AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","ADDON_LOADED","TRADE_SKILL_SHOW","TRADE_SKILL_CLOSE","PLAYER_INTERACTION_MANAGER_FRAME_SHOW","PLAYER_INTERACTION_MANAGER_FRAME_HIDE"}) do Self.events:RegisterEvent(event) end
        end
        Self:QueueRefresh()
    end,function()
        lifecycle:UnregisterAllEvents()
        if Self.events then Self.events:UnregisterAllEvents() end
        Self.queued=nil
        if Self.frame then Self.frame:Hide() end
    end)
end

-- END FEATURE: WhatevrProfs_ReagentTracker.lua
  end
  InitializeFeature(addonName,Profs,core)
end

do
  local function InitializeFeature(...)
-- BEGIN FEATURE: WhatevrProfs_Settings.lua
local ADDON_NAME, Addon, core = ...

local PANEL_NAME = "Professions"
local ROW_HEIGHT = 38

local panel = CreateFrame("Frame")
panel.name = PANEL_NAME

local function CreateLabel(parent, text, template, x, y)
    local label = parent:CreateFontString(nil, "ARTWORK", template or "GameFontHighlight")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    label:SetText(text)
    return label
end

local function CreateButton(parent, text, width, x, y, onClick)
    local button = CreateFrame("Button", nil, parent, "SharedButtonTemplate")
    button:SetSize(width, 24)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

local function CreateCheckButton(parent, text, x, y, onClick)
    local checkButton = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    checkButton:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    checkButton.Text:SetText(text)
    checkButton:SetScript("OnClick", function(self)
        onClick(self:GetChecked() == true)
    end)
    return checkButton
end

local title = CreateLabel(panel, PANEL_NAME, "GameFontNormalHuge", 16, -16)
local subtitle = CreateLabel(
    panel,
    "Configure usable item buttons and profession tracking. Item buttons and the launcher are visible only while resting.",
    "GameFontHighlightSmall",
    16,
    -48
)
subtitle:SetWidth(690)
subtitle:SetJustifyH("LEFT")

CreateLabel(panel, "Item buttons", "GameFontNormalLarge", 16, -82)

panel.enableItemButtons = CreateCheckButton(panel, "Enable item buttons", 16, -110, function(enabled)
    Addon.SetItemButtonsEnabled(enabled)
end)

panel.hideEmptyItems = CreateCheckButton(panel, "Hide items with a zero bag count", 250, -110, function(enabled)
    Addon.SetHideEmptyItems(enabled)
end)

CreateLabel(panel, "Add an item ID or shift-click an item link:", "GameFontHighlight", 20, -146)

panel.itemInput = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
panel.itemInput:SetSize(330, 24)
panel.itemInput:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -168)
panel.itemInput:SetAutoFocus(false)
panel.itemInput:SetMaxLetters(255)

local function AddInputItem()
    if Addon.AddTrackedItem(panel.itemInput:GetText()) then
        panel.itemInput:SetText("")
    end
    panel.itemInput:ClearFocus()
    panel:RefreshItems()
end

panel.itemInput:SetScript("OnEnterPressed", AddInputItem)
panel.itemInput:SetScript("OnEscapePressed", panel.itemInput.ClearFocus)
panel.addItemButton = CreateButton(panel, "Add item", 90, 360, -167, AddInputItem)

panel.clearItemsButton = CreateButton(panel, "Clear all", 90, 460, -167, function()
    StaticPopup_Show("WHATEVR_PROFS_CLEAR_ITEMS")
end)

local columnHeader = CreateLabel(panel, "Item", "GameFontNormalSmall", 24, -204)
columnHeader:SetWidth(300)
columnHeader:SetJustifyH("LEFT")
local countHeader = CreateLabel(panel, "Bags", "GameFontNormalSmall", 350, -204)
countHeader:SetWidth(45)
countHeader:SetJustifyH("CENTER")
local glowHeader = CreateLabel(panel, "Glow at", "GameFontNormalSmall", 406, -204)
glowHeader:SetWidth(58)
glowHeader:SetJustifyH("CENTER")

panel.itemScroll = CreateFrame("ScrollFrame", nil, panel)
panel.itemScroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -220)
panel.itemScroll:SetSize(650, 205)

panel.itemContent = CreateFrame("Frame", nil, panel.itemScroll)
panel.itemContent:SetSize(620, 1)
panel.itemScroll:SetScrollChild(panel.itemContent)
panel.itemScrollBar = CreateFrame("EventFrame", nil, panel.itemScroll, "MinimalScrollBar")
panel.itemScrollBar:SetPoint("TOPLEFT", panel.itemScroll, "TOPRIGHT", 5, 0)
panel.itemScrollBar:SetPoint("BOTTOMLEFT", panel.itemScroll, "BOTTOMRIGHT", 5, 0)
ScrollUtil.InitScrollFrameWithScrollBar(panel.itemScroll, panel.itemScrollBar)

panel.emptyItems = CreateLabel(panel.itemContent, "No items are currently tracked.", "GameFontDisable", 8, -10)
panel.itemRows = {}

local function CreateItemRow(index)
    local row = CreateFrame("Frame", nil, panel.itemContent, "BackdropTemplate")
    row:SetSize(620, ROW_HEIGHT - 2)
    row:SetPoint("TOPLEFT", panel.itemContent, "TOPLEFT", 0, -((index - 1) * ROW_HEIGHT))
    row:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        tile = true,
        tileSize = 8,
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    row:SetBackdropColor(0.05, 0.05, 0.06, 0.72)
    row:SetBackdropBorderColor(0.20, 0.20, 0.22, 1)
    row:EnableMouse(true)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(28, 28)
    row.icon:SetPoint("LEFT", row, "LEFT", 5, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetWidth(300)
    row.name:SetJustifyH("LEFT")

    row.count = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.count:SetPoint("LEFT", row, "LEFT", 334, 0)
    row.count:SetWidth(45)
    row.count:SetJustifyH("CENTER")

    row.glow = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.glow:SetSize(52, 22)
    row.glow:SetPoint("LEFT", row, "LEFT", 392, 0)
    row.glow:SetAutoFocus(false)
    row.glow:SetNumeric(true)
    row.glow:SetMaxLetters(8)

    row.apply = CreateFrame("Button", nil, row, "SharedButtonTemplate")
    row.apply:SetSize(66, 22)
    row.apply:SetPoint("LEFT", row.glow, "RIGHT", 8, 0)
    row.apply:SetText("Apply")

    row.remove = CreateFrame("Button", nil, row, "SharedButtonTemplate")
    row.remove:SetSize(76, 22)
    row.remove:SetPoint("LEFT", row.apply, "RIGHT", 6, 0)
    row.remove:SetText("Remove")

    panel.itemRows[index] = row
    return row
end

function panel:RefreshItems()
    local items = Addon.GetTrackedItems()
    self.emptyItems:SetShown(#items == 0)

    for index, item in ipairs(items) do
        local row = self.itemRows[index] or CreateItemRow(index)
        row.itemID = item.itemID
        row.icon:SetTexture(item.icon or 134400)
        row.name:SetText(string.format("%s |cff888888(%d)|r", item.itemName or "Unknown item", item.itemID))
        row.count:SetText(item.count or 0)
        row.glow:SetText(item.glowCount ~= nil and tostring(item.glowCount) or "")
        row.glow:SetScript("OnEnterPressed", function(editBox)
            local text = editBox:GetText()
            Addon.SetTrackedItemGlow(row.itemID, text ~= "" and tonumber(text) or nil)
            editBox:ClearFocus()
            panel:RefreshItems()
        end)
        row.glow:SetScript("OnEscapePressed", row.glow.ClearFocus)
        row.apply:SetScript("OnClick", function()
            local text = row.glow:GetText()
            Addon.SetTrackedItemGlow(row.itemID, text ~= "" and tonumber(text) or nil)
            panel:RefreshItems()
        end)
        row.remove:SetScript("OnClick", function()
            Addon.RemoveTrackedItem(row.itemID)
            panel:RefreshItems()
        end)
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink("item:" .. self.itemID)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        row:Show()
    end

    for index = #items + 1, #self.itemRows do
        self.itemRows[index]:Hide()
    end

    self.itemContent:SetHeight(math.max(1, #items * ROW_HEIGHT))
end

CreateLabel(panel, "Profession tracker", "GameFontNormalLarge", 16, -444)

panel.enableLauncher = CreateCheckButton(panel, "Enable the resting-area launcher button", 16, -472, function(enabled)
    Addon.SetProfessionLauncherEnabled(enabled)
end)

panel.enableMoxieAutoBuy = CreateCheckButton(panel, "Auto-buy profession material bags", 350, -472, function(enabled)
    Addon.SetMoxieAutoBuyEnabled(enabled)
end)
panel.enableMoxieAutoBuy:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Profession material bags")
    GameTooltip:AddLine("At an approved profession vendor, automatically spends each learned profession's Moxie on the maximum number of matching material bags.", 1, 1, 1, true)
    GameTooltip:Show()
end)
panel.enableMoxieAutoBuy:SetScript("OnLeave", GameTooltip_Hide)

CreateLabel(panel, "Open tracker:", "GameFontHighlight", 20, -510)
CreateButton(panel, "Concentration", 110, 120, -505, function()
    Addon.OpenProfessionWindow("concentration")
end)
CreateButton(panel, "Dundun", 90, 238, -505, function()
    Addon.OpenProfessionWindow("dundun")
end)
CreateButton(panel, "Fused Vitality", 110, 336, -505, function()
    Addon.OpenProfessionWindow("fused")
end)
CreateButton(panel, "Open all", 90, 454, -505, function()
    Addon.OpenProfessionWindow("all")
end)

CreateButton(panel, "Restore hidden rows", 150, 20, -542, function()
    Addon.RestoreHiddenProfessionRows()
end)
CreateButton(panel, "Clear snapshots", 130, 180, -542, function()
    StaticPopup_Show("WHATEVR_PROFS_CLEAR_SNAPSHOTS")
end)

panel.enableReagentTracker=CreateCheckButton(panel,"Show reagent tracker",350,-542,function(enabled)
    Addon.SetReagentTrackerEnabled(enabled)
end)
panel.enableReagentTracker:SetScript("OnEnter",function(self)
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:SetText("Reagent tracker")
    GameTooltip:AddLine("Shows reagent totals for recipes and orders tracked in TestFlight. Use /profs reagents to show or hide it.",1,1,1,true)
    GameTooltip:Show()
end)
panel.enableReagentTracker:SetScript("OnLeave",GameTooltip_Hide)

local commandHelp = CreateLabel(
    panel,
    "Tip: /whatevrprofs opens this panel. Use /whatevrprofs help to list all commands.",
    "GameFontDisableSmall",
    20,
    -580
)
commandHelp:SetWidth(650)
commandHelp:SetJustifyH("LEFT")

function panel:Refresh()
    self.enableItemButtons:SetChecked(Addon.AreItemButtonsEnabled())
    self.hideEmptyItems:SetChecked(Addon.GetHideEmptyItems())
    self.enableLauncher:SetChecked(Addon.IsProfessionLauncherEnabled())
    self.enableMoxieAutoBuy:SetChecked(Addon.IsMoxieAutoBuyEnabled())
    self.enableReagentTracker:SetChecked(Addon.IsReagentTrackerEnabled())
    self:RefreshItems()
end

panel:SetScript("OnShow", function(self)
    self:Refresh()
end)

StaticPopupDialogs["WHATEVR_PROFS_CLEAR_ITEMS"] = {
    text = "Remove all tracked item buttons?",
    button1 = YES,
    button2 = NO,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
    OnAccept = function()
        Addon.ClearTrackedItems()
        panel:RefreshItems()
    end,
}

StaticPopupDialogs["WHATEVR_PROFS_CLEAR_SNAPSHOTS"] = {
    text = "Clear all saved profession snapshots?",
    button1 = YES,
    button2 = NO,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
    OnAccept = function()
        Addon.ClearProfessionSnapshots()
    end,
}

local Settings=core.SettingsAPI
local category=Settings.RegisterVerticalLayoutSubcategory(core:GetRootCategory(),"Professions")
local header=core.SettingsHelpers:AddHeader(category,"Professions")
header.layoutFullWidth=true
local row=Settings.CreateElementInitializer(nil,{})
function row:GetExtent() return 620 end
function row:IsEnabled() return Addon.IsRuntimeEnabled() end
function row:InitFrame(frame)
    panel:SetParent(frame);panel:ClearAllPoints();panel:SetAllPoints(frame)
    panel:Show();panel:Refresh()
end
core.SettingsPanel:GetLayout(category):AddInitializer(row)
Settings.RegisterAddOnCategory(category)

function Addon.OpenSettings()
    Settings.OpenToCategory(category:GetID())
end

function Addon.OpenAuctionMailSettings()
    if type(_G.WhatevrOCDAuctionMailOpen) == "function" then
        _G.WhatevrOCDAuctionMailOpen()
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ff7f[WhatevrProfs]|r Auction Mail has moved to WhatevrOCD's Inventory Manager. Enable WhatevrOCD to use it.")
    end
end

if hooksecurefunc and type(ChatEdit_InsertLink) == "function" then
    hooksecurefunc("ChatEdit_InsertLink", function(link)
        if panel:IsShown() and panel.itemInput:HasFocus() then
            panel.itemInput:Insert(link)
        end
    end)
end

local refreshFrame = CreateFrame("Frame")
refreshFrame:RegisterEvent("BAG_UPDATE_DELAYED")
refreshFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
refreshFrame:SetScript("OnEvent", function()
    if panel:IsShown() then
        panel:RefreshItems()
    end
end)

Addon.RegisterProfessionLifecycle(function()
    refreshFrame:RegisterEvent("BAG_UPDATE_DELAYED");refreshFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
end,function()
    refreshFrame:UnregisterAllEvents()
    panel:Hide()
end)

-- END FEATURE: WhatevrProfs_Settings.lua
  end
  InitializeFeature(addonName,Profs,core)
end

end

local module={id="professions",name="Professions",defaultEnabled=true,
    description="Profession snapshots, usable item buttons, Moxie purchases, and the TestFlight reagent window."}
local startup=CreateFrame("Frame")
local function Start()
    if active then return end
    -- Old installations must use the bundled bridge before this runtime starts.
    if C_AddOns and C_AddOns.IsAddOnLoaded("WhatevrProfs") and not WhatevrProfsCompatibility then
        error("Install the bundled WhatevrProfs compatibility bridge or disable the standalone addon before enabling Professions.")
    end
    InitializeDatabase()
    active=true;generation=generation+1
    if not initialized then
        LoadComponents()
        initialized=true
    end
    for _,lifecycle in ipairs(lifecycles) do lifecycle.enable() end
end
function module:OnEnable()
    if active then return end
    if InCombatLockdown() then error("Professions cannot be enabled during combat; try again after combat.") end
    if IsLoggedIn and IsLoggedIn() then Start()
    else startup:RegisterEvent("PLAYER_LOGIN") end
end
function module:OnDisable()
    if not active then startup:UnregisterAllEvents();return end
    if InCombatLockdown() then error("Professions cannot be disabled during combat; try again after combat.") end
    startup:UnregisterAllEvents()
    active=false;generation=generation+1
    for index=#lifecycles,1,-1 do lifecycles[index].disable() end
end
startup:SetScript("OnEvent",function()
    startup:UnregisterAllEvents()
    core:RunProtected("professions.startup","Professions startup",function()
        local ok,message=pcall(Start)
        if not ok then
            module:OnDisable();module.runtimeEnabled=false;module.startupFailed=message
            error(message)
        end
    end)
end)
core:RegisterModule(module.id,module)
core:RegisterSlashSubcommand("profs",function(message)
    local arguments=type(message)=="string" and message:match("^%s*%S+%s*(.-)%s*$") or ""
    if active and SlashCmdList.WHATEVRPROFS then SlashCmdList.WHATEVRPROFS(arguments or "") end
end)
