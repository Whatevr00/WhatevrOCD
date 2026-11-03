local loadfile=dofile("tests/helpers/AddonSource.lua").LoadFile
local frames = {}
local resting, combat, character = false, false, "Tester"
local layoutInfo = {
    activeLayout = 1,
    layouts = {
        { layoutType = 1, layoutName = "Crafting" },
        { layoutType = 1, layoutName = "Questing" },
        { layoutType = 2, layoutName = "Personal" },
    },
}
local function NewFrame()
    local frame = { scripts = {}, hooks = {}, shown = false }
    function frame:SetScript(name, callback) self.scripts[name] = callback end
    function frame:HookScript(name, callback)
        self.hooks[name] = self.hooks[name] or {}
        table.insert(self.hooks[name], callback)
    end
    function frame:Fire(name)
        if self.scripts[name] then self.scripts[name](self) end
        for _, callback in ipairs(self.hooks[name] or {}) do callback(self) end
    end
    function frame:Show()
        if not self.shown then self.shown = true; self:Fire("OnShow") end
    end
    function frame:Hide()
        if self.shown then self.shown = false; self:Fire("OnHide") end
    end
    function frame:IsShown() return self.shown end
    function frame:SetPoint(...) self.point = {...} end
    function frame:GetPoint() return unpack(self.point) end
    function frame:ClearAllPoints() self.point = nil end
    function frame:StartMoving() self.moving = true end
    function frame:StopMovingOrSizing() self.moving = false end
    function frame:SetUserPlaced(value) self.userPlaced = value end
    function frame:SetAlpha(value) self.alpha = value end
    function frame:SetColorTexture(...) self.color = {...} end
    function frame:CreateTexture() return NewFrame() end
    function frame:CreateMaskTexture() return NewFrame() end
    function frame:AddMaskTexture(mask) self.mask = mask end
    function frame:SetAtlas(atlas) self.atlas = atlas end
    function frame:SetSize(width, height) self.width, self.height = width, height end
    return setmetatable(frame, { __index = function(_, key) if key:match("^%u") then return function() end end end })
end

