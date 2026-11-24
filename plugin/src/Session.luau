local Session = {}

function Session.findTarget(nameOrInst)
	if typeof(nameOrInst) == "Instance" then
		if nameOrInst:IsA("Model") then
			return nameOrInst
		elseif nameOrInst:IsA("Folder") then
			local m = nameOrInst:FindFirstChildWhichIsA("Model")
			if m then
				return m
			end
		end
	end

	if type(nameOrInst) ~= "string" or nameOrInst == "" then
		return nil
	end

	-- 1. Direct workspace child
	local inst = workspace:FindFirstChild(nameOrInst)
	if inst then
		if inst:IsA("Model") then
			return inst
		elseif inst:IsA("Folder") then
			local m = inst:FindFirstChildWhichIsA("Model")
			if m then
				return m
			end
		end
	end

	-- 2. Dot-separated path navigation (e.g. "Cursed Horse.Model")
	local current: Instance? = workspace
	for part in string.gmatch(nameOrInst, "[^./\\]+") do
		if current then
			current = current:FindFirstChild(part)
		end
	end
	if current and current:IsA("Model") then
		return current
	elseif current and current:IsA("Folder") then
		local m = current:FindFirstChildWhichIsA("Model")
		if m then
			return m
		end
	end

	-- 3. Recursive search fallback
	local found = workspace:FindFirstChild(nameOrInst, true)
	if found then
		if found:IsA("Model") then
			return found
		elseif found:IsA("Folder") then
			local m = found:FindFirstChildWhichIsA("Model")
			if m then
				return m
			end
		end
	end

	return nil
end

function Session.snapshot(model)
	local cam = workspace.CurrentCamera
	local joints, anchored, parked = {}, {}, {}

	for _, d in model:GetDescendants() do
		if d:IsA("Bone") or d:IsA("Motor6D") then
			joints[d] = d.Transform
		elseif d:IsA("BasePart") then
			anchored[d] = d.Anchored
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
