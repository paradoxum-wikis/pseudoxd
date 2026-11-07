local EffectCapture = {}

function EffectCapture.freeze(model)
	local savedEffects = {}

	for _, effect in model:GetDescendants() do
		if effect:IsA("Beam") then
			table.insert(savedEffects, { effect = effect, textureSpeed = effect.TextureSpeed })
			effect.TextureSpeed = 0
		elseif effect:IsA("Explosion") then
			table.insert(savedEffects, { effect = effect, timeScale = effect.TimeScale })
			effect.TimeScale = 0
		elseif effect:IsA("ParticleEmitter") or effect:IsA("Fire") or effect:IsA("Smoke") or effect:IsA("Sparkles") then
			table.insert(savedEffects, {
				effect = effect,
				enabled = effect.Enabled,
				timeScale = effect.TimeScale,
			})
			effect.TimeScale = 0
			effect.Enabled = false
		end
	end

	return savedEffects
end

function EffectCapture.restore(savedEffects)
	for _, saved in savedEffects do
		local effect = saved.effect
		if effect.Parent then
			if saved.textureSpeed ~= nil then
				effect.TextureSpeed = saved.textureSpeed
			else
				effect.TimeScale = saved.timeScale
				if saved.enabled ~= nil then
					effect.Enabled = saved.enabled
				end
			end
		end
	end
end

return EffectCapture
