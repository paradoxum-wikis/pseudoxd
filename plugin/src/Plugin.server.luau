local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")

local root = script.Parent
local Config = require(root.Config)
local CameraOrbit = require(root.CameraOrbit)
local PoseAnimation = require(root.PoseAnimation)
local Capture = require(root.Capture)
local EffectCapture = require(root.EffectCapture)
local ImageOps = require(root.ImageOps)
local Export = require(root.Export)
local Session = require(root.Session)
local LightingModes = require(root.LightingModes)

Config.load(plugin)

local toolbar = plugin:CreateToolbar("pseudoxd")
local toggleBtn = toolbar:CreateButton("pseudoxd", "Open pseudoxd sprite capture", "rbxassetid://136773679939568")
toggleBtn.ClickableWhenViewportHidden = true

local widget = plugin:CreateDockWidgetPluginGuiAsync(
	"pseudoxd_dock",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, false, 380, 720, 320, 520)
)
widget.Title = "pseudoxd"
widget.Name = "pseudoxd"

-- states
local active, snap, orbit, pose, target, renderingSnap = false, nil, nil, nil, nil, nil
local capturing, previewing, paused = false, false, false
local previewConn, camLockConn
local keyDown, holdAccum = {}, 0
local HOLD_INTERVAL = 0.07
local focusedFramingBox, syncingBoxes, rebinding, versionWarn = nil, false, nil, nil
local keyChips, actionForKey, keyCapture = {}, {}, nil

local function setKeyChipText(action, text)
	for _, chip in keyChips[action] do
		chip.Text = text
	end
end

local function refreshKeybinds()
	table.clear(actionForKey)
	for action, name in Config.Keybinds do
		local code = Enum.KeyCode[name]
		actionForKey[code] = action
		setKeyChipText(action, UIS:GetStringForKeyCode(code, Enum.KeyCodeStringFormat.Abbreviated))
	end
end

local function setKeybind(action, code)
	local old = Config.Keybinds[action]
	for other, name in Config.Keybinds do
		if other ~= action and name == code.Name then
			Config.Keybinds[other] = old
			break
		end
	end
	Config.Keybinds[action] = code.Name
	table.clear(keyDown)
	refreshKeybinds()
	Config.save(plugin)
end

local PREVIEW_BG = {
	{ name = "Gray", color = Color3.fromRGB(48, 48, 52) },
	{ name = "Black", color = Color3.new(0, 0, 0) },
	{ name = "White", color = Color3.new(1, 1, 1) },
	{ name = "Off", color = nil },
}
local previewBgIndex, previewBgPart, previewCyclePlates = 1, nil, true

-- theme
local Studio = settings().Studio
-- { inst, prop, guide }
local themeBindings = {}

local function bindTheme(inst, prop, guideColor)
	table.insert(themeBindings, { inst = inst, prop = prop, guide = guideColor })
end

local function applyTheme()
	local theme = Studio.Theme
	for _, b in themeBindings do
		if b.inst.Parent then
			b.inst[b.prop] = theme:GetColor(b.guide)
		end
	end
end

-- ui helpers
local function pad(parent, px)
	local p = Instance.new("UIPadding")
	p.PaddingTop = UDim.new(0, px)
	p.PaddingBottom = UDim.new(0, px)
	p.PaddingLeft = UDim.new(0, px)
	p.PaddingRight = UDim.new(0, px)
	p.Parent = parent
end

local function list(parent, padPx)
	local l = Instance.new("UIListLayout")
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.HorizontalAlignment = Enum.HorizontalAlignment.Left
	l.Padding = UDim.new(0, padPx or 4)
	l.Parent = parent
end

local function label(parent, text, order, role, size)
	local guide = Enum.StudioStyleGuideColor.MainText
	if role == "dim" then
		guide = Enum.StudioStyleGuideColor.DimmedText
	elseif role == "header" then
		guide = Enum.StudioStyleGuideColor.SubText
	elseif role == "warn" then
		guide = Enum.StudioStyleGuideColor.WarningText
	end
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.new(1, 0, 0, size or 16)
	t.Font = Enum.Font.Gotham
	t.TextSize = size or 13
	t.Text = text
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.LayoutOrder = order or 0
	t.TextWrapped = true
	t.AutomaticSize = Enum.AutomaticSize.Y
	t.Parent = parent
	bindTheme(t, "TextColor3", guide)
	return t
end

local function strokeBorder(parent, guideColor)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	bindTheme(stroke, "Color", guideColor or Enum.StudioStyleGuideColor.Border)
	return stroke
end

local function button(parent, text, order)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, 28)
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 13
	b.Text = text
	b.LayoutOrder = order or 0
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
	strokeBorder(b)
	bindTheme(b, "BackgroundColor3", Enum.StudioStyleGuideColor.Button)
	bindTheme(b, "TextColor3", Enum.StudioStyleGuideColor.ButtonText)
	return b
end

local function row(parent, order)
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, 0, 0, 28)
	f.LayoutOrder = order or 0
	f.Parent = parent
	local l = Instance.new("UIListLayout")
	l.FillDirection = Enum.FillDirection.Horizontal
	l.Padding = UDim.new(0, 4)
	l.VerticalAlignment = Enum.VerticalAlignment.Center
	l.Parent = f
	return f
end

