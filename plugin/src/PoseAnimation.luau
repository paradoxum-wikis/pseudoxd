local PoseAnimation = {}

local function buildJointMap(model)
	local map = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			map[d.Name] = d
		elseif d:IsA("Motor6D") and d.Part1 then
			map[d.Part1.Name] = d
		end
	end
	return map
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
		jointMap = buildJointMap(model),
		scale = model:IsA("Model") and model:GetScale() or 1,
		index = 1,
		time = 0,
		keyframes = {},
	}
	if #sequences > 0 then
		PoseAnimation.setSequence(self, 1)
	end
	return self
end

function PoseAnimation.setSequence(self, index)
	if #self.sequences == 0 then return end
	index = ((index - 1) % #self.sequences) + 1
	self.index = index
	local kfs = self.sequences[index]:GetKeyframes()
	table.sort(kfs, function(a, b) return a.Time < b.Time end)
	self.keyframes = kfs
	self.time = math.clamp(self.time, 0, PoseAnimation.length(self))
	PoseAnimation.apply(self)
end

function PoseAnimation.length(self)
	return #self.keyframes > 0 and self.keyframes[#self.keyframes].Time or 0
end

function PoseAnimation.apply(self)
	local kfs = self.keyframes
	if #kfs == 0 then return end

	local t = self.time
	local prev, next_ = kfs[1], kfs[#kfs]
	for i = 1, #kfs - 1 do
		if t >= kfs[i].Time and t <= kfs[i + 1].Time then
			prev, next_ = kfs[i], kfs[i + 1]
			break
		end
	end

	local alpha = 0
	if next_.Time > prev.Time then
		alpha = (t - prev.Time) / (next_.Time - prev.Time)
	end

	local function collect(kf)
		local m = {}
		local function walk(p)
			m[p.Name] = p
			for _, sub in p:GetSubPoses() do walk(sub) end
		end
		for _, p in kf:GetPoses() do walk(p) end
		return m
	end

	local mapA, mapB = collect(prev), collect(next_)
	local scale = self.scale

	local names = {}
	for n in pairs(mapA) do names[n] = true end
	for n in pairs(mapB) do names[n] = true end

	for name in pairs(names) do
		local joint = self.jointMap[name]
		if joint then
			local a, b = mapA[name], mapB[name]
			local cf = (a and b) and a.CFrame:Lerp(b.CFrame, alpha) or (a and a.CFrame) or b.CFrame
			joint.Transform = CFrame.new(cf.Position * scale) * (cf - cf.Position)
		end
	end
end

function PoseAnimation.setTime(self, t)
	self.time = math.clamp(t, 0, PoseAnimation.length(self))
	PoseAnimation.apply(self)
end

function PoseAnimation.nudgeTime(self, delta)
	PoseAnimation.setTime(self, self.time + delta)
end

function PoseAnimation.destroy(self)
	for _, joint in pairs(self.jointMap) do
		if joint.Parent then
			joint.Transform = CFrame.identity
		end
	end
end

return PoseAnimation
