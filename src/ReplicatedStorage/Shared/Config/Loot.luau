-- Configuração central de loot, altares e eventos (valores iniciais de teste).
return {
	PickupDistance = 14,                       -- distância máxima validada no servidor
	DropOnDeath = true,                        -- poderes de quem morre viram orbes no chão
	Area = { Center = Vector3.new(0, 0, 0), Radius = 170 },

	Spawn = {
		Chance = { [1] = 0.55, [2] = 0.80 },   -- chance de um ponto gerar loot, por tier do ponto
		TypeWeights = { Orb = 35, Chest = 65 },
		MaxActive = { Orb = 14, Chest = 22, Altar = 3 },
		Respawn = { Altar = 120 },             -- segundos; ausente/0 = não reaparece na partida
	},

	Orb = {
		-- raridade do poder por tier do ponto (usa PowerDef.Rarity)
		TierRarityWeights = { [1] = { Common = 80, Rare = 20 }, [2] = { Common = 40, Rare = 60 } },
	},

	Chest = {
		Rolls = { [1] = { 1, 2 }, [2] = { 2, 3 } },        -- {mín, máx} de itens por tier
		Weights = { Power = 20, Card = 40, Fragment = 28, Resource = 12 },
		Resource = { Heal = 30, Energy = 50 },
	},

	Altar = { HoldSeconds = 3, CardRarity = "Rare" },


	Pending = { Seconds = 15 },                -- tempo para escolher qual poder substituir

	Events = {
		FirstDelay = 40,
		Interval = { 45, 80 },
		Weights = { MeteorShower = 40, SupplyCapsule = 35, EnergyCrystals = 25 },
		Meteor = { Count = 6, Spacing = 1.0, WarnSeconds = 2.2, Radius = 9, Damage = 18 },
		Crystals = { Count = 6, Lifetime = 45, Energy = 35, ClusterRadius = 12 },
		Capsule = { Tier = 2 },
	},
}