local function textBox(parent, text, width)
	local tb = Instance.new("TextBox")
	tb.Size = UDim2.new(0, width or 64, 0, 24)
	tb.Font = Enum.Font.Gotham
	tb.TextSize = 13
	tb.ClearTextOnFocus = false
	tb.Text = text
	tb.Parent = parent
	Instance.new("UICorner", tb).CornerRadius = UDim.new(0, 4)
	strokeBorder(tb, Enum.StudioStyleGuideColor.InputFieldBorder)
	bindTheme(tb, "BackgroundColor3", Enum.StudioStyleGuideColor.InputFieldBackground)
	bindTheme(tb, "TextColor3", Enum.StudioStyleGuideColor.MainText)
	bindTheme(tb, "PlaceholderColor3", Enum.StudioStyleGuideColor.DimmedText)
	local padBox = Instance.new("UIPadding")
	padBox.PaddingLeft = UDim.new(0, 6)
	padBox.PaddingRight = UDim.new(0, 6)
	padBox.Parent = tb
	return tb
end

local function smallBtn(parent, text, width)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0, width or 28, 0, 24)
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 12
	b.Text = text
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
	strokeBorder(b)
	bindTheme(b, "BackgroundColor3", Enum.StudioStyleGuideColor.Button)
	bindTheme(b, "TextColor3", Enum.StudioStyleGuideColor.ButtonText)
	return b
end

local function trackKeyChip(action, chip)
	local chips = keyChips[action]
	if chips then
		table.insert(chips, chip)
	else
		keyChips[action] = { chip }
	end
end

local function keyChip(parent, action)
	local chip = Instance.new("TextLabel")
	chip.Size = UDim2.fromOffset(0, 20)
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.Font = Enum.Font.GothamMedium
	chip.TextSize = 11
	chip.Text = Config.Keybinds[action]
	chip.Parent = parent
	Instance.new("UICorner", chip).CornerRadius = UDim.new(0, 3)
	strokeBorder(chip)
	bindTheme(chip, "BackgroundColor3", Enum.StudioStyleGuideColor.CheckedFieldBackground)
	bindTheme(chip, "TextColor3", Enum.StudioStyleGuideColor.MainText)
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft = UDim.new(0, 6)
	inset.PaddingRight = UDim.new(0, 6)
	inset.Parent = chip
	trackKeyChip(action, chip)
end

local function keybindButton(parent, action)
	local bind = smallBtn(parent, Config.Keybinds[action], 90)
	trackKeyChip(action, bind)
	bind.MouseButton1Click:Connect(function()
		if rebinding then
			setKeyChipText(rebinding, Config.Keybinds[rebinding])
		end
		keyCapture.Text = ""
		rebinding = action
		setKeyChipText(action, "Press key")
		keyCapture:CaptureFocus()
	end)
end

local function field(parent, name, actions, order)
	local r = row(parent, order)
	local lb = label(r, name, 0, "main")
	lb.Size = UDim2.new(0, 72, 1, 0)
	local tb = textBox(r, "", 72)
	for _, action in actions do
		keyChip(r, action)
	end
	return tb
end

local function actionButton(parent, text, action, order)
	local r = row(parent, order)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0, 0, 0, 28)
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 13
	b.Text = text
	b.Parent = r
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
	strokeBorder(b)
	bindTheme(b, "BackgroundColor3", Enum.StudioStyleGuideColor.Button)
	bindTheme(b, "TextColor3", Enum.StudioStyleGuideColor.ButtonText)
	local flex = Instance.new("UIFlexItem")
	flex.FlexMode = Enum.UIFlexMode.Fill
	flex.Parent = b
	keyChip(r, action)
	return b
end

-- dock
local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.fromScale(1, 1)
scroll.ScrollBarThickness = 4
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.Parent = widget
bindTheme(scroll, "BackgroundColor3", Enum.StudioStyleGuideColor.MainBackground)
bindTheme(scroll, "ScrollBarImageColor3", Enum.StudioStyleGuideColor.ScrollBar)
pad(scroll, 10)
list(scroll, 6)

local title = label(scroll, "pseudoxd", 0, "main", 16)
title.Font = Enum.Font.GothamBold

local sessionLbl = label(scroll, "Session: idle", 1, "dim")
local warnLbl = label(scroll, "", 2, "warn", 12)
warnLbl.Visible = false

local nameRow = row(scroll, 3)
label(nameRow, "Target model", 0, "main").Size = UDim2.new(0, 100, 1, 0)
local targetBox = textBox(nameRow, Config.TargetName, 160)

local animNameRow = row(scroll, 4)
label(animNameRow, "Anim name", 0, "main").Size = UDim2.new(0, 100, 1, 0)
local animBox = textBox(animNameRow, Config.AnimName, 160)

local startBtn = button(scroll, "Start session", 5)
local exitBtn = button(scroll, "Exit session", 6)
exitBtn.Visible = false

local settingsHdr = label(scroll, "Lighting", 7, "header", 12)
settingsHdr.Font = Enum.Font.GothamBold

local function lightingBtnLabel()
	return LightingModes.label(Config.LightingMode)
end

local lightRow = row(scroll, 8)
label(lightRow, "Mode", 0, "main").Size = UDim2.new(0, 48, 1, 0)
local lightBtn = smallBtn(lightRow, lightingBtnLabel(), 260)

local bgSection = Instance.new("Frame")
bgSection.BackgroundTransparency = 1
bgSection.Size = UDim2.new(1, 0, 0, 0)
bgSection.AutomaticSize = Enum.AutomaticSize.Y
bgSection.LayoutOrder = 9
bgSection.Parent = scroll
list(bgSection, 4)

