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

	-- Caixas de suprimentos (modelo "Crate_Weapon_Rig", asset 96704554545475, guardado no lugar em ServerStorage.LootCrate).
	-- Loot a mais, além das orbes: abre segurando F como a orbe (expõe quem abre no mapa) e dá CARTAS de atributo e outras coisas.
	-- Todos os números abaixo são parâmetros iniciais de teste (a taxa de cada coisa é o peso dentro de Contents.Weights).
	Crate = {
		Asset = 96704554545475,
		Scale = 1.6,                           -- o modelo vem com ~2 x 1,8 x 5,4 studs; x1,6 = ~3,5 x 2,9 x 8,6 (lê bem de longe)
		CollectSeconds = 1.2,                  -- tempo segurando F para abrir (cancela se sofrer dano)
		Spawn = {
			PerPlayer = 1.0,                   -- caixas iniciais por jogador (poucas e disputadas: ~20 com 20 jogadores)
			Min = 6, Max = 24,
			MinSpacing = 150,                  -- studs entre caixas (relaxa 30% por rodada se não couber)
			MinOrbDistance = 45,               -- studs até a orbe de poder mais próxima (caixa e orbe não nascem coladas)
			RoofShare = 0.25,                  -- fração das caixas em telhados (pontos Roof = true)
			MaxActive = 24,
		},
		Rolls = { Min = 1, Max = 2 },          -- quantas coisas saem de uma caixa (sorteio uniforme entre Min e Max)
		Contents = {
			-- taxa de cada coisa (peso): 50% carta, 20% fragmento de evolução, 20% consumível de energia, 10% consumível de vida
			-- (Energy e Heal saem da caixa como CONSUMÍVEIS físicas: ver Consumables)
			Weights = { Card = 50, Fragment = 20, Energy = 20, Heal = 10 },
			Fallback = "Energy",               -- fragmento sem poder para evoluir: vira um consumível de energia
		},
		CardRarityWeights = { Common = 55, Rare = 33, Epic = 12 },   -- raridade da carta (as caixas dão mais raras que o padrão 70/25/5)
		CardWeights = {},                      -- peso por carta, ex.: { Vampirism = 0.5 } (padrão 1 para cada carta)
		-- as CARTAS e as CONSUMÍVEIS saem da caixa e caem no chão em volta (itens físicos, F para pegar); o fragmento entra direto
		CardDrop = {
			Delay = 0.3,                       -- segundos depois de abrir até as cartas saltarem (a tampa levanta primeiro)
			PopSeconds = 0.75,                 -- duração do salto da caixa até o chão (o prompt liga no fim)
			MinRadius = 4.5, MaxRadius = 7.5,  -- onde caem, em volta da caixa (studs)
			Hover = 2.6,                       -- altura em que a carta flutua acima do chão
		},
		OpenedSeconds = 6,                     -- a caixa aberta fica no chão (tampa levantada) antes de sumir
		IconMaxDistance = 90,                  -- ícone flutuando acima da caixa
	},

	-- Consumíveis consumíveis (vida e energia): saem das caixas como itens físicos (mesmo salto, giro e F das cartas), ficam na mochila
	-- (a mesma das cartas e poderes) e se usam nas teclas numéricas. Cada tipo: Amount (o que dá), cor do líquido e da luz.
	Consumables = {
		Slots = 4,                             -- slots de uso (teclas 1 a 4)
		MaxStack = 3,                          -- consumíveis do mesmo tipo por slot
		UseSeconds = 0.9,                      -- tempo bebendo (o efeito vem no fim; o consumível só sai do slot ali)
		Hover = 1.7,                           -- altura em que o consumível flutua acima do chão
		Kinds = {
			Health = { Name = "Consumível de vida", Short = "Vida", Color = Color3.fromRGB(255, 52, 66), Amount = 35 },
			Energy = { Name = "Consumível de energia", Short = "Energia", Color = Color3.fromRGB(56, 150, 255), Amount = 50 },
		},
		Order = { "Health", "Energy" },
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
