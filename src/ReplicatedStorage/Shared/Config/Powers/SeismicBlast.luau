return {
	Id = "SeismicBlast", Name = "Explosão Sísmica", Category = "Attack", Archetype = "AreaBurst", Rarity = "Rare",
	Weakness = "Conjuração longa e telegrafada; interrompível e fácil de sair da área.",
	Stats = { Damage = 35, Range = 30, AreaRadius = 10, Cooldown = 12, EnergyCost = 40, CastTime = 0.9,
		Interruptible = true, CenteredOn = "Aim" },
	Levels = {
		[2] = { Mult = { AreaRadius = 1.1 } },
		[3] = { Mult = { Damage = 1.15 } },
	},
	Choices = { [2] = {
		{ Id = "Wide", Name = "Área maior", Mult = { AreaRadius = 1.2 } },
		{ Id = "Fast", Name = "Conjuração rápida", Mult = { CastTime = 0.85 } },
		{ Id = "Heavy", Name = "Dano maior, recarga maior", Mult = { Damage = 1.15, Cooldown = 1.15 } },
	} },
}