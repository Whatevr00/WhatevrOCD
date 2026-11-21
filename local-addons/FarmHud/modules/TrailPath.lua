-- Record world-space trail pins, reuse their frames, and update configured icon presentation.

local _, ns = ...;
local L = ns.L;

local HBD = LibStub("HereBeDragons-2.0")
local HBDPins = LibStub("HereBeDragons-Pins-2.0")

local EnableMouse, SetShown
local media = "Interface\\AddOns\\FarmHud\\media\\";
local minDistanceBetween = 12;
local trailPathActive,trailPathPool = {},{};
local trailPathTicker,trailPathIcons = nil,{ -- Sprite regions use left, right, top, bottom, texture width, and texture height.

	arrow01 = {file=media.."arrows1.tga",coords_pos={58,122, 64,128,  128,128},desaturated=true},
	arrow02 = {file=media.."arrows1.tga",coords_pos={69,98,  0,29,    128,128},desaturated=true},
	arrow03 = {file=media.."arrows1.tga",coords_pos={39,54,  30,45,   128,128},desaturated=true},
	arrow04 = {file=media.."arrows1.tga",coords_pos={18,33,  107,125, 128,128},desaturated=true},
	arrow05 = {file=media.."arrows1.tga",coords_pos={74,105, 29,59,   128,128},desaturated=false},
	arrow06 = {file=media.."arrows1.tga",coords_pos={34,57,  68,91,   128,128},desaturated=false},

	dot01 = {file=media.."playerDot-white.tga",coords={0.2,0.8,0.2,0.8}},
	dot02 = {file="interface/Challenges/challenges-metalglow",coords={0.2,0.8,0.2,0.8},desaturated=true},

	ring1 = {file="interface/COMMON/portrait-ring-withbg-highlight",coords={0.2,0.8,0.2,0.8},desaturated=true},
	ring2 = {file="interface/Calendar/EventNotificationGlow",desaturated=true,mode="ADD"},

}
local TrailPathIconValues = {
	arrow01 = L["Arrow 1"],
	arrow02 = L["Arrow 2"],
	arrow03 = L["Arrow 3"],
	arrow04 = L["Arrow 4"],
	arrow05 = L["Arrow 5"],
	arrow06 = L["Arrow 6"],
	dot01 = L["Dot 1"],
	dot02 = L["Dot 2"],
	ring1 = L["Ring 1"],
	ring2 = L["Ring 2"],
}

FarmHudTrailPathPinMixin = {}

local function UpdateVisibility(self)
	local HUD = FarmHud:IsShown();
	local shown = HUD or (not HUD and FarmHudDB.trailPathOnMinimap);
	if self:IsShown()~=shown then
		SetShown(self,shown)
	end
end

FarmHudTrailPathPinMixin.Show = UpdateVisibility
FarmHudTrailPathPinMixin.SetShown = UpdateVisibility;
FarmHudTrailPathPinMixin.EnableMouse = function() end;

function FarmHudTrailPathPinMixin:UpdatePin(facing,onCluster,rotateMiniMap)

	-- Rotate trail icons for both HUD display and the configured minimap rotation mode.
	if rotateMiniMap==nil then
		rotateMiniMap = C_CVar.GetCVarBool("rotateMinimap");
	end
	if facing and onCluster then
		if rotateMiniMap then
			self.pin.Facing.Rotate:SetRadians(self.info.f - facing);
		elseif not rotateMiniMap then
			self.pin.Facing.Rotate:SetRadians(self.info.f);
		end
    end

	local pinIcon = (onCluster and FarmHudDB.rotation and FarmHudDB.trailPathIcon) or "dot02"; -- Resolve the saved dot2 option to its available texture fallback.
	if self.info.currentPinIcon ~= pinIcon then
		local icon = trailPathIcons[pinIcon];
		if icon then
			self.pin.icon :SetTexture(icon.file)
			if not icon.coords then
				icon.coords = {0,1,0,1};
			end
			self.pin.icon :SetTexCoord(unpack(icon.coords));
			self.pin.icon :SetDesaturated(icon.desaturated==true)
			self.pin.icon :SetBlendMode(icon.mode or "BLEND");
			self.info.currentPinIcon = pinIcon
		end
	end

	local scale = onCluster and FarmHudDB.trailPathScale or 0.7;
	if self.info.currentPinScale~=scale then
		self.pin :SetScale(scale);
		self.info.currentPinScale = scale;
	end

	if self.info.currentPinColor1~=FarmHudDB.trailPathColor1 then
		self.pin.icon :SetVertexColor(unpack(FarmHudDB.trailPathColor1))
		self.info.currentPinColor1 = FarmHudDB.trailPathColor1;
	end

	-- Disable mouse input once when a pooled pin becomes active.
	if not self.info.mouseDisabled then
		EnableMouse(self,false);
		self.info.mouseDisabled = true;
	end

	UpdateVisibility(self);
end

local function GetMicrotime()
	return ceil(GetTime()*100);
end