local bgHdr = label(bgSection, "Preview Background", 0, "header", 12)
bgHdr.Font = Enum.Font.GothamBold

local bgRow = row(bgSection, 1)
label(bgRow, "Plate", 0, "main").Size = UDim2.new(0, 48, 1, 0)
local bgBtn = smallBtn(bgRow, "Gray", 100)
local bgCycleBtn = smallBtn(bgRow, "Flash B/W", 110)
local bgHint = label(bgSection, "", 2, "dim", 11)

local frameHdr = label(scroll, "Framing", 11, "header", 12)
frameHdr.Font = Enum.Font.GothamBold

local heightBox = field(scroll, "Height", { "HeightUp", "HeightDown" }, 12)
local pivotBox = field(scroll, "Pivot", { "PivotLeft", "PivotRight" }, 13)
local depthBox = field(scroll, "Depth", { "DepthBack", "DepthForward" }, 14)
local zoomBox = field(scroll, "Zoom", { "ZoomIn", "ZoomOut" }, 15)
local frameBox = field(scroll, "Frame", { "FrameBack", "FrameForward" }, 16)
local clipBox = field(scroll, "Clip", { "ClipBack", "ClipForward" }, 17)
local animTimeBox = field(scroll, "Animation time", { "AnimBack", "AnimForward" }, 18)
heightBox.Text, pivotBox.Text, depthBox.Text = "0", "0", "0"
zoomBox.Text, frameBox.Text, animTimeBox.Text = tostring(Config.Distance), "1", "0"
clipBox.Text = "1"

local poseLbl = label(scroll, "Clip name", 19, "dim", 12)

local extraKeys = row(scroll, 20)
label(extraKeys, "Also", 0, "dim").Size = UDim2.new(0, 40, 1, 0)
keyChip(extraKeys, "Flip")
label(extraKeys, "flip", 0, "dim").Size = UDim2.new(0, 28, 1, 0)
keyChip(extraKeys, "TogglePivot")
label(extraKeys, "pivot", 0, "dim").Size = UDim2.new(0, 36, 1, 0)
keyChip(extraKeys, "Pause")
label(extraKeys, "pause", 0, "dim").Size = UDim2.new(0, 40, 1, 0)

local captureHdr = label(scroll, "Capture", 21, "header", 12)
captureHdr.Font = Enum.Font.GothamBold

local oneBtn = actionButton(scroll, "Capture one", "CaptureOne", 22)
local allBtn = actionButton(scroll, "Capture all", "CaptureAll", 23)
local previewBtn = actionButton(scroll, "Preview", "Preview", 24)

local statusLbl = label(scroll, "Ready", 25, "dim", 12)

local settingsSectionHdr = label(scroll, "Settings", 26, "header", 12)
settingsSectionHdr.Font = Enum.Font.GothamBold

local debugRow = row(scroll, 27)
label(debugRow, "Debug logs", 0, "main").Size = UDim2.new(0, 90, 1, 0)
local debugBtn = smallBtn(debugRow, Config.DebugLogs and "On" or "Off", 64)

local qualityRow = row(scroll, 28)
label(qualityRow, "Editor quality", 0, "main").Size = UDim2.new(0, 90, 1, 0)
local qualityBox = textBox(qualityRow, tostring(Config.EditorQuality), 40)
local qualityMaxBtn = smallBtn(qualityRow, "Max", 48)

local temporalEffectsRow = row(scroll, 29)
label(temporalEffectsRow, "Effects", 0, "main").Size = UDim2.new(0, 90, 1, 0)
local temporalEffectsBtn = smallBtn(temporalEffectsRow, "", 64)

local function refreshEffectCaptureButton()
	temporalEffectsBtn.Text = Config.EffectCaptureMode == "Freeze" and "Frozen" or Config.EffectCaptureMode
end

local keybindBtn = button(scroll, "Change keybinds", 30)
local keybindSection = Instance.new("Frame")
keybindSection.BackgroundTransparency = 1
keybindSection.Size = UDim2.new(1, 0, 0, 0)
keybindSection.AutomaticSize = Enum.AutomaticSize.Y
keybindSection.LayoutOrder = 31
keybindSection.Visible = false
keybindSection.Parent = scroll
list(keybindSection, 4)
label(keybindSection, "Click a binding, then press a key. Esc cancels.", 0, "dim", 11)

keyCapture = Instance.new("TextBox")
keyCapture.Size = UDim2.fromOffset(1, 1)
keyCapture.Position = UDim2.fromOffset(-2, -2)
keyCapture.BackgroundTransparency = 1
keyCapture.TextTransparency = 1
keyCapture.Parent = widget

local keyCodeForText = { [" "] = Enum.KeyCode.Space }
for _, code in Enum.KeyCode:GetEnumItems() do
	local text = UIS:GetStringForKeyCode(code)
	if utf8.len(text) == 1 then
		local char = string.lower(text)
		if not keyCodeForText[char] then
			keyCodeForText[char] = code
		end
	end
end

local function finishKeybind(code)
	local action = rebinding
	rebinding = nil
	if code then
		setKeybind(action, code)
	else
		refreshKeybinds()
	end
	keyCapture:ReleaseFocus()
end

