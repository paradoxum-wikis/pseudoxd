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
		local text = code == Enum.KeyCode.Space and "Space"
			or UIS:GetStringForKeyCode(code, Enum.KeyCodeStringFormat.Abbreviated)
		setKeyChipText(action, text and text ~= "" and text or code.Name)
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

local function sectionHeader(parent, text, order)
	local heading = label(parent, text, order, "header", 12)
	heading.Font = Enum.Font.GothamBold
	return heading
end

local function card(parent, order)
	local f = Instance.new("Frame")
	f.BackgroundColor3 = Color3.new()
	f.BorderSizePixel = 0
	f.Size = UDim2.new(1, 0, 0, 0)
	f.AutomaticSize = Enum.AutomaticSize.Y
	f.LayoutOrder = order or 0
	f.Parent = parent
	Instance.new("UICorner", f).CornerRadius = UDim.new(0, 6)
	strokeBorder(f)
	bindTheme(f, "BackgroundColor3", Enum.StudioStyleGuideColor.CategoryItem)
	pad(f, 10)
	list(f, 6)
	return f
end

local function button(parent, text, order, primary)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, 32)
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 13
	b.Text = text
	b.LayoutOrder = order or 0
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	strokeBorder(b, Enum.StudioStyleGuideColor.ButtonBorder)
	bindTheme(b, "BackgroundColor3", primary and Enum.StudioStyleGuideColor.MainButton or Enum.StudioStyleGuideColor.Button)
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
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Padding = UDim.new(0, 4)
	l.VerticalAlignment = Enum.VerticalAlignment.Center
	l.Parent = f
	return f
end

local function rightControls(parent)
	local controls = Instance.new("Frame")
	controls.BackgroundTransparency = 1
	controls.Size = UDim2.new(0, 0, 1, 0)
	controls.LayoutOrder = 1
	controls.Parent = parent
	local flex = Instance.new("UIFlexItem")
	flex.FlexMode = Enum.UIFlexMode.Fill
	flex.Parent = controls
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 4)
	layout.Parent = controls
	return controls, layout
end

local function textBox(parent, text, width, order)
	local tb = Instance.new("TextBox")
	tb.Size = UDim2.new(0, width or 64, 0, 24)
	tb.Font = Enum.Font.Gotham
	tb.TextSize = 13
	tb.ClearTextOnFocus = false
	tb.Text = text
	tb.LayoutOrder = order or 0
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

local function smallBtn(parent, text, width, order)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0, width or 28, 0, 24)
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 12
	b.Text = text
	b.LayoutOrder = order or 0
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
	strokeBorder(b, Enum.StudioStyleGuideColor.ButtonBorder)
	bindTheme(b, "BackgroundColor3", Enum.StudioStyleGuideColor.Button)
	bindTheme(b, "TextColor3", Enum.StudioStyleGuideColor.ButtonText)
	return b
end

local function setSelectedStyle(button, selected)
	local theme = Studio.Theme
	button.BackgroundColor3 = theme:GetColor(
		selected and Enum.StudioStyleGuideColor.MainButton or Enum.StudioStyleGuideColor.Button
	)
	button.TextColor3 = theme:GetColor(Enum.StudioStyleGuideColor.ButtonText)
	local border = button:FindFirstChildOfClass("UIStroke")
	if border then
		border.Color = theme:GetColor(Enum.StudioStyleGuideColor.ButtonBorder)
		border.Thickness = selected and 2 or 1
	end
end

local function trackKeyChip(action, chip)
	local chips = keyChips[action]
	if chips then
		table.insert(chips, chip)
	else
		keyChips[action] = { chip }
	end
end

local function keyChip(parent, action, order)
	local chip = Instance.new("TextLabel")
	chip.Size = UDim2.fromOffset(0, 20)
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.Font = Enum.Font.GothamMedium
	chip.TextSize = 11
	chip.Text = Config.Keybinds[action]
	chip.LayoutOrder = order or 0
	chip.Parent = parent
	Instance.new("UICorner", chip).CornerRadius = UDim.new(0, 3)
	strokeBorder(chip, Enum.StudioStyleGuideColor.ButtonBorder)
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
	local controls = rightControls(r)
	local tb = textBox(controls, "", 72, 0)
	for index, action in actions do
		keyChip(controls, action, index)
	end
	return tb
