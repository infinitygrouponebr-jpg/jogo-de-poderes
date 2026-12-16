-- Bots (jogadores falsos). Rodam só no servidor; os clientes veem personagens comuns (sem marca nenhuma de bot).
-- O objetivo é a partida nunca ficar vazia enquanto o jogo é novo: com jogadores reais suficientes, eles somem sozinhos.
-- Ajuste aqui, não no código.
return {
	Enabled = true,

	-- Quantos participantes a partida tem. Bots = Target - jogadores reais (nunca passa de MaxBots, nunca abaixo de 0).
	-- Com Target reais ou mais na partida não entra nenhum bot. MinBots mantém alguns bots mesmo com a partida cheia (0 = nenhum).
	Fill = { Target = 20, MaxBots = 19, MinBots = 0 },

	-- Ritmo da IA (segundos). Movimento/animação rodam a Tick; o cérebro decide a BrainInterval (escalonado por bot).
	Tick = 0.1,
	BrainInterval = 0.25,
	-- LOD: bot a mais de FarDistance de qualquer jogador de verdade pensa mais devagar (menos raycast e menos pathfinding).
	FarDistance = 260,
	FarBrainInterval = 0.6,

	-- Pathfinding: cada cálculo custa ~125-170 ms (medido na cidade), então há fila e orçamento.
	Path = {
		MaxConcurrent = 3,       -- cálculos ao mesmo tempo
		MinRepathSeconds = 1.5,  -- intervalo mínimo entre dois cálculos do mesmo bot
		WaypointSpacing = 8,
		AgentRadius = 2.2,
		AgentHeight = 5,
		DirectDistance = 36,     -- mais perto que isso e com linha livre: anda reto, sem calcular rota
		ReachDistance = 3.2,     -- chegou no waypoint
		StuckSeconds = 1.6,      -- sem progresso por esse tempo = preso (pula, recalcula)
		UnreachableSeconds = 45, -- orbe sem rota fica de lado por esse tempo
	},

	-- Sentidos: o bot só sabe o que um jogador saberia (linha de visão, cone, barulho) + o que o mapa mostra (orbes, zona).
	Senses = {
		SightRange = 150,
		SightFov = 140,          -- graus (cone da frente)
		CloseRange = 22,         -- dentro disso percebe mesmo fora do cone (som/passos)
		HearCastRange = 90,      -- ouve poderes sendo lançados
		MemorySeconds = 6,       -- lembra onde viu o inimigo
	},

	-- Níveis de dificuldade. A dificuldade muda COMO o bot executa (reação, mira, giro), não o que ele decide.
	-- Weight = chance de sorteio. React = tempo de reação (s, sorteio entre min e max). AimError = erro de mira em graus.
	-- Turn = graus/s de giro. Aggro = vontade de lutar. Block = chance de levantar a guarda ao ver o golpe. Dodge = chance de dash.
	-- Power = chance de usar o poder quando pode. Lead = quanto prevê o movimento do alvo (0-1).
	Tiers = {
		Easy   = { Weight = 40, ReactMin = 0.55, ReactMax = 0.95, AimError = 9,   Turn = 240, Aggro = 0.45, Block = 0.15, Dodge = 0.08, Power = 0.6,  Lead = 0.2 },
		Normal = { Weight = 45, ReactMin = 0.35, ReactMax = 0.6,  AimError = 5,   Turn = 380, Aggro = 0.65, Block = 0.3,  Dodge = 0.2,  Power = 0.8,  Lead = 0.55 },
		Hard   = { Weight = 15, ReactMin = 0.22, ReactMax = 0.38, AimError = 2.6, Turn = 560, Aggro = 0.85, Block = 0.5,  Dodge = 0.35, Power = 0.95, Lead = 0.85 },
	},

	-- Dificuldade que se adapta a quem está jogando (troca só os pesos de Tiers na hora de montar a partida).
	-- Vale o jogador real MAIS iniciante do servidor (os bots são os mesmos para todos, então protege-se quem é novo).
	--   Novice: quem jogou menos de NoviceMatches partidas.
	--   Struggling: nas últimas Recent partidas nunca ficou entre os GoodPlacement primeiros e fez menos de MaxKills abates no total.
	-- Fora disso valem os Weight normais de Tiers.
	Adaptive = {
		Enabled = true,
		NoviceMatches = 5,
		Novice = { Easy = 70, Normal = 30, Hard = 0 },
		Struggling = { Recent = 5, GoodPlacement = 5, MaxKills = 3, Weights = { Easy = 55, Normal = 40, Hard = 5 } },
	},

	-- Personalidades (multiplicam as vontades do cérebro). Cada bot sorteia uma.
	Personalities = {
		Brawler = { Weight = 30, Fight = 1.35, Loot = 0.9, Caution = 0.7 },
		Looter  = { Weight = 40, Fight = 0.85, Loot = 1.3, Caution = 1.0 },
		Careful = { Weight = 30, Fight = 0.7,  Loot = 1.0, Caution = 1.4 },
	},

	-- Aparência: sem lista, o bot veste uma mistura (cores e acessórios) dos jogadores que estão no servidor, para parecer um
	-- jogador comum. Para usar looks fixos, ponha aqui UserIds de contas SUAS (o look de cada conta vira um bot): Looks = { 123, 456 }.
	Looks = {},

	-- Nomes: combinação de duas listas + número, no estilo de contas de jogador. Nunca repete o nome de quem está no servidor.
	Names = {
		First = {
			"Shadow", "Dark", "Blaze", "Frost", "Storm", "Neo", "Pixel", "Turbo", "Hyper", "Nova", "Ghost", "Cyber", "Alpha",
			"Omega", "Lucky", "Crazy", "Epic", "Mega", "Ultra", "Sniper", "Ninja", "Rocket", "Tiger", "Wolf", "Dragon", "Lunar",
			"Solar", "Toxic", "Magic", "Royal", "Savage", "Silent", "Swift", "Wild", "Iron", "Cosmic", "Vortex", "Zen", "Rex",
			"Kaio", "Bruno", "Gabi", "Davi", "Lipe", "Duda", "Caio", "Thiago", "Vini", "Rafa", "Nick", "Luna", "Kira", "Mika",
		},
		Second = {
			"Gamer", "Player", "Pro", "Master", "King", "Boss", "Hunter", "Killer", "Slayer", "Legend", "Hero", "Warrior", "Fox",
			"Hawk", "Bear", "Panda", "Cat", "Kid", "Man", "Boy", "Girl", "Fire", "Ice", "Thunder", "Blade", "Knight", "Rider",
			"Jogador", "Craque", "Mestre", "Rei", "Lobo", "Fera", "Sombra", "Trovao", "Raio", "Mago", "Ninja", "Bravo", "Zeus",
			"YT", "TV", "BR", "RBX", "XD", "Op", "Noob", "Dev", "Fan", "Top",
		},
	},

	-- Tempo que o corpo de um bot eliminado fica no mapa antes de sumir (s).
	CorpseSeconds = 8,
}
