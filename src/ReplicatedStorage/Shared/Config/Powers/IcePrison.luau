return {
	Id = "IcePrison", Name = "Prisão de Gelo", Category = "Control", Archetype = "Projectile", Rarity = "Rare",
	Weakness = "Projétil lento e esquivável; o alvo preso ainda pode usar poderes (contrajogo).",
	Stats = { Damage = 6, Range = 60, ProjectileSpeed = 70, ProjectileRadius = 1.5, Cooldown = 14, EnergyCost = 35,
		CastTime = 0.4, Interruptible = true, ControlKind = "Root", ControlDuration = 1.5, AreaRadius = 0 },
	Levels = {
		[2] = { Mult = { ControlDuration = 1.1 } },
		[3] = { Set = { AreaRadius = 8 }, Flags = { Explode = true } },
	},
	Choices = { [2] = {
		{ Id = "Fast", Name = "Projétil mais rápido", Mult = { ProjectileSpeed = 1.3 } },
		{ Id = "Quick", Name = "Recarga menor", Mult = { Cooldown = 0.85 } },
		{ Id = "Far", Name = "Alcance maior", Mult = { Range = 1.3 } },
	} },
}