end

local function actionButton(parent, text, action, order, primary)
	local r = row(parent, order)
	r.Size = UDim2.new(1, 0, 0, 32)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0, 0, 0, 32)
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 13
	b.Text = text
	b.LayoutOrder = 0
	b.Parent = r
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	strokeBorder(b, Enum.StudioStyleGuideColor.ButtonBorder)
	bindTheme(b, "BackgroundColor3", primary and Enum.StudioStyleGuideColor.MainButton or Enum.StudioStyleGuideColor.Button)
	bindTheme(b, "TextColor3", Enum.StudioStyleGuideColor.ButtonText)
	local flex = Instance.new("UIFlexItem")
	flex.FlexMode = Enum.UIFlexMode.Fill
	flex.Parent = b
	keyChip(r, action, 1)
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
pad(scroll, 12)
list(scroll, 8)

local headerCard = card(scroll, 0)
local titleRow = row(headerCard, 0)
titleRow.Size = UDim2.new(1, 0, 0, 24)
titleRow:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 2)
local title = label(titleRow, "pseudoxd", 0, "main", 18)
title.Size = UDim2.new(0, 0, 1, 0)
title.AutomaticSize = Enum.AutomaticSize.X
title.TextWrapped = false
title.TextYAlignment = Enum.TextYAlignment.Bottom
title.Font = Enum.Font.GothamBold
local versionLbl = label(titleRow, "(v" .. tostring(Config.Version) .. ")", 1, "dim", 12)
versionLbl.Size = UDim2.new(0, 0, 1, 0)
versionLbl.AutomaticSize = Enum.AutomaticSize.X
versionLbl.TextWrapped = false
versionLbl.TextYAlignment = Enum.TextYAlignment.Bottom

local sessionLbl = label(headerCard, "Session: idle", 1, "dim")
local statusLbl = label(headerCard, "Ready", 2, "dim", 12)
local warnLbl = label(headerCard, "", 3, "warn", 12)
warnLbl.Visible = false

local function setStatus(msg)
	statusLbl.Text = msg
end

local setupCard = card(scroll, 1)
sectionHeader(setupCard, "Setup", 0)

local modeRow = row(setupCard, 1)
label(modeRow, "Target mode", 0, "main").Size = UDim2.new(0, 100, 1, 0)
local modeFrame = rightControls(modeRow)
local autoModeBtn = smallBtn(modeFrame, "Auto", 54, 0)
autoModeBtn.Size = UDim2.new(0, 54, 0, 24)
autoModeBtn.TextSize = 11
local classicModeBtn = smallBtn(modeFrame, "Classic", 54, 1)
classicModeBtn.Size = UDim2.new(0, 54, 0, 24)
classicModeBtn.TextSize = 11

-- AUTO MODE CONTAINER
local autoSection = Instance.new("Frame")
autoSection.BackgroundTransparency = 1
autoSection.Size = UDim2.new(1, 0, 0, 0)
autoSection.AutomaticSize = Enum.AutomaticSize.Y
autoSection.LayoutOrder = 2
autoSection.Parent = setupCard
list(autoSection, 4)

local autoTargetRow = row(autoSection, 0)
label(autoTargetRow, "Target", 0, "main").Size = UDim2.new(0, 100, 1, 0)
local autoTargetControls = rightControls(autoTargetRow)
local targetPickBtn = smallBtn(autoTargetControls, "None (select in Explorer)", 114, 0)
targetPickBtn.TextSize = 11
targetPickBtn.TextTruncate = Enum.TextTruncate.AtEnd
local flexTarget = Instance.new("UIFlexItem")
flexTarget.FlexMode = Enum.UIFlexMode.Fill
flexTarget.Parent = targetPickBtn
local autoPickTargetBtn = smallBtn(autoTargetControls, "Pick", 42, 1)
autoPickTargetBtn.TextSize = 11

local autoAnimRow = row(autoSection, 1)
label(autoAnimRow, "Animation", 0, "main").Size = UDim2.new(0, 100, 1, 0)
local autoAnimControls = rightControls(autoAnimRow)
local animPickBtn = smallBtn(autoAnimControls, "None (select in Explorer)", 114, 0)
animPickBtn.TextSize = 11
animPickBtn.TextTruncate = Enum.TextTruncate.AtEnd
local flexAnim = Instance.new("UIFlexItem")
flexAnim.FlexMode = Enum.UIFlexMode.Fill
flexAnim.Parent = animPickBtn
local autoPickAnimBtn = smallBtn(autoAnimControls, "Pick", 42, 1)
autoPickAnimBtn.TextSize = 11

