local EffectCapture = {}

function EffectCapture.begin(model, mode)
	if mode == "Normal" then
		return nil
	end

	local disabled = mode == "Disabled"
	local savedEffects = {}

	for _, effect in model:GetDescendants() do
		if effect:IsA("Beam") then
			local saved = { effect = effect, TextureSpeed = effect.TextureSpeed }
			if disabled then
				saved.LocalTransparencyModifier = effect.LocalTransparencyModifier
				effect.LocalTransparencyModifier = 1
			end
			table.insert(savedEffects, saved)
			effect.TextureSpeed = 0
		elseif effect:IsA("Explosion") then
			local saved = { effect = effect, TimeScale = effect.TimeScale }
			if disabled then
				saved.Visible = effect.Visible
				effect.Visible = false
			end
			table.insert(savedEffects, saved)
			effect.TimeScale = 0
		elseif effect:IsA("ParticleEmitter") or effect:IsA("Fire") then
			local saved = { effect = effect, Enabled = effect.Enabled, TimeScale = effect.TimeScale }
			if disabled then
				saved.LocalTransparencyModifier = effect.LocalTransparencyModifier
				effect.LocalTransparencyModifier = 1
			end
			table.insert(savedEffects, saved)
			effect.TimeScale = 0
			effect.Enabled = false
		elseif effect:IsA("Smoke") then
			local saved = { effect = effect, Enabled = effect.Enabled, TimeScale = effect.TimeScale }
			if disabled then
				saved.Opacity = effect.Opacity
				effect.Opacity = 0
			end
			table.insert(savedEffects, saved)
			effect.TimeScale = 0
			effect.Enabled = false
		elseif effect:IsA("Sparkles") then
			local saved = { effect = effect, Enabled = effect.Enabled, TimeScale = effect.TimeScale }
			if disabled then
				saved.Parent = effect.Parent
			end
			table.insert(savedEffects, saved)
			effect.TimeScale = 0
			effect.Enabled = false
			if disabled then
				effect.Parent = nil
			end
		elseif effect:IsA("Trail") then
			table.insert(savedEffects, { effect = effect, LocalTransparencyModifier = effect.LocalTransparencyModifier })
			effect.LocalTransparencyModifier = 1
		end
	end

	return savedEffects
end

function EffectCapture.restore(savedEffects)
	for _, saved in savedEffects do
		local effect = saved.effect
		if saved.Parent then
			effect.Parent = saved.Parent
		end
		if effect.Parent then
			for property, value in saved do
				if property ~= "effect" and property ~= "Parent" then
					effect[property] = value
				end
			end
		end
	end
end

return EffectCapture