local function TrailPath_TickerFunc()

	local x,y,instance = HBD:GetPlayerWorldPosition();

	-- Skip pin updates when HereBeDragons has no usable world position.
	if not (x and y and instance) then
		return
	end

	local registerNew = true;
	local currentTime = GetMicrotime();
	local currentFacing = GetPlayerFacing() or 0;
	local rotateMiniMap = C_CVar.GetCVarBool("rotateMinimap");
	-- Apply the selected HUD icon style to minimap trail pins too.
	local HUD = FarmHud:IsShown();
	local IsOnCluster = HUD or (not HUD and FarmHudDB.trailPathOnMinimap);

	-- Keep the newest pin at its position until the player moves beyond the minimum distance.
	if trailPathActive[1] then
		local _, distance = HBD:GetWorldVector(instance,trailPathActive[1].info.x,trailPathActive[1].info.y,x,y);
		if distance <= minDistanceBetween then
			trailPathActive[1].info.f = currentFacing;
			registerNew = false;
		end
	end

	if registerNew then
		-- Reuse the next pooled pin or allocate one when the pool is empty.
		local entry = trailPathPool[1];
		if entry then
			tremove(trailPathPool,1);
		else
			entry = CreateFrame("Frame",nil,nil,"FarmHudTrailPathPinTemplate");
			entry.info = {};
			entry.pin.Facing:Play();
			entry:EnableMouse(false);
		end

		entry.info.map = instance;
		entry.info.x = x;
		entry.info.y = y;
		entry.info.f = currentFacing;
		entry.info.t = currentTime;
		-- Register this world-space pin with HereBeDragons.
		HBDPins:AddMinimapIconWorld(FarmHud, entry, instance, x, y );
		tinsert(trailPathActive,1,entry);
	end

	-- Return expired pins to the pool and refresh the remaining active pins.
	if #trailPathActive>0 then
		for i=#trailPathActive, 1, -1 do
			local v = trailPathActive[i];
			if i>1 and (i>FarmHudDB.trailPathCount or (v.info.t and currentTime-v.info.t>(FarmHudDB.trailPathTimeout*100))) then
				HBDPins:RemoveMinimapIcon(FarmHud,v);
				wipe(v.info);
				tinsert(trailPathPool,v);
				tremove(trailPathActive,i);
			else
			 	trailPathActive[i]:UpdatePin(currentFacing,IsOnCluster,rotateMiniMap);
			end
		end
	end
end

local function UpdateTrailPath(force)
	if force==nil then
		force = FarmHudDB.trailPathShow;
	end
	if force==true and trailPathTicker==nil then
		trailPathTicker = C_Timer.NewTicker(0.5,TrailPath_TickerFunc);
	elseif force==false and trailPathTicker then
		trailPathTicker:Cancel();
		trailPathTicker = nil;
		if FarmHud.TrailPathPool then
			for i,v in ipairs(FarmHud.TrailPathPool)do
				v:Hide();
			end
		end
	end
end

local module = {};
module.events = {};
module.dbDefaults = {
	trailPathShow = true,
	trailPathOnMinimap = true,
	trailPathCount = 32,
	trailPathTimeout = 60,
	trailPathIcon = "arrow01",
	trailPathColor1 = {1,.2,.2,1,.75},
	trailPathScale = 1,
};

function module.AddOptions()
	return {
		trial = {
			type = "group",
			name = L["TrailPath"],
			childGroups = "tab",
			args = {
				onWorldmap = {
					type = "group", inline = true,
					name = L["TrailPathOnWorldmap"],
					args = {
						trailPathShow = {
							type = "toggle", order = 1,
							name = L["TrailPathShow"],
						},
						trailPathIcon = {
							type = "select", order = 5,
							name = L["TrailPathIcon"], desc = L["TrailPathIconDesc"],
							values = TrailPathIconValues
						},
						trailPathScale = {
							type = "range", order = 6,
							name = L["TrailPathScale"], desc = L["TrailPathScaleDesc"],
							min=0.1, step=0.1, max=1, isPercent = true
						},
					}
				},
				onMinimap = {
					type = "group", inline = true,
					name = L["TrailPathOnMinimap"],
					desc = L["TrailPathOnMinimapDesc"],
					args = {
						trailPathOnMinimap = {
							type = "toggle", order = 2,
							name = SHOW,
						},
						trailPathMinimapIcon = {
							type = "select", order = 5,
							name = L["TrailPathMinimapIcon"], desc = L["TrailPathMinimapIconDesc"],
							values = TrailPathIconValues
						},
						trailPathMinimapScale = {
							type = "range", order = 6,
							name = L["TrailPathMinimapScale"], desc = L["TrailPathMinimapScaleDesc"],
							min=0.1, step=0.1, max=1, isPercent = true
						},
					}
				},
				trailPathCount = {
					type = "range", order = 3,
					name = L["TrailPathCount"], desc = L["TrailPathCountDesc"],
					min = 10, step = 1, max = 64,
				},
				trailPathTimeout = {
					type = "range", order = 4,
					name = L["TrailPathTimeout"], desc = L["TrailPathTimeoutDesc"],
					min = 10, step = 10, max = 600,
				},

				trailPathColor1 = {
					type = "color", order = 7,
					name = COLOR, desc = L["TrailPathColorsDesc"],
					hasAlpha = true,
					hidden = false
				},

			}
		}
	};
end

function module.UpdateOptions(key,value)
	if key=="trailPathShow" then
		UpdateTrailPath(value);
	end
end

function module.events.PLAYER_ENTERING_WORLD()
	local x = HBD:GetPlayerWorldPosition()
	if x==nil then
		UpdateTrailPath(false)
	else
		UpdateTrailPath()
	end
end

function module.events.PLAYER_LOGIN()
	local mt = getmetatable(FarmHud).__index;
	EnableMouse,SetShown = mt.EnableMouse, mt.SetShown;

	-- Convert pixel sprite rectangles into normalized texture coordinates.
	FarmHud.UpdateTrailPath = UpdateTrailPath;

	for key, value in pairs(trailPathIcons)do
		if value.coords_pos then
			if not value.coords then
				value.coords = {0,1,0,1};
			end
			for i, pos in ipairs(value.coords_pos)do
				if i>4 then break; end
				if pos>1 then
					value.coords[i] = pos/value.coords_pos[i<=2 and 5 or 6];
				end
			end
		end
	end
	UpdateTrailPath();
end

ns.modules["TrailPath"] = module;
