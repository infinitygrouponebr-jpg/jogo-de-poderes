-- Configuração central de loot (orbes de poder) e eventos (valores iniciais de teste).
return {
	PickupDistance = 14,                       -- distância máxima validada no servidor
	DropOnDeath = true,                        -- poderes de quem morre viram orbes no chão
	Area = { Center = Vector3.new(0, 0, 0), Radius = 1200 }, -- cidade inteira sem as montanhas (quadrado de 2400 studs)

	-- Distribuição inicial. Contas (mapa 2400x2400 = 5,76 milhões de studs²; 20 jogadores):
	--   orbes = jogadores x PerPlayer (4 -> 80 com 20 jogadores; eram 50), entre Min e Max;
	--   distância média até o orbe mais próximo ~ 0,5 / sqrt(orbes / área) = 0,5 / sqrt(80 / 5,76e6) = 134 studs (~6 s correndo);
	--   afastamento mínimo entre orbes = MinSpacing, relaxado só se faltar espaço (nunca vira bolo de orbes).
	Spawn = {
		PerPlayer = 4,                         -- orbes iniciais por jogador na partida
		Min = 12, Max = 100,
		MinSpacing = 105,                      -- studs entre orbes (o gerador relaxa 30% por rodada se não couber)
		Tier2Share = 0.25,                     -- fração dos orbes nos pontos de tier 2 do chão (centro urbano: mais raros e disputados)
		RoofShare = 0.30,                      -- fração dos orbes em telhados de prédios, casas, lojas e postos (pontos Roof = true, tier 2)
		MaxActive = { Orb = 100 },             -- teto absoluto (igual ao Max)
	},

	-- Reposição durante a luta: de tempos em tempos o mapa completa o número de orbes que ainda estão no chão DENTRO da zona
	-- (PerAlive por jogador vivo) com poderes novos, no máximo Count por rodada. Sem isso os poderes acabavam nos primeiros minutos.
	Resupply = {
		FirstDelay = 20, Interval = 25,        -- segundos (a primeira rodada, e depois a cada Interval)
		PerAlive = 1.0,                        -- orbes soltos dentro da zona que o mapa tenta manter, por jogador vivo
		Count = 3,                             -- máximo de orbes novos por rodada
		MinSpacing = 70,                       -- studs até qualquer outro orbe
	},

	Drop = {
		Cards = false,   -- carta no chão ainda não existe: o sistema de soltar fora já está pronto, só falta o item
		Distance = 4,    -- a que distância à frente do jogador a orbe cai (studs)
	},

	Orb = {
		CollectSeconds = 1.2,                -- tempo segurando F para coletar o poder (cancela se sofrer dano)
		-- Quem canaliza (segura F) fica EXPOSTO no mapa de todos, piscando, e continua marcado um tempo depois (segundos):
		AlertDoneSeconds = 15,               --   depois de coletar o poder
		AlertCancelSeconds = 5,              --   depois de soltar, levar dano ou morrer antes de coletar
		-- raridade do poder por tier do ponto (usa PowerDef.Rarity)
		TierRarityWeights = { [1] = { Common = 80, Rare = 20 }, [2] = { Common = 40, Rare = 60 } },
	},

	Pending = { Seconds = 15 },                -- tempo para escolher qual poder substituir

	Events = {
		FirstDelay = 40,
		Interval = { 45, 80 },
		Weights = { MeteorShower = 40, EnergyCrystals = 25 },
		-- cada meteoro só deixa cristal com a chance CrystalChance e nunca a menos de CrystalSpacing de outro cristal
		Meteor = { Count = 6, Spacing = 1.0, WarnSeconds = 2.2, Radius = 9, Damage = 18, CrystalChance = 0.3, CrystalSpacing = 70 },
		-- evento de cristais: poucos (Count) e bem separados (MinSpacing) dentro de um setor de ClusterRadius; teto geral MaxActive
		Crystals = { Count = 3, Lifetime = 40, Energy = 35, ClusterRadius = 90, MinSpacing = 40, MaxActive = 6 },
	},
}