-- CLASSIC MODE CONTAINER
local classicSection = Instance.new("Frame")
classicSection.BackgroundTransparency = 1
classicSection.Size = UDim2.new(1, 0, 0, 0)
classicSection.AutomaticSize = Enum.AutomaticSize.Y
classicSection.LayoutOrder = 3
classicSection.Parent = setupCard
list(classicSection, 4)

local nameRow = row(classicSection, 0)
label(nameRow, "Target model", 0, "main").Size = UDim2.new(0, 100, 1, 0)
local targetBox = textBox(rightControls(nameRow), Config.TargetName, 160)

local animNameRow = row(classicSection, 1)
label(animNameRow, "Anim name", 0, "main").Size = UDim2.new(0, 100, 1, 0)
local animBox = textBox(rightControls(animNameRow), Config.AnimName, 160)

local startBtn = button(setupCard, "Start session", 4, true)
local exitBtn = button(setupCard, "Exit session", 5)
exitBtn.Visible = false

local detectedTarget = nil
local detectedClip = nil

local function findClipInstance(m, clipName)
	if not m or not m:IsA("Model") then
		return nil
	end
	local nested = {}
	for _, c in m:GetChildren() do
		if c:IsA("AnimationClip") and (clipName == "" or c.Name == clipName) then
			return c
		elseif c:IsA("Model") then
			table.insert(nested, c)
		end
	end
	for _, child in nested do
		local found = findClipInstance(child, clipName)
		if found then
			return found
		end
	end
	return nil
end

local function modelFromSelection(sel)
	if not sel then
		return nil
	end
	for _, item in sel do
		if item:IsA("Model") then
			return item
		elseif item:IsA("Folder") then
			local m = item:FindFirstChildWhichIsA("Model")
			if m then
				return m
			end
		end
	end
	return nil
end

local function clipFromSelection(sel)
	if not sel then
		return nil
	end
	for _, item in sel do
		if item:IsA("AnimationClip") then
			return item
		end
	end
	return nil
end

local function updateAutoUI()
	if detectedTarget then
		targetPickBtn.Text = detectedTarget.Name
		Config.TargetName = detectedTarget.Name
	else
		targetPickBtn.Text = "None (select in Explorer)"
	end

	if detectedClip and detectedClip.Parent then
		animPickBtn.Text = detectedClip.Name
		Config.AnimName = detectedClip.Name
	elseif Config.AnimName ~= "" and Config.AnimName ~= "Animation" then
		animPickBtn.Text = Config.AnimName
	else
		animPickBtn.Text = "None (select in Explorer)"
	end
end

local function setAutoTarget(m)
	detectedTarget = m
	if m then
		if not detectedClip or not detectedClip.Parent or not detectedClip:IsDescendantOf(m) then
			detectedClip = findClipInstance(m, Config.AnimName) or findClipInstance(m, "")
			if detectedClip then
				Config.AnimName = detectedClip.Name
			end
		end
	end
	updateAutoUI()
end

local function setAutoClip(clip)
	detectedClip = clip
	if clip then
		Config.AnimName = clip.Name
		if not detectedTarget or not clip:IsDescendantOf(detectedTarget) then
			local m = clip:FindFirstAncestorWhichIsA("Model")
			if m then
				local top = m
				while top.Parent and top.Parent:IsA("Model") do
					top = top.Parent
				end
				detectedTarget = top
			end
		end
	end
	updateAutoUI()
end

local function refreshTargetMode()
	local isClassic = Config.TargetMode == "Classic"
	setSelectedStyle(autoModeBtn, not isClassic)
	setSelectedStyle(classicModeBtn, isClassic)
	autoSection.Visible = not isClassic
	classicSection.Visible = isClassic
	if not isClassic and not detectedTarget then
		local found = modelFromSelection(game:GetService("Selection"):Get())
		if not found and Config.TargetName ~= "" then
			found = Session.findTarget(Config.TargetName)
		end
		setAutoTarget(found)
	end
end