keyCapture:GetPropertyChangedSignal("Text"):Connect(function()
	if rebinding and keyCapture.Text ~= "" then
		local code = keyCodeForText[string.lower(keyCapture.Text)]
		if code then
			finishKeybind(code)
		end
	end
end)
keyCapture.InputBegan:Connect(function(input)
	if not rebinding or input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	if input.KeyCode == Enum.KeyCode.Escape then
		finishKeybind(nil)
	elseif input.KeyCode ~= Enum.KeyCode.None then
		finishKeybind(input.KeyCode)
	end
end)
keyCapture.FocusLost:Connect(function()
	if rebinding then
		rebinding = nil
		refreshKeybinds()
	end
end)

for i, binding in {
	{ "Height up", "HeightUp" },
	{ "Height down", "HeightDown" },
	{ "Pivot left", "PivotLeft" },
	{ "Pivot right", "PivotRight" },
	{ "Depth back", "DepthBack" },
	{ "Depth forward", "DepthForward" },
	{ "Zoom in", "ZoomIn" },
	{ "Zoom out", "ZoomOut" },
	{ "Frame back", "FrameBack" },
	{ "Frame forward", "FrameForward" },
	{ "Clip back", "ClipBack" },
	{ "Clip forward", "ClipForward" },
	{ "Animation back", "AnimBack" },
	{ "Animation forward", "AnimForward" },
	{ "Flip", "Flip" },
	{ "Toggle pivot", "TogglePivot" },
	{ "Preview", "Preview" },
	{ "Pause", "Pause" },
	{ "Capture one", "CaptureOne" },
	{ "Capture all", "CaptureAll" },
} do
	local bindingRow = row(keybindSection, i)
	label(bindingRow, binding[1], 0, "main").Size = UDim2.new(0, 170, 1, 0)
	keybindButton(bindingRow, binding[2])
end
refreshKeybinds()

keybindBtn.MouseButton1Click:Connect(function()
	keybindSection.Visible = not keybindSection.Visible
	if not keybindSection.Visible then
		keyCapture:ReleaseFocus()
	end
end)

local clearSettingsBtn = button(scroll, "Clear all settings", 32)

-- epilepsy
local notice = Instance.new("Frame")
notice.Size = UDim2.fromScale(1, 1)
notice.Visible = not Config.EpilepsyAccepted
notice.Parent = widget
bindTheme(notice, "BackgroundColor3", Enum.StudioStyleGuideColor.MainBackground)
pad(notice, 20)

local noticeList = Instance.new("UIListLayout")
noticeList.SortOrder = Enum.SortOrder.LayoutOrder
noticeList.Padding = UDim.new(0, 12)
noticeList.HorizontalAlignment = Enum.HorizontalAlignment.Center
noticeList.VerticalAlignment = Enum.VerticalAlignment.Center
noticeList.Parent = notice

local noticeTitle = label(notice, "Photosensitivity Warning", 1, "main", 16)
noticeTitle.Font = Enum.Font.GothamBold
noticeTitle.TextXAlignment = Enum.TextXAlignment.Center

local noticeBody = label(
	notice,
	"Capture and preview flashes its background colors rapidly.\n"
		.. "Please, do not use if you have photosensitive epilepsy or similar conditions.",
	2,
	"main",
	13
)
noticeBody.TextXAlignment = Enum.TextXAlignment.Center

local acceptBtn = button(notice, "I understand", 3)
acceptBtn.Size = UDim2.new(0, 160, 0, 32)
acceptBtn.MouseButton1Click:Connect(function()
	Config.EpilepsyAccepted = true
	Config.save(plugin)
	notice.Visible = false
	scroll.Visible = true
end)

if not Config.EpilepsyAccepted then
	scroll.Visible = false
end

-- helpers
local function setStatus(msg)
	statusLbl.Text = msg
end

local function qualityLevel(n)
	n = math.clamp(math.floor(n), 1, 21)
	return Enum.QualityLevel["Level" .. string.format("%02d", n)]
end

local function snapshotRendering()
	local r = settings().Rendering
	return {
		EnableFRM = r.EnableFRM,
		EditQualityLevel = r.EditQualityLevel,
		QualityLevel = r.QualityLevel,
		MeshPartDetailLevel = r.MeshPartDetailLevel,
	}
end

local function restoreRendering()
	local saved = renderingSnap
	renderingSnap = nil
	if not saved then
		return
	end
	local r = settings().Rendering
	r.EnableFRM = saved.EnableFRM
	r.EditQualityLevel = saved.EditQualityLevel
	r.QualityLevel = saved.QualityLevel
	r.MeshPartDetailLevel = saved.MeshPartDetailLevel
end

local function applyEditorQuality()
	local r = settings().Rendering
	r.EnableFRM = false
	r.EditQualityLevel = qualityLevel(Config.EditorQuality)
	r.MeshPartDetailLevel = Enum.MeshPartDetailLevel.Level00
end

local function commitEditorQuality()
	local v = tonumber(qualityBox.Text)
	if not v then
		qualityBox.Text = tostring(Config.EditorQuality)
		return
	end
	Config.EditorQuality = math.clamp(math.floor(v), 1, 21)
	qualityBox.Text = tostring(Config.EditorQuality)
	Config.save(plugin)
	if active then
		applyEditorQuality()
	end
	setStatus(string.format("Editor quality %d%s", Config.EditorQuality, Config.EditorQuality >= 21 and " (max)" or ""))
end

local function destroyPreviewBg()
	if previewBgPart then
		previewBgPart:Destroy()
		previewBgPart = nil
	end
