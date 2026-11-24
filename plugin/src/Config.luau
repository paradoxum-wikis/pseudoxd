local DEFAULT_KEYBINDS = {
	Flip = "W",
	HeightUp = "E",
	HeightDown = "D",
	PivotLeft = "A",
	PivotRight = "S",
	DepthBack = "Z",
	DepthForward = "X",
	ZoomIn = "R",
	ZoomOut = "F",
	AnimBack = "N",
	AnimForward = "M",
	ClipBack = "H",
	ClipForward = "J",
	FrameBack = "K",
	FrameForward = "L",
	TogglePivot = "O",
	Preview = "P",
	Pause = "Space",
	CaptureAll = "Q",
	CaptureOne = "C",
}

local DEFAULTS = {
	Rotations = 24,
	CropPad = 12,
	Distance = 12,
	HeightStep = 0.1,
	HeightMin = -10,
	HeightMax = 10,
	PivotStep = 0.1,
	PivotMin = -10,
	PivotMax = 10,
	DepthMin = -10,
	DepthMax = 10,
	ZoomStep = 0.1,
	ZoomMin = 2,
	ZoomMax = 50,
	AnimStep = 0.1,
	PreviewFps = 10,
	TargetMode = "Auto",
	TargetName = "Target",
	AnimName = "Animation",
	LightingMode = "KeepEnvironment",
	AutoRotate = true,
	BackdropDistance = 100,
	OutputFolderName = "pseudoxd_output",
	EditorQuality = 21,
	EffectCaptureMode = "Freeze",
	DebugLogs = false,
	EpilepsyAccepted = false,
	Keybinds = DEFAULT_KEYBINDS,
}

local Config = table.clone(DEFAULTS)
Config.Keybinds = table.clone(DEFAULT_KEYBINDS)
Config.Version = require(assert(script.Parent):WaitForChild("Version") :: ModuleScript)

local KEYS = {
	"CropPad",
	"Distance",
	"LightingMode",
	"TargetMode",
	"TargetName",
	"AnimName",
	"EditorQuality",
	"EffectCaptureMode",
	"DebugLogs",
	"EpilepsyAccepted",
	"Keybinds",
}

function Config.load(plugin)
	for _, k in KEYS do
		local v = plugin:GetSetting("pseudoxd_" .. k)
		if v ~= nil then
			if k == "Keybinds" then
				Config.Keybinds = table.clone(v)
			else
				Config[k] = v
			end
		end
	end
	if Config.TargetMode ~= "Auto" and Config.TargetMode ~= "Classic" then
		Config.TargetMode = "Auto"
	end
	if
		plugin:GetSetting("pseudoxd_EffectCaptureMode") == nil
		and plugin:GetSetting("pseudoxd_FreezeTemporalEffects") == false
	then
		Config.EffectCaptureMode = "Normal"
	end
	if Config.LightingMode ~= "KeepEnvironment" and Config.LightingMode ~= "Flat" and Config.LightingMode ~= "AutumnFalling" then
		Config.LightingMode = "KeepEnvironment"
	end
	if
		Config.EffectCaptureMode ~= "Freeze"
		and Config.EffectCaptureMode ~= "Normal"
		and Config.EffectCaptureMode ~= "Disabled"
	then
		Config.EffectCaptureMode = "Freeze"
	end
	if type(Config.EditorQuality) ~= "number" then
		Config.EditorQuality = DEFAULTS.EditorQuality
	else
		Config.EditorQuality = math.clamp(math.floor(Config.EditorQuality), 1, 21)
	end
end

function Config.save(plugin)
	for _, k in KEYS do
		plugin:SetSetting("pseudoxd_" .. k, Config[k])
	end
end

function Config.clearAll(plugin)
	for k, v in DEFAULTS do
		Config[k] = v
	end
	Config.Keybinds = table.clone(DEFAULT_KEYBINDS)
	Config.save(plugin)
end

function Config.log(tag, ...)
	if not Config.DebugLogs then
		return
	end
	if tag then
		print("[pseudoxd:" .. tag .. "]", ...)
	else
		print("[pseudoxd]", ...)
	end
end

return Config
