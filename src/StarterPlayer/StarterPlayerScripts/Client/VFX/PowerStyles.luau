-- Estilos visuais TEMPORÁRIOS por poder (dados). O VFXManager lê isto; efeitos definitivos entram por
-- VFXManager.Register(powerId, {...}) sem tocar na lógica dos poderes.
-- Shape: "Ball" | "Block" (alongado na direção do voo). Trail: partículas (só em qualidade alta).
local C = Color3.fromRGB
local FireballVFX = require(script.Parent.FireballVFX)
local ElectricDashVFX = require(script.Parent.ElectricDashVFX)
local EnergyBarrierVFX = require(script.Parent.EnergyBarrierVFX)

return {
	-- Build/Impact: VFX em camadas (FireballVFX). Os demais poderes usam os efeitos temporários padrão.
	Fireball = { Color = C(255, 120, 40), Shape = "Ball", Scale = 1.3, Trail = false, ImpactSize = 12, CastSize = 5,
		Build = FireballVFX.Build, Impact = FireballVFX.Explode },
	ElectricLance = { Color = C(255, 240, 90), Shape = "Block", Scale = 0.9, Trail = false, ImpactSize = 7, CastSize = 4 },
	IcePrison = { Color = C(150, 225, 255), Shape = "Ball", Scale = 1.1, Trail = true, ImpactSize = 9, CastSize = 5 },
	SeismicBlast = { Color = C(190, 130, 70), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 12, CastSize = 8 },
	RepulsionWave = { Color = C(190, 160, 255), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 10, CastSize = 7 },
	ElectricFist = { Color = C(90, 170, 255), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 8, CastSize = 6,
		Dash = ElectricDashVFX.Dash },
	ElectricDash = { Color = C(255, 245, 120), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 8, CastSize = 6,
		Dash = ElectricDashVFX.Dash },
	Teleport = { Color = C(110, 230, 255), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 8, CastSize = 6 },
	EnergyBarrier = { Color = C(90, 230, 130), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 8, CastSize = 6,
		Shield = EnergyBarrierVFX.Start, Break = EnergyBarrierVFX.Break },
	Singularity = { Color = C(150, 70, 255), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 8, CastSize = 6 },
	Reflection = { Color = C(255, 220, 90), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 8, CastSize = 6 },
	Meteor = { Color = C(255, 80, 40), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 14, CastSize = 8 },
}
