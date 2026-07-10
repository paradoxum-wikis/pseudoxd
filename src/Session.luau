local Session = {}

function Session.findTarget(name)
	local inst = workspace:FindFirstChild(name)
	return (inst and inst:IsA("Model")) and inst or nil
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
		if obj ~= model and obj ~= workspace.Terrain and not obj:IsA("Terrain") and not obj:IsA("Camera") then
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