autoModeBtn.MouseButton1Click:Connect(function()
	if active then
		return
	end
	Config.TargetMode = "Auto"
	refreshTargetMode()
	Config.save(plugin)
end)

classicModeBtn.MouseButton1Click:Connect(function()
	if active then
		return
	end
	Config.TargetMode = "Classic"
	refreshTargetMode()
	Config.save(plugin)
end)

targetPickBtn.MouseButton1Click:Connect(function()
	if detectedTarget and detectedTarget.Parent then
		game:GetService("Selection"):Set({ detectedTarget })
	end
end)

animPickBtn.MouseButton1Click:Connect(function()
	if detectedClip and detectedClip.Parent then
		game:GetService("Selection"):Set({ detectedClip })
	elseif detectedTarget then
		local clip = findClipInstance(detectedTarget, Config.AnimName) or findClipInstance(detectedTarget, "")
		if clip then
			detectedClip = clip
			game:GetService("Selection"):Set({ clip })
			updateAutoUI()
		end
	end
end)

autoPickTargetBtn.MouseButton1Click:Connect(function()
	if active then
		return
	end
	local found = modelFromSelection(game:GetService("Selection"):Get())
	if found then
		setAutoTarget(found)
		setStatus("Target: " .. found.Name)
		Config.save(plugin)
	else
		setStatus("Select a Model in Explorer")
	end
end)

autoPickAnimBtn.MouseButton1Click:Connect(function()
	if active then
		return
	end
	local found = clipFromSelection(game:GetService("Selection"):Get())
	if found then
		setAutoClip(found)
		setStatus("Animation: " .. found.Name)
		Config.save(plugin)
	else
		setStatus("Select an Animation in Explorer")
	end
end)

game:GetService("Selection").SelectionChanged:Connect(function()
	if active or Config.TargetMode ~= "Auto" then
		return
	end
	local sel = game:GetService("Selection"):Get()
	local clip = clipFromSelection(sel)
	if clip then
		setAutoClip(clip)
		return
	end
	local m = modelFromSelection(sel)
	if m then
		setAutoTarget(m)
	end
end)

local lightingCard = card(scroll, 2)
sectionHeader(lightingCard, "Lighting", 0)

local lightRow = row(lightingCard, 1)
label(lightRow, "Mode", 0, "main").Size = UDim2.new(0, 48, 1, 0)
local lightModeFrame, lightModeLayout = rightControls(lightRow)
lightModeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
local lightModeButtons = {}

for index, entry in {
	{ mode = "KeepEnvironment", label = "Keep sun" },
	{ mode = "Flat", label = "Flat" },
	{ mode = "AutumnFalling", label = "Autumn" },
} do
	local lightModeBtn = smallBtn(lightModeFrame, entry.label, 0, index)
	lightModeBtn.Size = UDim2.new(0, 0, 0, 24)
	lightModeBtn.TextSize = 11
	local flex = Instance.new("UIFlexItem")
	flex.FlexMode = Enum.UIFlexMode.Fill
	flex.Parent = lightModeBtn
	lightModeButtons[entry.mode] = lightModeBtn
end

local function refreshLightingMode()
	for mode, lightModeBtn in lightModeButtons do
		setSelectedStyle(lightModeBtn, Config.LightingMode == mode)
	end
end

local bgSection = Instance.new("Frame")
bgSection.BackgroundTransparency = 1
bgSection.Size = UDim2.new(1, 0, 0, 0)
bgSection.AutomaticSize = Enum.AutomaticSize.Y
bgSection.LayoutOrder = 2
bgSection.Parent = lightingCard
list(bgSection, 4)

sectionHeader(bgSection, "Background", 0)

local bgRow = row(bgSection, 1)
label(bgRow, "Backdrop", 0, "main").Size = UDim2.new(0, 56, 1, 0)
local backdropModeFrame, backdropModeLayout = rightControls(bgRow)
backdropModeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
local backdropButtons = {}
for index, entry in PREVIEW_BG do
	local backdropBtn = smallBtn(backdropModeFrame, entry.name, 0, index)
	backdropBtn.Size = UDim2.new(0, 0, 0, 24)
	backdropBtn.TextSize = 11
	local flex = Instance.new("UIFlexItem")
	flex.FlexMode = Enum.UIFlexMode.Fill
	flex.Parent = backdropBtn
	backdropButtons[index] = backdropBtn
