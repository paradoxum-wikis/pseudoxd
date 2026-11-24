local Session = {}

local function asModel(inst: Instance?): Model?
	if not inst then
		return nil
	end
	if inst:IsA("Model") then
		return inst
	end
	if inst:IsA("Folder") then
		return inst:FindFirstChildWhichIsA("Model")
	end
	return nil
end

function Session.findTarget(nameOrInst)
	if typeof(nameOrInst) == "Instance" then
		return asModel(nameOrInst)
	end

	if type(nameOrInst) ~= "string" or nameOrInst == "" then
		return nil
	end

	local inst = asModel(workspace:FindFirstChild(nameOrInst))
	if inst then
		return inst
	end

	local current: Instance? = workspace
	for part in string.gmatch(nameOrInst, "[^./\\]+") do
		if current then
			current = current:FindFirstChild(part)
		end
	end
	inst = asModel(current)
	if inst then
		return inst
	end

	return asModel(workspace:FindFirstChild(nameOrInst, true))
end

local function isPoseConstraint(d)
	return d:IsA("AlignPosition")
		or d:IsA("AlignOrientation")
		or d:IsA("BodyPosition")
		or d:IsA("BodyGyro")
end

function Session.preparePose(model, pose)
	local roots = {}
	local function addRoot(rig)
		local rp = rig.PrimaryPart
			or rig:FindFirstChild("HumanoidRootPart")
			or rig:FindFirstChildWhichIsA("BasePart")
		if rp then
			roots[rp] = true
		end
	end
	addRoot(model)
	if pose then
		for _, info in pose.rigList do
			addRoot(info.rig)
		end
	end
	local unanchored, constraints = 0, 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local shouldAnchor = roots[d] == true
			if d.Anchored ~= shouldAnchor then
				if not shouldAnchor then
					unanchored += 1
				end
				d.Anchored = shouldAnchor
			end
		elseif isPoseConstraint(d) and d.Enabled then
			d.Enabled = false
			constraints += 1
		end
	end
	return unanchored, constraints
end

function Session.snapshot(model)
	local cam = workspace.CurrentCamera
	local joints, anchored, constraints, parked = {}, {}, {}, {}

	for _, d in model:GetDescendants() do
		if d:IsA("Bone") or d:IsA("Motor6D") then
			joints[d] = d.Transform
		elseif d:IsA("BasePart") then
			anchored[d] = d.Anchored
		elseif isPoseConstraint(d) then
			constraints[d] = d.Enabled
		end
	end

	for _, obj in workspace:GetChildren() do
		if
			obj ~= model
			and not model:IsDescendantOf(obj)
			and obj ~= workspace.Terrain
			and not obj:IsA("Terrain")
			and not obj:IsA("Camera")
		then
			table.insert(parked, { inst = obj, parent = obj.Parent })
			obj.Parent = nil
		end
	end

	return {
		model = model,
		modelPivot = model:GetPivot(),
		joints = joints,
		anchored = anchored,
		constraints = constraints,
		camType = cam.CameraType,
		camFov = cam.FieldOfView,
		camCFrame = cam.CFrame,
		workspaceParked = parked,
	}
end

function Session.restore(snap)
	if not snap then
		return
	end
	if snap.model and snap.model.Parent then
		snap.model:PivotTo(snap.modelPivot)
		for joint, cf in snap.joints do
			if joint.Parent then
				joint.Transform = cf
			end
		end
		for part, was in snap.anchored do
			if part.Parent then
				part.Anchored = was
			end
		end
		if snap.constraints then
			for inst, was in snap.constraints do
				if inst.Parent then
					inst.Enabled = was
				end
			end
		end
	end
	for _, entry in snap.workspaceParked do
		if entry.inst and entry.parent then
			entry.inst.Parent = entry.parent
		end
	end
	local cam = workspace.CurrentCamera
	if cam then
		cam.CameraType = snap.camType
		cam.FieldOfView = snap.camFov
		cam.CFrame = snap.camCFrame
	end
end

return Session
