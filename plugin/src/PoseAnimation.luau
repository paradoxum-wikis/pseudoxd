local AnimationClipProvider = game:GetService("AnimationClipProvider")

local Config = require(assert(script.Parent):WaitForChild("Config") :: ModuleScript)

local PoseAnimation = {}

local function debugLog(...)
	Config.log("pose", ...)
end

local function nameMatches(name, animName)
	if animName == nil or animName == "" or name == animName then
		return true
	end
	local ok, matched = pcall(string.match, name, "^" .. animName .. "%d+$")
	return ok and matched ~= nil
end

local function collectClips(rig)
	local clips = {}
	for _, child in rig:GetChildren() do
		if child:IsA("AnimationClip") then
			table.insert(clips, child)
		end
	end
	return clips
end

local function resolveAnimator(model)
	local parent = model:FindFirstChildWhichIsA("Humanoid")
	local createdController = nil
	if not parent then
		parent = model:FindFirstChildWhichIsA("AnimationController")
		if not parent then
			local controller = Instance.new("AnimationController")
			controller.Name = "pseudoxd_AnimationController"
			controller.Parent = model
			createdController = controller
			parent = controller
		end
	end

	local existing = parent:FindFirstChildWhichIsA("Animator")
	if existing then
		return existing, false, createdController
	end

	local animator = Instance.new("Animator")
	animator.Name = "pseudoxd_Animator"
	animator.Parent = parent
	return animator, true, createdController
end

local function discoverRigs(rootModel, isClassic)
	local rigs = { rootModel }
	if isClassic then
		return rigs
	end

	local function walk(model)
		for _, child in model:GetChildren() do
			if child:IsA("Model") then
				if child:FindFirstChildWhichIsA("Humanoid") or child:FindFirstChildWhichIsA("AnimationController") then
					table.insert(rigs, child)
				end
				walk(child)
			end
		end
	end
	walk(rootModel)
	return rigs
end

local function pickClip(clips, clipName)
	for _, clip in clips do
		if clip.Name == clipName then
			return clip
		end
	end
	if #clips == 1 then
		return clips[1]
	end
	return nil
end

local function keyframeLength(seq)
	if not seq or not seq:IsA("KeyframeSequence") then
		return 0
	end
	local t = 0
	for _, kf in seq:GetKeyframes() do
		if kf.Time > t then
			t = kf.Time
		end
	end
	return t
end

local function stepAnimators(rigList)
	for _, info in rigList do
		if info.animator and info.animator.Parent then
			pcall(function()
				info.animator:StepAnimations(0)
			end)
		end
	end
end

function PoseAnimation.listSequences(rootModel, animName, isClassic)
	local rigs = discoverRigs(rootModel, isClassic)
	local rigClips = {}
	local matchedNames, matchedSeen = {}, {}
	local allNames, allSeen = {}, {}

	for _, rig in rigs do
		local clips = collectClips(rig)
		rigClips[rig] = clips
		for _, clip in clips do
			if not allSeen[clip.Name] then
				allSeen[clip.Name] = true
				table.insert(allNames, clip.Name)
			end
			if nameMatches(clip.Name, animName) and not matchedSeen[clip.Name] then
				matchedSeen[clip.Name] = true
				table.insert(matchedNames, clip.Name)
			end
		end
	end

	local names = #matchedNames > 0 and matchedNames or allNames
	local bundles = {}
	for _, clipName in names do
		local layers = {}
		for _, rig in rigs do
			local matched = pickClip(rigClips[rig], clipName)
			if matched then
				table.insert(layers, {
					rig = rig,
					clip = matched,
				})
			end
		end
		if #layers > 0 then
			table.insert(bundles, {
				Name = clipName,
				layers = layers,
				Length = 0,
			})
		end
	end

	if Config.DebugLogs then
		debugLog(
			string.format(
				"%s animName=%s rigs=%d bundles=%d isClassic=%s",
				rootModel:GetFullName(),
				tostring(animName),
				#rigs,
				#bundles,
				tostring(isClassic)
			)
		)
		for i, bundle in bundles do
			local parts = {}
			for _, layer in bundle.layers do
				table.insert(parts, layer.rig.Name .. "=" .. layer.clip.Name)
			end
			debugLog(string.format("  bundle[%d] %s {%s}", i, bundle.Name, table.concat(parts, ", ")))
		end
	end

	if #bundles == 0 then
		warn(
			"[pseudoxd:pose] 0 clips named '"
				.. tostring(animName)
				.. "' as direct children of "
				.. rootModel:GetFullName()
				.. " (or nested models). pseudoxd poses KeyframeSequence instances, not Animation asset refs."
		)
	end

	return bundles, rigs
end