end

local previewRow = row(bgSection, 2)
label(previewRow, "Preview", 0, "main").Size = UDim2.new(0, 48, 1, 0)
local previewModeFrame, previewModeLayout = rightControls(previewRow)
previewModeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
local previewModeButtons = {}
for index, entry in {
	{ cycle = true, label = "Flash B/W" },
	{ cycle = false, label = "Fixed color" },
} do
	local previewModeBtn = smallBtn(previewModeFrame, entry.label, 0, index)
	previewModeBtn.Size = UDim2.new(0, 0, 0, 24)
	previewModeBtn.TextSize = 11
	local flex = Instance.new("UIFlexItem")
	flex.FlexMode = Enum.UIFlexMode.Fill
	flex.Parent = previewModeBtn
	previewModeButtons[entry.cycle] = previewModeBtn
end

local bgHint = label(bgSection, "", 3, "dim", 11)

local framingCard = card(scroll, 3)
sectionHeader(framingCard, "Framing", 0)

local heightBox = field(framingCard, "Height", { "HeightUp", "HeightDown" }, 1)
local pivotBox = field(framingCard, "Pivot", { "PivotLeft", "PivotRight" }, 2)
local depthBox = field(framingCard, "Depth", { "DepthBack", "DepthForward" }, 3)
local zoomBox = field(framingCard, "Zoom", { "ZoomIn", "ZoomOut" }, 4)
local frameBox = field(framingCard, "Frame", { "FrameBack", "FrameForward" }, 5)
local clipBox = field(framingCard, "Clip", { "ClipBack", "ClipForward" }, 6)
local animTimeBox = field(framingCard, "Animation time", { "AnimBack", "AnimForward" }, 7)
heightBox.Text, pivotBox.Text, depthBox.Text = "0", "0", "0"
zoomBox.Text, frameBox.Text, animTimeBox.Text = tostring(Config.Distance), "1", "0"
clipBox.Text = "1"

local poseLbl = label(framingCard, "Clip name", 8, "dim", 12)

local extraKeys = row(framingCard, 9)
label(extraKeys, "Also", 0, "dim").Size = UDim2.new(0, 40, 1, 0)
keyChip(extraKeys, "Flip", 1)
label(extraKeys, "flip", 2, "dim").Size = UDim2.new(0, 28, 1, 0)
keyChip(extraKeys, "TogglePivot", 3)
label(extraKeys, "pivot", 4, "dim").Size = UDim2.new(0, 36, 1, 0)
keyChip(extraKeys, "Pause", 5)
label(extraKeys, "pause", 6, "dim").Size = UDim2.new(0, 40, 1, 0)

local captureCard = card(scroll, 4)
sectionHeader(captureCard, "Capture", 0)

local allBtn = actionButton(captureCard, "Capture all", "CaptureAll", 1, true)
local oneBtn = actionButton(captureCard, "Capture one", "CaptureOne", 2)
local previewBtn = actionButton(captureCard, "Preview", "Preview", 3)

local settingsCard = card(scroll, 5)
sectionHeader(settingsCard, "Settings", 0)

local debugRow = row(settingsCard, 1)
label(debugRow, "Debug logs", 0, "main").Size = UDim2.new(0, 90, 1, 0)
local debugBtn = smallBtn(rightControls(debugRow), Config.DebugLogs and "On" or "Off", 64)

local function refreshDebugButton()
	debugBtn.Text = Config.DebugLogs and "On" or "Off"
	setSelectedStyle(debugBtn, Config.DebugLogs)
end

local qualityRow = row(settingsCard, 2)
label(qualityRow, "Editor quality", 0, "main").Size = UDim2.new(0, 90, 1, 0)
local qualityControls = rightControls(qualityRow)
local qualityBox = textBox(qualityControls, tostring(Config.EditorQuality), 40, 0)
local qualityMaxBtn = smallBtn(qualityControls, "Max", 48, 1)

local temporalEffectsRow = row(settingsCard, 3)
label(temporalEffectsRow, "Effects", 0, "main").Size = UDim2.new(0, 90, 1, 0)
local effectModeFrame, effectModeLayout = rightControls(temporalEffectsRow)
effectModeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
local effectModeButtons = {}

