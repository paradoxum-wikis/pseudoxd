local AssetService = game:GetService("AssetService")
local CaptureService = game:GetService("CaptureService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Config = require(assert(script.Parent):WaitForChild("Config") :: ModuleScript)
local Capture = {}

local MAX_EI = 2048 -- CreateEditableImage requires size =< 2048
					-- They might change this in the future

local function log(...)
	Config.log("capture", ...)
end

local function clampToEditableMax(img)
	local s = img.Size
	if s.X <= MAX_EI and s.Y <= MAX_EI then
		return img
	end
	local scale = math.min(MAX_EI / s.X, MAX_EI / s.Y)
	local nw = math.max(1, math.floor(s.X * scale))
	local nh = math.max(1, math.floor(s.Y * scale))
	log(string.format("clamp %dx%d → %dx%d", s.X, s.Y, nw, nh))

	local out = AssetService:CreateEditableImage({ Size = Vector2.new(nw, nh) })
	out:DrawImageTransformed(
		Vector2.new(nw * 0.5, nh * 0.5),
		Vector2.new(scale, scale),
		0,
		img,
		{
			PivotPoint = Vector2.new(s.X * 0.5, s.Y * 0.5),
			SamplingMode = Enum.ResamplerMode.Default,
		}
	)
	img:Destroy()
	return out
end

local function screenshot()
	local uri
	local done = false
	CaptureService:CaptureScreenshot(function(contentUri)
		uri = contentUri
		done = true
	end)
	local deadline = os.clock() + 60
	while not done do
		if os.clock() >= deadline then
			error(string.format("screenshot timed out after %ds", 60), 0)
		end
		task.wait()
	end
	if not uri then
		error("screenshot returned no content", 0)
	end
	return clampToEditableMax(AssetService:CreateEditableImageAsync(Content.fromUri(uri)))
end

local function waitRender()
	RunService.RenderStepped:Wait()
	RunService.RenderStepped:Wait()
end

function Capture.makePlate(color, name)
	local p = Instance.new("Part")
	p.Name = name or "pseudoxd_plate"
	p.Size = Vector3.new(4000, 4000, 1)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency = 1

	local gui = Instance.new("SurfaceGui")
	gui.Name = "Plate"
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0
	gui.Brightness = 1
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 1
	gui.Parent = p

	local frame = Instance.new("Frame")
	frame.Name = "Color"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = color or Color3.new(0, 0, 0)
	frame.Parent = gui

	p.Parent = workspace
	return p
end

function Capture.setPlateColor(part, color)
	local plate = part:FindFirstChild("Plate")
	local frame = plate and plate:FindFirstChild("Color")
	if frame then
		frame.BackgroundColor3 = color
	end
end

local function plateRGB(buf, w, h)
	local o0, o1 = 0, (w - 1) * 4
	local o2, o3 = (h - 1) * w * 4, ((h - 1) * w + (w - 1)) * 4
	local r = buffer.readu8(buf, o0) + buffer.readu8(buf, o1) + buffer.readu8(buf, o2) + buffer.readu8(buf, o3)
	local g = buffer.readu8(buf, o0 + 1) + buffer.readu8(buf, o1 + 1) + buffer.readu8(buf, o2 + 1) + buffer.readu8(buf, o3 + 1)
	local b = buffer.readu8(buf, o0 + 2) + buffer.readu8(buf, o1 + 2) + buffer.readu8(buf, o2 + 2) + buffer.readu8(buf, o3 + 2)
	return r // 4, g // 4, b // 4
end

local function reverseBlend(onBlack, onWhite, onBeauty)
	local size = onBlack.Size
	local w, h = size.X, size.Y
	local n = w * h
	local bBuf = onBlack:ReadPixelsBuffer(Vector2.zero, size)
	local wBuf = onWhite:ReadPixelsBuffer(Vector2.zero, size)
	local cBuf = onBeauty and onBeauty:ReadPixelsBuffer(Vector2.zero, size) or bBuf
	local out = buffer.create(n * 4)

	local bbR, bbG, bbB = plateRGB(bBuf, w, h)
	local wbR, wbG, wbB = plateRGB(wBuf, w, h)
	local cbR, cbG, cbB = bbR, bbG, bbB
	if onBeauty then
		cbR, cbG, cbB = plateRGB(cBuf, w, h)
	end

	local spanR = math.max(1, wbR - bbR)
	local spanG = math.max(1, wbG - bbG)
	local spanB = math.max(1, wbB - bbB)
	log(string.format("plates B=%d,%d,%d W=%d,%d,%d", bbR, bbG, bbB, wbR, wbG, wbB))
	if math.min(spanR, spanG, spanB) < 40 then
		error(string.format("B/W plates not separable (B~%d W~%d)", (bbR + bbG + bbB) // 3, (wbR + wbG + wbB) // 3), 0)
	end

	local MARGIN, ALPHA_CUT = 3, 0.04

	for i = 0, n - 1 do
		local o = i * 4
		local br = buffer.readu8(bBuf, o)
		local bg8 = buffer.readu8(bBuf, o + 1)
		local bb = buffer.readu8(bBuf, o + 2)
		local wr = buffer.readu8(wBuf, o)
		local wg = buffer.readu8(wBuf, o + 1)
		local wb = buffer.readu8(wBuf, o + 2)

		if
			math.abs(br - bbR) <= MARGIN
			and math.abs(bg8 - bbG) <= MARGIN
			and math.abs(bb - bbB) <= MARGIN
			and math.abs(wr - wbR) <= MARGIN
			and math.abs(wg - wbG) <= MARGIN
			and math.abs(wb - wbB) <= MARGIN
		then
			buffer.writeu32(out, o, 0)
			continue
		end

		local a = math.max(
			math.clamp((wbR - wr + br - bbR) / spanR, 0, 1),
			math.clamp((wbG - wg + bg8 - bbG) / spanG, 0, 1),
			math.clamp((wbB - wb + bb - bbB) / spanB, 0, 1)
		)
		if a < ALPHA_CUT then
			buffer.writeu32(out, o, 0)
			continue
		end
		if a > 0.96 then
			a = 1
		end

		local cr = buffer.readu8(cBuf, o)
		local cg = buffer.readu8(cBuf, o + 1)
		local cb = buffer.readu8(cBuf, o + 2)
		buffer.writeu8(out, o, math.clamp(math.floor(cbR + (cr - cbR) / a + 0.5), 0, 255))
		buffer.writeu8(out, o + 1, math.clamp(math.floor(cbG + (cg - cbG) / a + 0.5), 0, 255))
		buffer.writeu8(out, o + 2, math.clamp(math.floor(cbB + (cb - cbB) / a + 0.5), 0, 255))
		buffer.writeu8(out, o + 3, math.floor(a * 255 + 0.5))
	end

	local result = AssetService:CreateEditableImage({ Size = size })
	result:WritePixelsBuffer(Vector2.zero, size, out)
	return result
end

local function applyPlatePurity()
	local saved = { props = {}, parked = {}, retro = nil, bloom = {} }
	saved.props.ExposureCompensation = Lighting.ExposureCompensation
	saved.props.EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale
	saved.props.EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale
	Lighting.ExposureCompensation = 0
	Lighting.EnvironmentDiffuseScale = 0
	Lighting.EnvironmentSpecularScale = 0

	for _, child in Lighting:GetChildren() do
		if
			child:IsA("Atmosphere")
			or child:IsA("Clouds")
			or child:IsA("Sky")
			or child:IsA("DepthOfFieldEffect")
			or child:IsA("BlurEffect")
			or child:IsA("SunRaysEffect")
			or child:IsA("ColorCorrectionEffect")
			or child:IsA("ColorGradingEffect")
		then
			child.Parent = nil
			table.insert(saved.parked, child)
		elseif child:IsA("BloomEffect") then
			table.insert(saved.bloom, { inst = child, intensity = child.Intensity })
			child.Intensity = 0
		end
	end

	local ok, retro = pcall(function()
		local e = Instance.new("ColorGradingEffect")
		e.Name = "pseudoxd_retro"
		e.TonemapperPreset = Enum.TonemapperPreset.Retro
		e.Parent = Lighting
		return e
	end)
	if ok then
		saved.retro = retro
	end
	return saved
end

local function restorePlatePurity(saved)
	if saved.retro then
		saved.retro:Destroy()
	end
	for k, v in saved.props do
		Lighting[k] = v
	end
	for _, child in saved.parked do
		child.Parent = Lighting
	end
	for _, b in saved.bloom do
		b.inst.Intensity = b.intensity
	end
end

local FLAT_PROPS = {
	Ambient = Color3.new(1, 1, 1),
	OutdoorAmbient = Color3.new(1, 1, 1),
	Brightness = 0,
	GlobalShadows = false,
	EnvironmentDiffuseScale = 0,
	EnvironmentSpecularScale = 0,
	ClockTime = 12,
	GeographicLatitude = 0,
}

local function applyFlat()
	local saved = { props = {}, parked = {} }
	for k, v in FLAT_PROPS do
		saved.props[k] = Lighting[k]
		Lighting[k] = v
	end
	for _, child in Lighting:GetChildren() do
		if
			(child:IsA("Sky") or child:IsA("Atmosphere") or child:IsA("Clouds") or child:IsA("PostEffect"))
			and child.Name ~= "pseudoxd_retro"
		then
			child.Parent = nil
			table.insert(saved.parked, child)
		end
	end
	return saved
end

local function restoreFlat(saved)
	for k, v in saved.props do
		Lighting[k] = v
	end
	for _, child in saved.parked do
		child.Parent = Lighting
	end
end

function Capture.frame(opts)
	local lightingMode = opts.lightingMode or "KeepEnvironment"
	local placeBackdrop = opts.placeBackdrop
	local useBeauty = lightingMode ~= "Flat"
	log("frame", lightingMode)

	local flatSaved = lightingMode == "Flat" and applyFlat() or nil
	local beauty, onBlack, onWhite, result
	local backdrop, puritySaved

	local ok, err = pcall(function()
		backdrop = Capture.makePlate(Color3.new(0, 0, 0), "pseudoxd_backdrop")
		if placeBackdrop then
			placeBackdrop(backdrop)
		else
			local cam = workspace.CurrentCamera
			local pos = cam.CFrame.Position + cam.CFrame.LookVector * 100
			backdrop.CFrame = CFrame.lookAt(pos, cam.CFrame.Position)
		end

		if useBeauty then
			Capture.setPlateColor(backdrop, Color3.new(0, 0, 0))
			waitRender()
			beauty = screenshot()
		end

		puritySaved = applyPlatePurity()
		Capture.setPlateColor(backdrop, Color3.new(0, 0, 0))
		waitRender()
		onBlack = screenshot()

		Capture.setPlateColor(backdrop, Color3.new(1, 1, 1))
		waitRender()
		onWhite = screenshot()

		result = reverseBlend(onBlack, onWhite, beauty)
	end)

	if beauty then
		beauty:Destroy()
	end
	if onBlack then
		onBlack:Destroy()
	end
	if onWhite then
		onWhite:Destroy()
	end
	if backdrop then
		backdrop:Destroy()
	end
	if puritySaved then
		restorePlatePurity(puritySaved)
	end
	if flatSaved then
		restoreFlat(flatSaved)
	end
	if not ok then
		error(err, 0)
	end
	return result
end

return Capture