UIParent = NewFrame()
EditModeManagerFrame = NewFrame()
Enum = { EditModeLayoutType = { Character = 2 } }
C_EditMode = { GetLayouts = function() return layoutInfo end }
C_Timer = { After = function(_, callback) callback() end }
C_Texture = { GetAtlasInfo = function() return { width = 64, height = 64 } end }
IsResting = function() return resting end
InCombatLockdown = function() return combat end
UnitName = function() return character end
GetRealmName = function() return "Realm" end
GameTooltip_Hide = function() end
CreateFrame = function(_, name)
    local frame = NewFrame()
    frames[#frames + 1] = frame
    if name then _G[name] = frame end
    return frame
end
WhatevrProfsDB = { professionTracker = { launcherButton = {
    position = { point = "CENTER", relativePoint = "CENTER", x = 75, y = 90 },
} } }

local function LoadAddon()
    local addon = {}
    assert(loadfile("WhatevrProfs_ProfessionTracker.lua"))("WhatevrProfs", addon)
    return addon, frames[#frames]
end
local addon, events = LoadAddon()
local function LayoutChanged(event)
    events.scripts.OnEvent(events, event or "EDIT_MODE_LAYOUTS_UPDATED", "player")
end
local function CheckPosition(x, y)
    local _, relativeTo, _, actualX, actualY = WhatevrProfsLauncherButton:GetPoint()
    assert(relativeTo == UIParent and actualX == x and actualY == y,
        "Unexpected launcher position")
end
local function DragTo(x, y)
    local button = WhatevrProfsLauncherButton
    button.scripts.OnDragStart(button)
    assert(button.moving, "Edit Mode drag did not start")
    button:SetPoint("CENTER", UIParent, "CENTER", x, y)
    button.scripts.OnDragStop(button)
    assert(not button.moving and button.userPlaced == false)
end

-- Hook Edit Mode before any button exists outside a resting area.
LayoutChanged()
assert(WhatevrProfsLauncherButton == nil)
EditModeManagerFrame:Show()
assert(WhatevrProfsLauncherButton:IsShown(), "Edit Mode must show the launcher outside rest")
assert(WhatevrProfsLauncherButton.icon.mask == WhatevrProfsLauncherButton.iconMask
    and WhatevrProfsLauncherButton.iconMask.atlas == "UI-HUD-ActionBar-IconFrame-Mask",
    "Launcher icon must use the modern action-button corner mask")
assert(WhatevrProfsLauncherButton.icon.alpha == 1 and WhatevrProfsLauncherButton.iconMask.alpha == 1,
    "Icon and corner mask must use full opacity")
local mask = WhatevrProfsLauncherButton.iconMask
assert(math.abs(mask.width - 64 * 42 / 45) < 0.001
    and math.abs(mask.height - 64 * 42 / 45) < 0.001
    and mask.point[1] == "CENTER" and mask.point[2] == WhatevrProfsLauncherButton.icon,
    "Mask must retain the native atlas padding and be centered, not squeezed to the button")
CheckPosition(75, 90)
DragTo(100, 200)

layoutInfo.activeLayout = 2
LayoutChanged()
CheckPosition(75, 90)
DragTo(-100, -200)
layoutInfo.activeLayout = 1
LayoutChanged("PLAYER_SPECIALIZATION_CHANGED")
CheckPosition(100, 200)

-- Layout deletion/reordering must not assign another layout's position.
layoutInfo.layouts[1], layoutInfo.layouts[2] = layoutInfo.layouts[2], layoutInfo.layouts[1]
layoutInfo.activeLayout = 2
LayoutChanged()
CheckPosition(100, 200)

-- Closing Edit Mode during a drag finishes and saves it.
local button = WhatevrProfsLauncherButton
button.scripts.OnDragStart(button)
button:SetPoint("CENTER", UIParent, "CENTER", 111, 222)
EditModeManagerFrame:Hide()
assert(not button.moving and not button:IsShown())
EditModeManagerFrame:Show()
CheckPosition(111, 222)

-- A switch during a drag saves under the layout where dragging started.
button.scripts.OnDragStart(button)
button:SetPoint("CENTER", UIParent, "CENTER", 123, 234)
layoutInfo.activeLayout = 1
LayoutChanged()
CheckPosition(-100, -200)
layoutInfo.activeLayout = 2
LayoutChanged()
CheckPosition(123, 234)

combat = true
button.scripts.OnDragStart(button)
assert(not button.moving, "Combat must prevent dragging")
combat = false

-- Character layouts with the same name have independent positions.
layoutInfo.activeLayout = 3
LayoutChanged()
DragTo(10, 20)
character = "Other"
LayoutChanged()
CheckPosition(75, 90)
DragTo(30, 40)
character = "Tester"
LayoutChanged()
CheckPosition(10, 20)

-- A reload restores the saved position; normal mode remains locked.
resting = true
EditModeManagerFrame:Hide()
assert(button:IsShown())
assert(button.alpha == 1, "Launcher must remain fully opaque outside Edit Mode")
button.scripts.OnDragStart(button)
assert(not button.moving)
EditModeManagerFrame = NewFrame()
addon, events = LoadAddon()
LayoutChanged()
addon.SetProfessionLauncherEnabled(true)
CheckPosition(10, 20)
addon.SetProfessionLauncherEnabled(false)
assert(not WhatevrProfsLauncherButton:IsShown())
addon.SetProfessionLauncherEnabled(true)
assert(WhatevrProfsLauncherButton:IsShown())

-- Missing Edit Mode APIs retain the legacy fallback and still permit movement.
C_EditMode = nil
EditModeManagerFrame:Show()
CheckPosition(75, 90)
DragTo(50, 60)
addon.SetProfessionLauncherEnabled(true)
CheckPosition(50, 60)
print("WhatevrProfs launcher tests passed")
