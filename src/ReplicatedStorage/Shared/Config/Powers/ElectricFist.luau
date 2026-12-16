-- Punho Elétrico: carrega os punhos por um tempo. Golpes corpo a corpo causam dano elétrico extra; o golpe final do
-- combo (ou um golpe pesado) solta um raio em cadeia no inimigo mais próximo. Com o punho ativo, a esquiva (C / botão
-- de esquiva) vira uma DESCARGA ELÉTRICA: o caminho do dash eletrocuta quem estiver nele (cargas limitadas).
return {
	Id = "ElectricFist", Name = "Punho Elétrico", Category = "Attack", Archetype = "ElectricFist", Rarity = "Common",
	Description = "Carrega seus punhos de eletricidade por alguns segundos: cada golpe corpo a corpo causa dano elétrico extra, e o último golpe do combo solta um raio que salta para o inimigo mais próximo. Com os punhos carregados, a esquiva vira uma descarga elétrica que fere quem estiver no caminho.",
	Weakness = "Só funciona de perto: sem acertar golpes ou esquivar através do inimigo, não causa nada.",
	Stats = { Duration = 7, Cooldown = 13, EnergyCost = 25, CastTime = 0.45, Interruptible = true,
		Damage = 3,            -- dano elétrico extra por golpe
		ChainDamage = 9, ChainRange = 14,
		ChainEveryFraction = 0.5, -- nível 3: o raio dos golpes comuns sai com esta fração do ChainDamage (o golpe final continua inteiro)
		DashDamage = 12, DashCharges = 2, AreaRadius = 4.5, -- largura do caminho da descarga
	},
	Levels = {
		[2] = { Mult = { Damage = 1.35, ChainDamage = 1.2 } },
		[3] = { Flags = { ChainEvery = true } }, -- todo golpe solta raio em cadeia (os comuns com ChainEveryFraction do dano)
	},
	Choices = { [2] = {
		{ Id = "Long", Name = "Carga mais longa", Mult = { Duration = 1.4 } },
		{ Id = "Charges", Name = "Mais descargas no dash", Mult = { DashCharges = 1.5 } },
		{ Id = "Quick", Name = "Recarga menor", Mult = { Cooldown = 0.8 } },
	} },
}
