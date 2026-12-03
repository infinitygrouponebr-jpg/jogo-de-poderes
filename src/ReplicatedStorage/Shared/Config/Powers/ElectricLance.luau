return {
	Id = "ElectricLance", Name = "Lança Elétrica", Category = "Attack", Archetype = "Projectile", Rarity = "Common",
	Weakness = "Dano moderado e conjuração longa; fácil de interromper.",
	Stats = { Damage = 18, Range = 80, ProjectileSpeed = 140, ProjectileRadius = 0.8, Cooldown = 4.5, EnergyCost = 22,
		CastTime = 0.35, Interruptible = true, AreaRadius = 0 },
	Levels = {
		[2] = { Mult = { Damage = 1.05 } },
		[3] = { Set = { AreaRadius = 6 }, Flags = { Explode = true } },
	},
	Choices = { [2] = {
		{ Id = "Reach", Name = "Alcance maior", Mult = { Range = 1.3 } },
		{ Id = "Swift", Name = "Velocidade maior", Mult = { ProjectileSpeed = 1.3 } },
		{ Id = "Chain", Name = "Atinge um segundo inimigo", Flags = { Chain = true } },
	} },
}