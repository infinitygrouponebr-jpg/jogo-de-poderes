-- PROTÓTIPO: mesmos números do Projétil de Fogo; só o visual muda (Client/VFX/VoxelFireVFX).
return {
	Id = "VoxelFireball", Name = "Esfera Voxel de Fogo", Prototype = true, Category = "Attack", Archetype = "Projectile", Rarity = "Common",
	Description = "Dispara uma bola de fogo em linha reta. Ao acertar um inimigo ou um obstáculo, explode e causa dano em área ao redor.",
	Weakness = "Velocidade média e trajetória reta: fácil de esquivar de longe.",
	Stats = { Damage = 22, Range = 70, ProjectileSpeed = 90, ProjectileRadius = 1.2, Cooldown = 3.5, EnergyCost = 18,
		CastTime = 0.5, Interruptible = true, AreaRadius = 6, AlwaysExplode = true },
	Levels = {
		[2] = { Mult = { Damage = 1.1 } },
		[3] = { Set = { AreaRadius = 9 } },
	},
	Choices = { [2] = {
		{ Id = "Heavy", Name = "Mais dano, mais custo", Mult = { Damage = 1.15, EnergyCost = 1.25 } },
		{ Id = "Fast", Name = "Projétil mais rápido", Mult = { ProjectileSpeed = 1.3 } },
		{ Id = "Far", Name = "Alcance maior", Mult = { Range = 1.3 } },
	} },
}