end

local function refreshBgButton()
	local entry = PREVIEW_BG[previewBgIndex]
	local off = entry.color == nil
	bgBtn.Text = entry.name
	bgCycleBtn.Text = previewCyclePlates and "Flash B/W" or "Fixed color"
	local theme = Studio.Theme
	if off then
		bgCycleBtn.BackgroundColor3 = theme:GetColor(Enum.StudioStyleGuideColor.Button)
		bgCycleBtn.TextColor3 = theme:GetColor(Enum.StudioStyleGuideColor.DimmedText)
		bgHint.Text = "No plate. Flash B/W is ignored until a color is chosen."
	else
		bgCycleBtn.BackgroundColor3 = if previewCyclePlates
			then theme:GetColor(Enum.StudioStyleGuideColor.CheckedFieldBackground)
			else theme:GetColor(Enum.StudioStyleGuideColor.Button)
		bgCycleBtn.TextColor3 = theme:GetColor(Enum.StudioStyleGuideColor.ButtonText)
		if previewCyclePlates then
			bgHint.Text = string.format(
				"%s while framing, preview flashes B/W each frame.",
				entry.name
			)
		else
			bgHint.Text = string.format(
				"%s plate for framing and preview.",
				entry.name
			)
		end
	end
end

local function bgStatusText()
	local entry = PREVIEW_BG[previewBgIndex]
	if entry.color == nil then
		return "Plate Off, no background"
	end
	if previewCyclePlates then
		return string.format("Plate %s, preview flashes B/W", entry.name)
	end
	return string.format("Plate %s, fixed on preview", entry.name)
end

applyTheme()
refreshBgButton()
refreshEffectCaptureButton()
Studio.ThemeChanged:Connect(function()
	applyTheme()
	refreshBgButton()
end)

local function syncPreviewBg()
	if not active or capturing then
		return
	end
	local color = PREVIEW_BG[previewBgIndex].color
	if not color then
		destroyPreviewBg()
		return
	end
	if previewing and previewCyclePlates then
		color = (orbit and orbit.frame % 2 == 1) and Color3.new(0, 0, 0) or Color3.new(1, 1, 1)
	end
	if not previewBgPart then
		previewBgPart = Capture.makePlate(color, "pseudoxd_preview_bg")
	else
		Capture.setPlateColor(previewBgPart, color)
	end
end

local function setSessionUi(on)
	active = on
	startBtn.Visible = not on
	exitBtn.Visible = on
	targetBox.TextEditable = not on
	animBox.TextEditable = not on
	if on and target then
		sessionLbl.Text = "Session: " .. target.Name
	else
		sessionLbl.Text = "Session: idle"
		destroyPreviewBg()
	end
end

local function refreshWarn()
	local lines = {}
	if versionWarn then
		table.insert(lines, versionWarn)
	end
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo then
		table.insert(lines, "Atmosphere may hurt matte.")
	end
	if Lighting:FindFirstChildOfClass("Clouds") then
		table.insert(lines, "Clouds may tint captures.")
	end
	warnLbl.Visible = #lines > 0
	warnLbl.Text = table.concat(lines, "\n")
end

local function syncFramingBoxes()
	if not orbit then
		return
	end
	syncingBoxes = true
	if focusedFramingBox ~= heightBox then
		heightBox.Text = string.format("%.2f", orbit.height)
	end
	if focusedFramingBox ~= pivotBox then
		pivotBox.Text = string.format("%.2f", orbit.pivot)
	end
	if focusedFramingBox ~= depthBox then
		depthBox.Text = string.format("%.2f", orbit.depth)
	end
	if focusedFramingBox ~= zoomBox then
		zoomBox.Text = string.format("%.2f", orbit.distance)
	end
	if focusedFramingBox ~= frameBox then
		frameBox.Text = tostring(orbit.frame)
	end
	if pose then
		if focusedFramingBox ~= animTimeBox then
			animTimeBox.Text = string.format("%.2f", pose.time)
		end
		if focusedFramingBox ~= clipBox then
			clipBox.Text = tostring(pose.index)
		end
		if #pose.sequences > 0 then
			local seq = pose.sequences[pose.index]
			poseLbl.Text = string.format("%s  t=%.2fs", seq.Name, pose.time)
		else
			poseLbl.Text = ""
		end
	else
		if focusedFramingBox ~= animTimeBox then
			animTimeBox.Text = "0"
		end
		if focusedFramingBox ~= clipBox then
			clipBox.Text = "1"
		end
		poseLbl.Text = ""
	end
	syncingBoxes = false
end

local function applyOrbit(syncBoxes)
	if not orbit then
		return
	end
	if pose then
		PoseAnimation.apply(pose)
	end
	local cam = workspace.CurrentCamera
	if cam then
		orbit.camera = cam
	end
	syncPreviewBg()
	CameraOrbit.setFrame(orbit, orbit.frame, previewBgPart)
	if syncBoxes then
		syncFramingBoxes()
	end
end

local startCamLock, stopCamLock, stepHold

