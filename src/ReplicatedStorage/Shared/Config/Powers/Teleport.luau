return {
	Id = "Teleport", Name = "Teleporte", Category = "Mobility", Archetype = "Blink", Rarity = "Rare",
	Weakness = "Tempo de conjuração interrompível e recarga longa; para em paredes.",
	Stats = { Range = 30, Cooldown = 10, EnergyCost = 30, CastTime = 0.15, Interruptible = true },
	Levels = {
		[2] = { Mult = { Cooldown = 0.9 } },
		[3] = { Mult = { Range = 1.2 } },
	},
	Choices = { [2] = {
		{ Id = "Far", Name = "Alcance maior", Mult = { Range = 1.2 } },
		{ Id = "Quick", Name = "Recarga menor", Mult = { Cooldown = 0.8 } },
		{ Id = "Snap", Name = "Conjuração rápida", Set = { CastTime = 0.08 } },
	} },
}