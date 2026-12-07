-- Configuração central de loot (orbes de poder) e eventos (valores iniciais de teste).
return {
	PickupDistance = 14,                       -- distância máxima validada no servidor
	DropOnDeath = true,                        -- poderes de quem morre viram orbes no chão
	Area = { Center = Vector3.new(0, 0, 0), Radius = 1200 }, -- cidade inteira sem as montanhas (quadrado de 2400 studs)

	-- Distribuição inicial. Contas (mapa 2400x2400 = 5,76 milhões de studs²; 20 jogadores):
	--   orbes = jogadores x PerPlayer (2,5 -> 50), entre Min e Max;
	--   distância média até o orbe mais próximo ~ 0,5 / sqrt(orbes / área) = 0,5 / sqrt(50 / 5,76e6) = 170 studs (~8 s correndo);
	--   afastamento mínimo entre orbes = MinSpacing, relaxado só se faltar espaço (nunca vira bolo de orbes).
	Spawn = {
		PerPlayer = 2.5,                       -- orbes iniciais por jogador na partida
		Min = 8, Max = 60,
		MinSpacing = 150,                      -- studs entre orbes (o gerador relaxa 30% por rodada se não couber)
		Tier2Share = 0.30,                     -- fração dos orbes nos pontos de tier 2 (centro urbano: mais raros e disputados)
		MaxActive = { Orb = 60 },              -- teto absoluto (igual ao Max)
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
