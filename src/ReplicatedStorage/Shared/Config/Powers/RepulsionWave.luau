return {
	Id = "RepulsionWave", Name = "Onda de Repulsão", Category = "Control", Archetype = "AreaBurst", Rarity = "Common",
	Weakness = "Curto alcance e sem controle duradouro; o empurrão pode jogar o alvo para longe da luta.",
	Stats = { Damage = 4, AreaRadius = 14, KnockbackSpeed = 55, ControlKind = "Stagger", ControlDuration = 0.3,
		Cooldown = 12, EnergyCost = 30, CastTime = 0.2, Interruptible = true, CenteredOn = "Caster" },
	Levels = {
		[2] = { Mult = { AreaRadius = 1.15 } },
		[3] = { Set = { Damage = 10 }, Mult = { KnockbackSpeed = 1.2 } },
	},
	Choices = { [2] = {
		{ Id = "Wide", Name = "Área maior", Mult = { AreaRadius = 1.25 } },
		{ Id = "Strong", Name = "Empurrão maior", Mult = { KnockbackSpeed = 1.3 } },
		{ Id = "Quick", Name = "Recarga menor", Mult = { Cooldown = 0.8 } },
	} },
}