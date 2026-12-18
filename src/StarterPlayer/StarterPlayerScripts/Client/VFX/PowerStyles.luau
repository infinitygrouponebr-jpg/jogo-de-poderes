-- Estilos visuais TEMPORÁRIOS por poder (dados). O VFXManager lê isto; efeitos definitivos entram por
-- VFXManager.Register(powerId, {...}) sem tocar na lógica dos poderes.
-- Shape: "Ball" | "Block" (alongado na direção do voo). Trail: partículas (só em qualidade alta).
local C = Color3.fromRGB
local FireballVFX = require(script.Parent.FireballVFX)
local ElectricDashVFX = require(script.Parent.ElectricDashVFX)
local EnergyBarrierVFX = require(script.Parent.EnergyBarrierVFX)
local SwapVFX = require(script.Parent.SwapVFX)
local ChainVFX = require(script.Parent.ChainVFX)

return {
	-- Build/Impact: VFX em camadas (FireballVFX). Os demais poderes usam os efeitos temporários padrão.
	Fireball = { Color = C(255, 120, 40), Shape = "Ball", Scale = 1.3, Trail = false, ImpactSize = 12, CastSize = 5,
		Build = FireballVFX.Build, Impact = FireballVFX.Explode },
	ElectricFist = { Color = C(90, 170, 255), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 8, CastSize = 6,
		Dash = ElectricDashVFX.Dash },
	ElectricDash = { Color = C(255, 245, 120), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 8, CastSize = 6,
		Dash = ElectricDashVFX.Dash },
	EnergyBarrier = { Color = C(90, 230, 130), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 8, CastSize = 6,
		Shield = EnergyBarrierVFX.Start, Break = EnergyBarrierVFX.Break },
	Singularity = { Color = C(150, 70, 255), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 8, CastSize = 6 },
	Swap = { Color = C(32, 224, 208), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 6, CastSize = 5,
		Build = SwapVFX.Build, Impact = SwapVFX.Impact },
	Chain = { Color = C(255, 70, 90), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 7, CastSize = 5,
		Build = ChainVFX.Build, Impact = ChainVFX.Impact },
	Meteor = { Color = C(255, 80, 40), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 14, CastSize = 8 },
}