local function refreshEffectCaptureMode()
	for mode, effectBtn in effectModeButtons do
		setSelectedStyle(effectBtn, Config.EffectCaptureMode == mode)
	end
end

local function setEffectCaptureMode(mode)
	if Config.EffectCaptureMode == mode then
		return
	end
	Config.EffectCaptureMode = mode
	refreshEffectCaptureMode()
	Config.save(plugin)
end

for index, entry in {
	{ mode = "Freeze", label = "Frozen" },
	{ mode = "Normal", label = "Normal" },
	{ mode = "Disabled", label = "Disabled" },
} do
	local effectBtn = smallBtn(effectModeFrame, entry.label, 0, index)
	effectBtn.Size = UDim2.new(0, 0, 0, 24)
	local flex = Instance.new("UIFlexItem")
	flex.FlexMode = Enum.UIFlexMode.Fill
	flex.Parent = effectBtn
	effectBtn.MouseButton1Click:Connect(function()
		setEffectCaptureMode(entry.mode)
	end)
	effectModeButtons[entry.mode] = effectBtn
end

local keybindBtn = button(settingsCard, "Keyboard shortcuts", 4)
local clearSettingsBtn = button(settingsCard, "Clear all settings", 5)

local keybindCard = card(scroll, 6)
sectionHeader(keybindCard, "Keyboard shortcuts", 0)
label(keybindCard, "Click a binding, then press a key. Press Esc to cancel.", 1, "dim", 11)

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
	local bindingRow = row(keybindCard, i + 1)
	label(bindingRow, binding[1], 0, "main").Size = UDim2.new(0, 170, 1, 0)
	keybindButton(rightControls(bindingRow), binding[2])
end
refreshKeybinds()
keybindCard.Visible = false

local function refreshKeybindButton()
	setSelectedStyle(keybindBtn, keybindCard.Visible)
end

keybindBtn.MouseButton1Click:Connect(function()
	keybindCard.Visible = not keybindCard.Visible
	refreshKeybindButton()
	if not keybindCard.Visible then
		keyCapture:ReleaseFocus()
	end
end)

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

local acceptBtn = button(notice, "I understand", 3, true)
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
	previewRow.Visible = not off
	for index, backdropBtn in backdropButtons do
		setSelectedStyle(backdropBtn, index == previewBgIndex)
	end
	for cycle, previewModeBtn in previewModeButtons do
		setSelectedStyle(previewModeBtn, not off and cycle == previewCyclePlates)
	end
	if off then
		bgHint.Text = "No backdrop selected."
	else
		if previewCyclePlates then
			bgHint.Text = string.format(
				"%s while framing, preview flashes B/W each frame.",
				entry.name
			)
		else
			bgHint.Text = string.format(
				"%s backdrop for framing and preview.",
				entry.name
			)
		end
	end
end

local function refreshPreviewButton()
	previewBtn.Text = previewing and "Stop preview" or "Preview"
	setSelectedStyle(previewBtn, previewing)
end

local function bgStatusText()
	local entry = PREVIEW_BG[previewBgIndex]
	if entry.color == nil then
		return "Backdrop Off, no background"
	end
	if previewCyclePlates then
		return string.format("Backdrop %s, preview flashes B/W", entry.name)
	end
	return string.format("Backdrop %s, fixed on preview", entry.name)
end

local function refreshControlStates()
	refreshTargetMode()
	refreshLightingMode()
	refreshBgButton()
	refreshDebugButton()
	refreshEffectCaptureMode()
	refreshKeybindButton()
	refreshPreviewButton()
end

