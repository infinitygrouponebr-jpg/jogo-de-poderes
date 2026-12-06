-- Configuração central de loot (orbes de poder) e eventos (valores iniciais de teste).
return {
	PickupDistance = 14,                       -- distância máxima validada no servidor
	DropOnDeath = true,                        -- poderes de quem morre viram orbes no chão
	Area = { Center = Vector3.new(0, 0, 0), Radius = 170 },

	Spawn = {
		Chance = { [1] = 0.55, [2] = 0.80 },   -- chance de um ponto gerar um orbe, por tier do ponto
		MaxActive = { Orb = 14 },
	},

	Drop = {
		Cards = false,   -- carta no chão ainda não existe: o sistema de soltar fora já está pronto, só falta o item
		Distance = 4,    -- a que distância à frente do jogador a orbe cai (studs)
	},

	Orb = {
		CollectSeconds = 1.2,                -- tempo segurando F para coletar o poder (cancela se sofrer dano)
		-- raridade do poder por tier do ponto (usa PowerDef.Rarity)
		TierRarityWeights = { [1] = { Common = 80, Rare = 20 }, [2] = { Common = 40, Rare = 60 } },
	},

	Pending = { Seconds = 15 },                -- tempo para escolher qual poder substituir

	Events = {
		FirstDelay = 40,
		Interval = { 45, 80 },
		Weights = { MeteorShower = 40, EnergyCrystals = 25 },
		Meteor = { Count = 6, Spacing = 1.0, WarnSeconds = 2.2, Radius = 9, Damage = 18 },
		Crystals = { Count = 6, Lifetime = 45, Energy = 35, ClusterRadius = 12 },
	},
}