local function loadTrackForAnimator(animator, seq, clipClones, animations)
	local clone = seq:Clone()
	if clone:IsA("KeyframeSequence") then
		clone.Priority = Enum.AnimationPriority.Action
	end
	table.insert(clipClones, clone)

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
	anim.Parent = animator
	table.insert(animations, anim)

	local loadOk, track = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	if not loadOk then
		warn("[pseudoxd:pose] LoadAnimation failed", seq.Name, track)
		return nil
	end
	track.Priority = Enum.AnimationPriority.Action4
	track.Looped = seq.Loop
	track:Play(0, 1, 0)
	track:AdjustSpeed(0)
	if track.Length == 0 then
		local deadline = os.clock() + 1
		while track.Length == 0 and os.clock() < deadline do
			task.wait()
		end
	end
	debugLog("loaded", seq.Name, id, string.format("len=%.3f", track.Length))
	return track
end

function PoseAnimation.new(rootModel, sequences, rigs)
	rigs = rigs or { rootModel }
	local rigInfo = {}
	local rigList = {}

	for _, rig in rigs do
		local animator, createdAnimator, createdController = resolveAnimator(rig)
		local info = {
			rig = rig,
			animator = animator,
			createdAnimator = createdAnimator,
			createdController = createdController,
		}
		rigInfo[rig] = info
		table.insert(rigList, info)
		debugLog("rig animator", rig.Name, animator and animator:GetFullName() or "nil")
	end

	local self = {
		model = rootModel,
		sequences = sequences,
		rigList = rigList,
		index = 1,
		time = 0,
		animations = {},
		clipClones = {},
		bundle = nil,
		_loggedApply = nil,
	}

	local trackCache = {}
	for _, bundle in sequences do
		local maxLen = 0
		for _, layer in bundle.layers do
			local info = rigInfo[layer.rig]
			if info and info.animator then
				local track = trackCache[layer.clip]
				if not track then
					track = loadTrackForAnimator(info.animator, layer.clip, self.clipClones, self.animations)
					trackCache[layer.clip] = track
				end
				layer.track = track
				layer.animator = info.animator
				local len = (track and track.Length > 0) and track.Length or keyframeLength(layer.clip)
				layer.length = len
				layer.loop = layer.clip.Loop
				if len > maxLen then
					maxLen = len
				end
			end
		end
		bundle.Length = maxLen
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
	self.bundle = self.sequences[index]
	if not self.bundle then
		return
	end

	local keep = {}
	for _, layer in self.bundle.layers do
		if layer.track then
			keep[layer.track] = true
		end
	end
	for _, bundle in self.sequences do
		for _, layer in bundle.layers do
			if layer.track and not keep[layer.track] and layer.track.IsPlaying then
				layer.track:Stop(0)
			end
		end
	end

	local length = PoseAnimation.length(self)
	debugLog(string.format("clip[%d] %s length=%.3fs layers=%d", index, self.bundle.Name, length, #self.bundle.layers))
	self.time = math.clamp(self.time, 0, length)
	PoseAnimation.apply(self)
end

function PoseAnimation.length(self)
	return (self.bundle and self.bundle.Length) or 0
end

function PoseAnimation.apply(self)
	local bundle = self.bundle
	if not bundle then
		return
	end

	local len = PoseAnimation.length(self)
	local t = self.time
	if len > 0 then
		t = math.clamp(t, 0, math.max(0, len - 1e-4))
	end

	for _, layer in bundle.layers do
		local track = layer.track
		if track and layer.animator then
			if not track.IsPlaying then
				track:Play(0, 1, 0)
			end
			if track.Speed ~= 0 then
				track:AdjustSpeed(0)
			end
			local layerLen = (track.Length > 0) and track.Length or (layer.length or 0)
			local layerT = t
			if layerLen > 0 then
				if layer.loop then
					layerT = t % layerLen
					if layerT > layerLen - 1e-4 then
						layerT = math.max(0, layerLen - 1e-4)
					end
				else
					layerT = math.clamp(t, 0, math.max(0, layerLen - 1e-4))
				end
			end
			track.TimePosition = layerT
		end
	end

	stepAnimators(self.rigList)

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
	for _, bundle in self.sequences do
		for _, layer in bundle.layers do
			if layer.track then
				layer.track:Stop(0)
			end
		end
	end
	stepAnimators(self.rigList)
	for _, anim in self.animations do
		anim:Destroy()
	end
	for _, clone in self.clipClones do
		clone:Destroy()
	end
	for _, info in self.rigList do
		if info.createdAnimator and info.animator then
			info.animator:Destroy()
		end
		if info.createdController and info.createdController.Parent then
			info.createdController:Destroy()
		end
	end
end

return PoseAnimation
