local CameraOrbit = {}

function CameraOrbit.computeCenter(model)
	local minY, maxY = math.huge, -math.huge
	local minX, maxX = math.huge, -math.huge
	local minZ, maxZ = math.huge, -math.huge
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local p, s = part.Position, part.Size
			minY, maxY = math.min(minY, p.Y - s.Y / 2), math.max(maxY, p.Y + s.Y / 2)
			minX, maxX = math.min(minX, p.X - s.X / 2), math.max(maxX, p.X + s.X / 2)
			minZ, maxZ = math.min(minZ, p.Z - s.Z / 2), math.max(maxZ, p.Z + s.Z / 2)
		end
	end
	return Vector3.new((minX + maxX) / 2, (minY + maxY) / 2, (minZ + maxZ) / 2),
		math.max(maxY - minY, maxX - minX, maxZ - minZ)
end

function CameraOrbit.getFrontAngle(rootPart)
	if not rootPart then
		return 0
	end
	return math.atan2(rootPart.CFrame.LookVector.X, rootPart.CFrame.LookVector.Z)
end

local function makePivotMarker()
	local part = Instance.new("Part")
	part.Name = "pseudoxd_pivot"
	part.Size = Vector3.new(0.1, 0.1, 0.1)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = workspace

	local billboard = Instance.new("BillboardGui")
	billboard.AlwaysOnTop = true
	billboard.Size = UDim2.fromOffset(18, 18)
	billboard.LightInfluence = 0
	billboard.Parent = part

	local dot = Instance.new("Frame")
	dot.Size = UDim2.fromScale(1, 1)
	dot.BackgroundColor3 = Color3.fromHex("ffff75")
	dot.Parent = billboard
	Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

	local ring = Instance.new("UIStroke")
	ring.Color = Color3.fromRGB(0, 0, 0)
	ring.Thickness = 1.5
	ring.Parent = dot

	return part, billboard
end

function CameraOrbit.new(model, config)
	local center, extent = CameraOrbit.computeCenter(model)
	local root = model.PrimaryPart
		or model:FindFirstChild("HumanoidRootPart")
		or model:FindFirstChildWhichIsA("BasePart")

	local marker, billboard = makePivotMarker()

	local self = {
		model = model,
		center = center,
		root = root,
		angle0 = CameraOrbit.getFrontAngle(root),
		height = 0,
		pivot = 0,
		depth = 0,
		distance = config.Distance,
		frame = 1,
		rotations = config.Rotations,
		config = config,
		pivotPart = marker,
		pivotBillboard = billboard,
		showPivot = true,
	}

	if config.AutoRotate and root then
		local pivot = model:GetPivot()
		model:PivotTo(CFrame.new(pivot.Position) * CFrame.fromEulerAnglesYXZ(0, -self.angle0, 0))
		self.angle0 = CameraOrbit.getFrontAngle(root)
		self.center = CameraOrbit.computeCenter(model)
	end

	local fov = math.deg(2 * math.atan((extent * 0.6) / config.Distance))
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = fov
	self.camera = cam
	self.fov = fov

	return self
end

function CameraOrbit.destroy(self)
	if self.pivotPart then
		self.pivotPart:Destroy()
		self.pivotPart = nil
	end
end

function CameraOrbit.lookAt(self)
	local a = self.angle0
	local right = Vector3.new(math.cos(a), 0, -math.sin(a))
	local forward = Vector3.new(math.sin(a), 0, math.cos(a))
	return self.center + right * self.pivot + forward * self.depth + Vector3.new(0, self.height, 0)
end

function CameraOrbit.setFrame(self, i, backdrop)
	self.frame = i
	local lookAt = CameraOrbit.lookAt(self)
	local angle = math.rad((i - 1) * (360 / self.rotations)) + self.angle0
	local camPos = lookAt + Vector3.new(math.sin(angle) * self.distance, 0, math.cos(angle) * self.distance)
	if self.camera.CameraType ~= Enum.CameraType.Scriptable then
		self.camera.CameraType = Enum.CameraType.Scriptable
	end
	local camCF = CFrame.lookAt(camPos, lookAt)
	self.camera.CFrame = camCF
	if backdrop then
		local dist = self.config.BackdropDistance or 100
		local planePos = lookAt + camCF.LookVector * dist
		backdrop.CFrame = CFrame.lookAt(planePos, camPos)
	end
	if self.pivotPart then
		self.pivotPart.CFrame = CFrame.new(lookAt)
	end
	-- cam lock calls setFrame every frame
	if self.pivotBillboard then
		self.pivotBillboard.Enabled = self.showPivot
	end
end

function CameraOrbit.setShowPivot(self, on)
	self.showPivot = on
	if self.pivotBillboard then
		self.pivotBillboard.Enabled = on
	end
end

function CameraOrbit.togglePivot(self)
	CameraOrbit.setShowPivot(self, not self.showPivot)
end

function CameraOrbit.flip(self)
	local pivot = self.model:GetPivot()
	self.model:PivotTo(pivot * CFrame.fromEulerAnglesYXZ(0, math.pi, 0))
	self.angle0 = CameraOrbit.getFrontAngle(self.root)
end

function CameraOrbit.nudgeAngle(self, dir)
	self.angle0 += dir * math.pi * 2 / self.rotations
end

return CameraOrbit
