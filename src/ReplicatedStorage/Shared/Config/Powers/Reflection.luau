return {
	Id = "Reflection", Name = "Reflexão de Projéteis", Category = "Defense", Archetype = "Reflect", Rarity = "Rare",
	Weakness = "Janela curta; só reflete projéteis (não áreas, dashes ou controle).",
	Stats = { Duration = 1.5, Cooldown = 16, EnergyCost = 30, CastTime = 0, Interruptible = false, ReflectDamageMult = 1.0 },
	Levels = {
		[2] = { Mult = { Duration = 1.2 } },
		[3] = { Set = { ReflectDamageMult = 1.25 } },
	},
	Choices = { [2] = {
		{ Id = "Long", Name = "Janela maior", Mult = { Duration = 1.25 } },
		{ Id = "Quick", Name = "Recarga menor", Mult = { Cooldown = 0.85 } },
		{ Id = "Efficient", Name = "Custo menor", Mult = { EnergyCost = 0.6 } },
	} },
}