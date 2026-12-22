-- Destruição de prédios por blocos (Server/Destruction/DestructionService). Vale para todo Model com a tag "Destructible".
-- Peças com a tag "NoDestroy" (chão, rua, calçada, fundação) nunca quebram.
return {
	Tag = "Destructible",
	SolidTag = "NoDestroy",
	RootTag = "DestructibleRoot", -- pasta que guarda os prédios

	-- corte: só a parte atingida vira blocos; o resto da parede continua inteiro, em poucas peças grandes
	VoxelPerRadius = 0.42,   -- tamanho do bloco = raio x isto
	VoxelMin = 1.5, VoxelMax = 3.4,
	MaxPieces = 6000,        -- teto de pedaços criados na partida; perto dele os blocos ficam maiores
	MaxCarveParts = 90,      -- teto de peças cortadas por golpe

	-- raios (studs)
	Strong = 3.4,            -- 5º golpe do combo
	Heavy = 4.4,             -- golpe pesado
	Slam = 4.2,              -- corpo arremessado contra a parede
	SlamDamage = 6,
	SlamWindow = 0.4,        -- s depois do empurrão em que a batida conta
	AreaFactor = 0.8,        -- explosão: raio do buraco = raio do dano x isto
	Prop = { Light = 2, Medium = 3, Heavy = 4.2 }, -- objeto arremessado (na carga cheia; sem carga, 60%)

	-- sustentação: se num andar sobrar menos que esta fração das paredes/colunas, tudo acima cai
	Support = 0.36,
	CheckDelay = 0.12,
	Warn = 0.55,             -- s de tremor antes de desabar (tempo de sair de baixo)
	MaxFall = 70,            -- pedaços com física por desabamento (o resto vira poeira e cacos)
	FallPiece = 10,          -- pedaço maior que isto é partido ao cair
	RubbleSeconds = 9,       -- depois disto a maior parte do entulho some
	RubbleKeep = 0.25,       -- fração que fica no chão como cobertura
	CrushDamage = 22,

	-- fiação dos postes (Server/Destruction/WireService)
	MaxLooseWires = 160,     -- teto de cordas soltas na partida (acima disso o fio só some)
	WireSettle = 7,          -- s balançando antes de a ponta ficar fixa

	-- cliente
	MaxBlocks = 28,          -- blocos por evento
	LiveBlocks = { High = 220, Low = 80 },
	BlockLife = 3.2,
}