local function commitFramingBox(tb)
	if not orbit or not tb or syncingBoxes then
		return
	end
	local v = tonumber(tb.Text)
	if not v then
		syncFramingBoxes()
		return
	end
	if tb == heightBox then
		orbit.height = math.clamp(v, Config.HeightMin, Config.HeightMax)
	elseif tb == pivotBox then
		orbit.pivot = math.clamp(v, Config.PivotMin, Config.PivotMax)
	elseif tb == depthBox then
		orbit.depth = math.clamp(v, Config.DepthMin, Config.DepthMax)
	elseif tb == zoomBox then
		orbit.distance = math.clamp(v, Config.ZoomMin, Config.ZoomMax)
	elseif tb == frameBox then
		orbit.frame = math.clamp(math.floor(v), 1, orbit.rotations)
	elseif tb == clipBox and pose and #pose.sequences > 0 then
		PoseAnimation.setSequence(pose, math.floor(v))
	elseif tb == animTimeBox and pose then
		PoseAnimation.setTime(pose, v)
	end
	applyOrbit(true)
end

local function stopPreview()
	previewing = false
	paused = false
	if previewConn then
		previewConn:Disconnect()
		previewConn = nil
	end
	if orbit then
		orbit.frame = 1
		applyOrbit(true)
	end
	previewBtn.Text = "Preview"
	setStatus("Preview stopped")
end

local function startPreview()
	if not orbit or capturing or not active then
		return
	end
	previewing = true
	paused = false
	previewBtn.Text = "Stop preview"
	setStatus("Preview")
	local elapsed = 0
	previewConn = RunService.RenderStepped:Connect(function(dt)
		if paused then
			return
		end
		elapsed += dt
		if elapsed < 1 / Config.PreviewFps then
			return
		end
		elapsed = 0
		orbit.frame = (orbit.frame % orbit.rotations) + 1
		applyOrbit(false)
		setStatus(string.format("Frame %d/24", orbit.frame))
	end)
end

local function readSettingsFromUI()
	Config.TargetName = targetBox.Text ~= "" and targetBox.Text or Config.TargetName
	Config.AnimName = animBox.Text ~= "" and animBox.Text or Config.AnimName
	targetBox.Text = Config.TargetName
	animBox.Text = Config.AnimName
	Config.save(plugin)
end

local function exitSession()
	if capturing then
		setStatus("Wait for capture to finish")
		return
	end
	stopCamLock()
	stopPreview()
	destroyPreviewBg()
	if pose then
		PoseAnimation.destroy(pose)
	end
	pose = nil
	if orbit then
		CameraOrbit.destroy(orbit)
	end
	orbit, target = nil, nil
	LightingModes.endSession()
	restoreRendering()
	Session.restore(snap)
	snap = nil
	setSessionUi(false)
	syncFramingBoxes()
	refreshWarn()
	setStatus("Session ended")
end