applyTheme()
refreshControlStates()
Studio.ThemeChanged:Connect(function()
	applyTheme()
	refreshControlStates()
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
	autoModeBtn.Active = not on
	classicModeBtn.Active = not on
	targetPickBtn.Active = not on
	autoPickTargetBtn.Active = not on
	animPickBtn.Active = not on
	autoPickAnimBtn.Active = not on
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
	refreshPreviewButton()
	setStatus("Preview stopped")
end

local function startPreview()
	if not orbit or capturing or not active then
		return
	end
	previewing = true
	paused = false
	refreshPreviewButton()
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
	if Config.TargetMode == "Classic" then
		Config.TargetName = targetBox.Text ~= "" and targetBox.Text or Config.TargetName
		Config.AnimName = animBox.Text ~= "" and animBox.Text or Config.AnimName
		targetBox.Text = Config.TargetName
		animBox.Text = Config.AnimName
	end
	Config.save(plugin)
end

local function exitSession()
	if capturing then
		setStatus("Wait for capture to finish")
		return
	end
	stopCamLock()
	stopPreview()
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
	local isClassic = Config.TargetMode == "Classic"

	local model
	if not isClassic and detectedTarget and detectedTarget.Parent then
		model = detectedTarget
	else
		model = Session.findTarget(Config.TargetName)
	end
	if not model then
		local msg = isClassic and ("No Workspace." .. Config.TargetName) or "Select a Model in Explorer"
		setStatus(msg)
		warn("[pseudoxd] " .. msg)
		return
	end

	Config.log(
		"session",
		"start",
		model:GetFullName(),
		"animName=" .. Config.AnimName,
		"mode=" .. tostring(Config.TargetMode)
	)

	snap = Session.snapshot(model)
	target = model

	renderingSnap = snapshotRendering()
	applyEditorQuality()

	LightingModes.beginSession()
	LightingModes.apply(Config.LightingMode)

	orbit = CameraOrbit.new(model, Config)
	local seqs, rigs = PoseAnimation.listSequences(model, Config.AnimName, isClassic)
	pose = PoseAnimation.new(model, seqs, rigs)
	local unanchored, loosened = Session.preparePose(model, pose)

	setSessionUi(true)
	refreshWarn()
	refreshBgButton()
	applyOrbit(true)
	startCamLock()
	plugin:Activate(true)
	local extra = ""
	if unanchored > 0 then
		extra ..= ", unanchored " .. unanchored
	end
	if loosened > 0 then
		extra ..= ", freed " .. loosened .. " aligns"
	end
	if #seqs == 0 then
		setStatus(string.format("Started (0 clips named '%s'%s)", Config.AnimName, extra))
	else
		local rigCount = pose and #pose.rigList or 1
		if isClassic or rigCount <= 1 then
			setStatus(string.format("Started (%d clip%s%s%s)", #seqs, #seqs == 1 and "" or "s", isClassic and " [Classic]" or "", extra))
		else
			setStatus(string.format("Started (%d rigs, %d clip%s%s)", rigCount, #seqs, #seqs == 1 and "" or "s", extra))
		end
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

local function setLightingMode(mode)
	if Config.LightingMode == mode then
		return
	end
	Config.LightingMode = mode
	refreshLightingMode()
	Config.save(plugin)
	if active then
		LightingModes.apply(Config.LightingMode)
		refreshWarn()
	end
	setStatus(LightingModes.label(Config.LightingMode))
end

for mode, lightModeBtn in lightModeButtons do
	local selectedMode = mode
	lightModeBtn.MouseButton1Click:Connect(function()
		setLightingMode(selectedMode)
	end)
end

local function refreshBackdropStatus()
	refreshBgButton()
	setStatus(bgStatusText())
end

for index, backdropBtn in backdropButtons do
	local selectedIndex = index
	backdropBtn.MouseButton1Click:Connect(function()
		previewBgIndex = selectedIndex
		refreshBackdropStatus()
		if active then
			applyOrbit(true)
		end
	end)
end

for cycle, previewModeBtn in previewModeButtons do
	local selectedCycle = cycle
	previewModeBtn.MouseButton1Click:Connect(function()
		if previewCyclePlates == selectedCycle then
			return
		end
		previewCyclePlates = selectedCycle
		refreshBackdropStatus()
		if active and PREVIEW_BG[previewBgIndex].color then
			applyOrbit(true)
		end
	end)
end

debugBtn.MouseButton1Click:Connect(function()
	Config.DebugLogs = not Config.DebugLogs
	refreshDebugButton()
	Config.save(plugin)
	print("[pseudoxd] Debug logs", Config.DebugLogs and "On" or "Off")
end)

qualityBox.FocusLost:Connect(commitEditorQuality)
qualityMaxBtn.MouseButton1Click:Connect(function()
	qualityBox.Text = "21"
	commitEditorQuality()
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
	refreshDebugButton()
	qualityBox.Text = tostring(Config.EditorQuality)
	refreshEffectCaptureMode()
	refreshLightingMode()
	refreshTargetMode()
	keybindCard.Visible = false
	refreshKeybindButton()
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
