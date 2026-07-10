local PoseAnimation = {}

local function buildJointMap(model)
	local map = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			if not map[d.Name] then
				map[d.Name] = d
			end
		elseif d:IsA("Motor6D") and d.Part1 and not map[d.Part1.Name] then
			map[d.Part1.Name] = d
		end
	end
	return map
end

local function applyPoseTree(pose, jointMap)
	local joint = jointMap[pose.Name]
	if joint then
		joint.Transform = pose.CFrame
	end
	for _, sub in pose:GetSubPoses() do
		applyPoseTree(sub, jointMap)
	end
end

function PoseAnimation.listSequences(model, animName)
	local list = {}
	for _, child in model:GetChildren() do
		if child:IsA("AnimationClip") and (child.Name == animName or child.Name:match("^" .. animName .. "%d+$")) then
			table.insert(list, child)
		end
	end
	return list
end

function PoseAnimation.new(model, sequences)
	local self = {
		model = model,
		sequences = sequences,
		index = 1,
		time = 0,
		keyframes = {},
		jointMap = buildJointMap(model),
	}
	if #sequences > 0 then
		PoseAnimation.setSequence(self, 1)
	end
	return self
end

function PoseAnimation.setSequence(self, index)
	if #self.sequences == 0 then
		return
	end
	index = ((index - 1) % #self.sequences) + 1
	self.index = index
	local kfs = self.sequences[index]:GetKeyframes()
	table.sort(kfs, function(a, b)
		return a.Time < b.Time
	end)
	self.keyframes = kfs
	self.time = math.clamp(self.time, 0, PoseAnimation.length(self))
	PoseAnimation.apply(self)
end

function PoseAnimation.length(self)
	if #self.keyframes == 0 then
		return 0
	end
	return self.keyframes[#self.keyframes].Time
end

function PoseAnimation.apply(self)
	local kfs = self.keyframes
	if #kfs == 0 then
		return
	end
	local t, best, bestDist = self.time, kfs[1], math.huge
	for _, kf in kfs do
		local d = math.abs(kf.Time - t)
		if d < bestDist then
			best, bestDist = kf, d
		end
	end
	for _, pose in best:GetPoses() do
		applyPoseTree(pose, self.jointMap)
	end
end

function PoseAnimation.setTime(self, t)
	self.time = math.clamp(t, 0, math.max(PoseAnimation.length(self), 0))
	PoseAnimation.apply(self)
end

function PoseAnimation.nudgeTime(self, delta)
	PoseAnimation.setTime(self, self.time + delta)
end

return PoseAnimation
