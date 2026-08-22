local AnimationClipProvider = game:GetService("AnimationClipProvider")

local Config = require(assert(script.Parent):WaitForChild("Config") :: ModuleScript)

local PoseAnimation = {}

local function debugLog(...)
	Config.log("pose", ...)
end

local function nameMatches(name, animName)
	if name == animName then
		return true
	end
	local ok, matched = pcall(string.match, name, "^" .. animName .. "%d+$")
	return ok and matched ~= nil
end

local function resolveAnimator(model)
	local existing = model:FindFirstChildWhichIsA("Animator", true)
	if existing then
		return existing, false, nil
	end

	local humanoid = model:FindFirstChildWhichIsA("Humanoid")
	local parent = humanoid
	local createdController = nil
	if not parent then
		local controller = model:FindFirstChildWhichIsA("AnimationController")
		if not controller then
			controller = Instance.new("AnimationController")
			controller.Name = "pseudoxd_AnimationController"
			controller.Parent = model
			createdController = controller
		end
		parent = controller
	end

	local animator = Instance.new("Animator")
	animator.Name = "pseudoxd_Animator"
	animator.Parent = parent
	return animator, true, createdController
end

function PoseAnimation.listSequences(model, animName)
	local list = {}
	for _, child in model:GetChildren() do
		if child:IsA("AnimationClip") and nameMatches(child.Name, animName) then
			table.insert(list, child)
		end
	end

	if Config.DebugLogs then
		local clips, animations = 0, 0
		for _, d in model:GetDescendants() do
			if d:IsA("AnimationClip") then
				clips += 1
			elseif d:IsA("Animation") then
				animations += 1
			end
		end
		local names = {}
		for _, seq in list do
			table.insert(names, seq.Name)
		end
		debugLog(
			string.format(
				"%s animName=%s clips=%d matched=%d [%s] assetAnims=%d",
				model:GetFullName(),
				tostring(animName),
				clips,
				#list,
				table.concat(names, ", "),
				animations
			)
		)
	end

	if #list == 0 then
		warn(
			"[pseudoxd:pose] 0 clips named '"
				.. tostring(animName)
				.. "' as direct children of "
				.. model:GetFullName()
				.. ". pseudoxd poses KeyframeSequence instances, not Animation asset refs."
		)
	end
	return list
end

local function loadTrack(self, seq)
	if not self.animator then
		warn("[pseudoxd:pose] no Animator on " .. self.model:GetFullName())
		return nil
	end

	local clone = seq:Clone()
	if clone:IsA("KeyframeSequence") then
		clone.Priority = Enum.AnimationPriority.Action
	end
	table.insert(self.clipClones, clone)

	local ok, id = pcall(function()
		return AnimationClipProvider:RegisterAnimationClip(clone)
	end)
	if not ok or type(id) ~= "string" or id == "" then
		warn("[pseudoxd:pose] register failed", seq.ClassName, seq.Name, id)
		return nil
	end

	local anim = Instance.new("Animation")
	anim.Name = seq.Name
	anim.AnimationId = id
	anim.Parent = self.animator
	table.insert(self.animations, anim)

	local loadOk, track = pcall(function()
		return self.animator:LoadAnimation(anim)
	end)
	if not loadOk then
		warn("[pseudoxd:pose] LoadAnimation failed", seq.Name, track)
		return nil
	end
	track.Priority = Enum.AnimationPriority.Action4
	track.Looped = false
	track:Play(0, 1, 0)
	debugLog("loaded", seq.Name, id)
	return track
end

function PoseAnimation.new(model, sequences)
	local animator, createdAnimator, createdController = resolveAnimator(model)
	local self = {
		model = model,
		sequences = sequences,
		index = 1,
		time = 0,
		animator = animator,
		createdAnimator = createdAnimator,
		createdController = createdController,
		tracks = {},
		animations = {},
		clipClones = {},
		track = nil,
		_loggedApply = nil,
	}

	debugLog("animator", animator and animator:GetFullName() or "nil")

	for i, seq in sequences do
		self.tracks[i] = loadTrack(self, seq)
	end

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
	self._loggedApply = nil

	for i, track in self.tracks do
		if track and i ~= index and track.IsPlaying then
			track:Stop(0)
		end
	end
	self.track = self.tracks[index]
	if not self.track then
		warn("[pseudoxd:pose] no loaded track for clip '" .. self.sequences[index].Name .. "'")
		return
	end

	local length = PoseAnimation.length(self)
	debugLog(string.format("clip[%d] %s length=%.3fs", index, self.sequences[index].Name, length))
	self.time = math.clamp(self.time, 0, length)
	PoseAnimation.apply(self)
end

function PoseAnimation.length(self)
	return (self.track and self.track.Length) or 0
end

function PoseAnimation.apply(self)
	local track = self.track
	if not track or not self.animator then
		return
	end
	if not track.IsPlaying then
		track:Play(0, 1, 0)
	elseif track.Speed ~= 0 then
		track:AdjustSpeed(0)
	end
	local len = PoseAnimation.length(self)
	local t = self.time
	if len > 0 then
		t = math.clamp(t, 0, math.max(0, len - 1e-4))
	end
	track.TimePosition = t
	local ok, err = pcall(function()
		self.animator:StepAnimations(0)
	end)
	if not ok then
		warn("[pseudoxd:pose] StepAnimations failed: " .. tostring(err))
		return
	end
	if self._loggedApply ~= self.index then
		self._loggedApply = self.index
		debugLog(string.format("native t=%.3f length=%.3fs", t, len))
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
	for _, track in self.tracks do
		if track then
			track:Stop(0)
		end
	end
	if self.animator and self.animator.Parent then
		pcall(function()
			self.animator:StepAnimations(0)
		end)
	end
	for _, anim in self.animations do
		anim:Destroy()
	end
	for _, clone in self.clipClones do
		clone:Destroy()
	end
	if self.createdAnimator and self.animator then
		self.animator:Destroy()
	end
	if self.createdController then
		self.createdController:Destroy()
	end
end

return PoseAnimation
