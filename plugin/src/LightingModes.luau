local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")

local LightingModes = {}

local PROP_KEYS = {
	"Ambient",
	"OutdoorAmbient",
	"Brightness",
	"ColorShift_Bottom",
	"ColorShift_Top",
	"EnvironmentDiffuseScale",
	"EnvironmentSpecularScale",
	"ExposureCompensation",
	"FogColor",
	"FogEnd",
	"FogStart",
	"GeographicLatitude",
	"GlobalShadows",
	"ShadowSoftness",
	"TimeOfDay",
}

local AUTUMN_PROPS = {
	Ambient = Color3.new(0.2746, 0.2746, 0.2746),
	OutdoorAmbient = Color3.new(0.2746, 0.2746, 0.2746),
	Brightness = 3,
	ColorShift_Bottom = Color3.new(0, 0, 0),
	ColorShift_Top = Color3.new(0, 0, 0),
	EnvironmentDiffuseScale = 1,
	EnvironmentSpecularScale = 1,
	ExposureCompensation = 0,
	FogColor = Color3.new(0.753, 0.753, 0.753),
	FogEnd = 100000,
	FogStart = 0,
	GeographicLatitude = 35,
	GlobalShadows = true,
	ShadowSoftness = 0.5,
	TimeOfDay = "11:30:00",
}

local AUTUMN_SKY = {
	CelestialBodiesShown = false,
	MoonAngularSize = 1.5,
	MoonTextureId = "rbxassetid://1075087760",
	SkyboxBk = "rbxassetid://3194800473",
	SkyboxDn = "rbxassetid://3194799876",
	SkyboxFt = "rbxassetid://3194800640",
	SkyboxLf = "rbxassetid://3194799706",
	SkyboxRt = "rbxassetid://3194800055",
	SkyboxUp = "rbxassetid://3194800274",
	StarCount = 500,
	SunAngularSize = 12,
	SunTextureId = "rbxassetid://1084351190",
}

local AUTUMN_BLOOM = { Intensity = 0.3, Size = 24, Threshold = 1 }
local AUTUMN_SUNRAYS = { Intensity = 0.01, Spread = 0.1 }
-- local AUTUMN_ATMO = {
-- 	Color = Color3.new(0.78039217, 0.78039217, 0.78039217),
-- 	Decay = Color3.new(0.41568628, 0.43921569, 0.490196079),
-- 	Density = 0.571,
-- 	Glare = 0,
-- 	Haze = 0,
-- 	Offset = 1,
-- }

local LABELS = {
	KeepEnvironment = "Keep sun",
	Flat = "Flat",
	AutumnFalling = "Autumn Falling",
}

local CYCLE = { "KeepEnvironment", "Flat", "AutumnFalling" }

local snap = nil
local owned = {}

local function isEffectClass(inst)
	return inst:IsA("Sky")
		or inst:IsA("Atmosphere")
		or inst:IsA("Clouds")
		or inst:IsA("BloomEffect")
		or inst:IsA("SunRaysEffect")
		or inst:IsA("DepthOfFieldEffect")
		or inst:IsA("BlurEffect")
		or inst:IsA("ColorCorrectionEffect")
		or inst:IsA("ColorGradingEffect")
end

local function destroyOwned()
	for _, inst in owned do
		if inst then
			inst:Destroy()
		end
	end
	table.clear(owned)
end

local function restoreProps()
	if not snap then
		return
	end
	for k, v in snap.props do
		Lighting[k] = v
	end
end

local function restoreParked()
	if not snap then
		return
	end
	for _, child in snap.parked do
		if child and child.Parent == nil then
			child.Parent = Lighting
		end
	end
end

function LightingModes.label(mode)
	return LABELS[mode] or mode or "Keep sun"
end

function LightingModes.next(mode)
	local i = table.find(CYCLE, mode) or 1
	return CYCLE[(i % #CYCLE) + 1]
end

function LightingModes.usesBeauty(mode)
	return mode ~= "Flat"
end

function LightingModes.beginSession()
	LightingModes.endSession()
	local props = {}
	for _, k in PROP_KEYS do
		props[k] = Lighting[k]
	end
	local parked = {}
	for _, child in Lighting:GetChildren() do
		if isEffectClass(child) and not string.find(child.Name, "pseudoxd_", 1, true) then
			-- leave in place until an override mode needs them gone
			table.insert(parked, child)
		end
	end
	snap = { props = props, parked = parked }
end

function LightingModes.endSession()
	destroyOwned()
	if snap then
		restoreProps()
		restoreParked()
	end
	snap = nil
end

local function parkSnapChildren()
	if not snap then
		return
	end
	for _, child in snap.parked do
		if child and child.Parent == Lighting then
			child.Parent = nil
		end
	end
end

local function makeOwned(className, name, props)
	local inst = Instance.new(className)
	inst.Name = name
	for k, v in props do
		inst[k] = v
	end
	inst.Parent = Lighting
	table.insert(owned, inst)
	return inst
end

local function applyAutumn()
	destroyOwned()
	parkSnapChildren()
	for k, v in AUTUMN_PROPS do
		Lighting[k] = v
	end
	local sky = makeOwned("Sky", "pseudoxd_autumn_sky", AUTUMN_SKY)
	local bloom = makeOwned("BloomEffect", "pseudoxd_autumn_bloom", AUTUMN_BLOOM)
	bloom.Enabled = true
	local rays = makeOwned("SunRaysEffect", "pseudoxd_autumn_sunrays", AUTUMN_SUNRAYS)
	rays.Enabled = true
	-- makeOwned("Atmosphere", "pseudoxd_autumn_atmo", AUTUMN_ATMO)
	local dof = Instance.new("DepthOfFieldEffect")
	dof.Name = "pseudoxd_autumn_dof"
	dof.Enabled = false
	dof.Parent = Lighting
	table.insert(owned, dof)
	task.spawn(function()
		pcall(ContentProvider.PreloadAsync, ContentProvider, { sky })
	end)
end

local function applyKeepOrFlat()
	destroyOwned()
	restoreProps()
	restoreParked()
end

function LightingModes.apply(mode)
	if not snap then
		return
	end
	if mode == "AutumnFalling" then
		applyAutumn()
	else
		applyKeepOrFlat()
	end
end

return LightingModes