local function startSession()
	if active or capturing then
		return
	end
	readSettingsFromUI()
	local model = Session.findTarget(Config.TargetName)
	if not model then
		setStatus("No Workspace." .. Config.TargetName)
		warn("[pseudoxd] No Workspace." .. Config.TargetName)
		return
	end

	Config.log(
		"session",
		"start",
		model:GetFullName(),
		"animName=" .. Config.AnimName
	)

	snap = Session.snapshot(model)
	target = model
	local rootPart = model.PrimaryPart
		or model:FindFirstChild("HumanoidRootPart")
		or model:FindFirstChildWhichIsA("BasePart")
	if rootPart then
		rootPart.Anchored = true
	end

	renderingSnap = snapshotRendering()
	applyEditorQuality()

	LightingModes.beginSession()
	LightingModes.apply(Config.LightingMode)

	orbit = CameraOrbit.new(model, Config)
	local seqs = PoseAnimation.listSequences(model, Config.AnimName)
	pose = PoseAnimation.new(model, seqs)

	setSessionUi(true)
	refreshWarn()
	refreshBgButton()
	applyOrbit(true)
	startCamLock()
	plugin:Activate(true)
	if #seqs == 0 then
		setStatus(string.format("Started (0 clips named '%s')", Config.AnimName))
	else
		setStatus(string.format("Started (%d clip%s)", #seqs, #seqs == 1 and "" or "s"))
	end
end

local function captureFrames(oneShot)
	if capturing or not active or not orbit or not target then
		if not active then
			setStatus("Start a session first")
		end
		return
	end

	readSettingsFromUI()
	stopPreview()
	capturing = true
	oneBtn.Active = false
	allBtn.Active = false
	local wasEnabled = widget.Enabled
	widget.Enabled = false
	destroyPreviewBg()
	local pivotWas = orbit.showPivot
	CameraOrbit.setShowPivot(orbit, false)

	local frames = {}
	local effectState
	local ok, err = pcall(function()
		effectState = EffectCapture.begin(target, Config.EffectCaptureMode)

		local n = oneShot and 1 or 24
		local startFrame = oneShot and orbit.frame or 1

		for i = 1, n do
			local fi = oneShot and startFrame or i
			orbit.frame = fi
			setStatus(string.format("Capturing %d/%d …", i, n))
			table.insert(
				frames,
				Capture.frame({
					lightingMode = Config.LightingMode,
					cropPad = oneShot and Config.CropPad,
					placeBackdrop = function(backdrop)
						if pose then
							PoseAnimation.apply(pose)
						end
						CameraOrbit.setFrame(orbit, fi, backdrop)
					end,
				})
			)
		end

		setStatus("Packing...")
		local sheet, cols, rows, cellPx
		if oneShot then
			sheet = table.remove(frames, 1)
			cols, rows, cellPx = 1, 1, sheet.Size.X
		else
			sheet, cols, rows, cellPx = ImageOps.packGrid(frames, Config.CropPad)
			for _, img in frames do
				img:Destroy()
			end
			table.clear(frames)
		end

		local folder = Export.outputFolder(Config.OutputFolderName)
		local name = (oneShot or n == 1) and string.format("oneshot_%02d", startFrame) or "spritesheet"
		local prev = folder:FindFirstChild(name)
		if prev then
			prev:Destroy()
		end
		local part = Export.toMeshPart(sheet, name, folder)
		part:SetAttribute("FrameCount", n)
		part:SetAttribute("Cols", cols)
		part:SetAttribute("Rows", rows)
		part:SetAttribute("CellSize", cellPx)
		setStatus(string.format("Done %s %dx%d", name, sheet.Size.X, sheet.Size.Y))
	end)

	for _, img in frames do
		img:Destroy()
	end
	if effectState then
		EffectCapture.restore(effectState)
	end

	widget.Enabled = wasEnabled
	capturing = false
	oneBtn.Active = true
	allBtn.Active = true
	if orbit then
		CameraOrbit.setShowPivot(orbit, pivotWas)
		orbit.frame = oneShot and orbit.frame or 1
		applyOrbit(true)
	end
	if not ok then
		setStatus("Capture failed: " .. tostring(err))
		warn("[pseudoxd] " .. tostring(err))
	end
end

-- ui
startBtn.MouseButton1Click:Connect(function()
	local ok, err = pcall(startSession)
	if not ok then
		LightingModes.endSession()
		restoreRendering()
		Session.restore(snap)
		snap = nil
		setSessionUi(false)
		setStatus(tostring(err))
		warn("[pseudoxd] " .. tostring(err))
	end
end)
exitBtn.MouseButton1Click:Connect(exitSession)

lightBtn.MouseButton1Click:Connect(function()
	Config.LightingMode = LightingModes.next(Config.LightingMode)
	lightBtn.Text = lightingBtnLabel()
	Config.save(plugin)
	if active then
		LightingModes.apply(Config.LightingMode)
		refreshWarn()
	end
	setStatus(lightingBtnLabel())
end)

bgBtn.MouseButton1Click:Connect(function()
	previewBgIndex = (previewBgIndex % #PREVIEW_BG) + 1
	refreshBgButton()
	if active then
		applyOrbit(true)
	end
	setStatus(bgStatusText())
end)

bgCycleBtn.MouseButton1Click:Connect(function()
	previewCyclePlates = not previewCyclePlates
	refreshBgButton()
	if active and PREVIEW_BG[previewBgIndex].color then
		applyOrbit(true)
	end
	setStatus(bgStatusText())
end)

debugBtn.MouseButton1Click:Connect(function()
	Config.DebugLogs = not Config.DebugLogs
	debugBtn.Text = Config.DebugLogs and "On" or "Off"
	Config.save(plugin)
	print("[pseudoxd] Debug logs", Config.DebugLogs and "On" or "Off")
end)

qualityBox.FocusLost:Connect(commitEditorQuality)
qualityMaxBtn.MouseButton1Click:Connect(function()
	qualityBox.Text = "21"
	commitEditorQuality()
end)

temporalEffectsBtn.MouseButton1Click:Connect(function()
	if Config.EffectCaptureMode == "Freeze" then
		Config.EffectCaptureMode = "Normal"
	elseif Config.EffectCaptureMode == "Normal" then
		Config.EffectCaptureMode = "Disabled"
	else
		Config.EffectCaptureMode = "Freeze"
	end
	refreshEffectCaptureButton()
	Config.save(plugin)
end)

clearSettingsBtn.MouseButton1Click:Connect(function()
	if active then
		setStatus("Exit session first")
		return
	end
	Config.clearAll(plugin)
	refreshKeybinds()
	targetBox.Text = Config.TargetName
	animBox.Text = Config.AnimName
	debugBtn.Text = "Off"
	qualityBox.Text = tostring(Config.EditorQuality)
	refreshEffectCaptureButton()
	lightBtn.Text = lightingBtnLabel()
	previewBgIndex = 1
	previewCyclePlates = true
	refreshBgButton()
	heightBox.Text, pivotBox.Text, depthBox.Text = "0", "0", "0"
	zoomBox.Text = tostring(Config.Distance)
	frameBox.Text, clipBox.Text, animTimeBox.Text = "1", "1", "0"
	notice.Visible = true
	scroll.Visible = false
	setStatus("Settings cleared")
end)

oneBtn.MouseButton1Click:Connect(function()
	task.spawn(captureFrames, true)
end)
allBtn.MouseButton1Click:Connect(function()
	task.spawn(captureFrames, false)
end)
previewBtn.MouseButton1Click:Connect(function()
	if previewing then
		stopPreview()
	else
		startPreview()
	end
end)

lightBtn.Text = lightingBtnLabel()

for _, tb in { heightBox, pivotBox, depthBox, zoomBox, frameBox, clipBox, animTimeBox } do
	tb.Focused:Connect(function()
		focusedFramingBox = tb
	end)
	tb.FocusLost:Connect(function()
		if syncingBoxes then
			return
		end
		if focusedFramingBox == tb then
			focusedFramingBox = nil
		end
		if active then
			commitFramingBox(tb)
		end
	end)
end

targetBox.FocusLost:Connect(function()
	if not active then
		readSettingsFromUI()
	end
end)
animBox.FocusLost:Connect(function()
	if not active then
		readSettingsFromUI()
	end
end)

toggleBtn.Click:Connect(function()
	widget.Enabled = not widget.Enabled
	if widget.Enabled then
		plugin:Activate(true)
		refreshWarn()
	end
end)

-- keys
local HOLD_ACTIONS = {
	HeightUp = true,
	HeightDown = true,
	PivotLeft = true,
	PivotRight = true,
	DepthBack = true,
	DepthForward = true,
	ZoomIn = true,
	ZoomOut = true,
	AnimBack = true,
	AnimForward = true,
	FrameBack = true,
	FrameForward = true,
}

stepHold = function(action)
	if not orbit then
		return
	end
	if action == "HeightUp" then
		orbit.height = math.min(orbit.height + Config.HeightStep, Config.HeightMax)
	elseif action == "HeightDown" then
		orbit.height = math.max(orbit.height - Config.HeightStep, Config.HeightMin)
	elseif action == "PivotLeft" then
		orbit.pivot = math.max(orbit.pivot - Config.PivotStep, Config.PivotMin)
	elseif action == "PivotRight" then
		orbit.pivot = math.min(orbit.pivot + Config.PivotStep, Config.PivotMax)
	elseif action == "DepthBack" then
		orbit.depth = math.max(orbit.depth - Config.PivotStep, Config.DepthMin)
	elseif action == "DepthForward" then
		orbit.depth = math.min(orbit.depth + Config.PivotStep, Config.DepthMax)
	elseif action == "ZoomIn" then
		orbit.distance = math.max(orbit.distance - Config.ZoomStep, Config.ZoomMin)
	elseif action == "ZoomOut" then
		orbit.distance = math.min(orbit.distance + Config.ZoomStep, Config.ZoomMax)
	elseif action == "AnimBack" and pose then
		PoseAnimation.nudgeTime(pose, -Config.AnimStep)
	elseif action == "AnimForward" and pose then
		PoseAnimation.nudgeTime(pose, Config.AnimStep)
	elseif action == "FrameBack" then
		CameraOrbit.nudgeAngle(orbit, -1)
	elseif action == "FrameForward" then
		CameraOrbit.nudgeAngle(orbit, 1)
	end
end

local function step(action)
	if not orbit then
		return
	end
	if action == "Flip" then
		CameraOrbit.flip(orbit)
	elseif HOLD_ACTIONS[action] then
		stepHold(action)
	elseif action == "ClipBack" and pose then
		PoseAnimation.setSequence(pose, pose.index - 1)
	elseif action == "ClipForward" and pose then
		PoseAnimation.setSequence(pose, pose.index + 1)
	elseif action == "TogglePivot" then
		CameraOrbit.togglePivot(orbit)
		setStatus(orbit.showPivot and "Pivot ON" or "Pivot OFF")
		return
	elseif action == "Preview" then
		if previewing then
			stopPreview()
		else
			startPreview()
		end
		return
	elseif action == "Pause" then
		if previewing then
			paused = not paused
		end
		return
	elseif action == "CaptureAll" then
		task.spawn(captureFrames, false)
		return
	elseif action == "CaptureOne" then
		task.spawn(captureFrames, true)
		return
	else
		return
	end
	applyOrbit(true)
end

startCamLock = function()
	if camLockConn then
		camLockConn:Disconnect()
	end
	holdAccum = 0
	camLockConn = RunService.RenderStepped:Connect(function(dt)
		if not active or not orbit or capturing then
			return
		end
		applyOrbit(false)
		if focusedFramingBox or previewing then
			return
		end
		local any = false
		for action in keyDown do
			if HOLD_ACTIONS[action] then
				any = true
				break
			end
		end
		if not any then
			holdAccum = 0
			return
		end
		holdAccum += dt
		local moved = false
		while holdAccum >= HOLD_INTERVAL do
			holdAccum -= HOLD_INTERVAL
			for action in keyDown do
				if HOLD_ACTIONS[action] then
					stepHold(action)
					moved = true
				end
			end
		end
		if moved then
			syncFramingBoxes()
		end
	end)
end

stopCamLock = function()
	if camLockConn then
		camLockConn:Disconnect()
		camLockConn = nil
	end
	holdAccum = 0
	table.clear(keyDown)
end

UIS.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	local code = input.KeyCode
	if capturing or not active or focusedFramingBox then
		return
	end
	local action = actionForKey[code]
	if not action or keyDown[action] then
		return
	end
	keyDown[action] = true
	if previewing and action ~= "Preview" and action ~= "Pause" then
		return
	end
	step(action)
end)

UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Keyboard then
		local action = actionForKey[input.KeyCode]
		if action then
			keyDown[action] = nil
		end
	end
end)

plugin.Unloading:Connect(function()
	if active then
		exitSession()
	end
	Config.save(plugin)
end)

refreshWarn()
Config.log(nil, "loaded")
task.spawn(function()
	local ok, body = pcall(HttpService.GetAsync, HttpService, "https://bin.t7ru.link/fol/xdver.json", true)
	if not ok then
		Config.log("version", "check failed", body)
		return
	end
	local remote = tonumber(HttpService:JSONDecode(body).version)
	local localVer = tonumber(Config.Version)
	Config.log("version", "local", Config.Version, "remote", remote)
	if localVer and remote > localVer then
		versionWarn = string.format("Update available (v%d → v%d).", localVer, remote)
		refreshWarn()
	end
end)
