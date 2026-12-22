-- Interação dos poderes com o mapa: quais peças da cidade os poderes podem soltar (Server/Powers/MapInteraction).
-- A cidade tem ~25 mil peças ancoradas e sem solda: cada parede, janela e telhado é uma peça separada, então dá para desmontar
-- casas. Só o que é prédio, casa, poste, posto, prop e pedra entra; chão, rua, calçada, água, ponte, túnel, relevo e as
-- paredes invisíveis do limite NUNCA são soltos.
-- As peças soltas NÃO voltam ao lugar: caem, assentam e congelam onde pararam (entulho) até a próxima partida (LootService.Cleanup).
return {
	-- a peça tem de estar dentro de um destes (filhos diretos de Workspace)
	AllowedRoots = { "Cidade" },
	-- se QUALQUER ancestral tiver um destes nomes, a peça não solta
	ExcludedAncestors = { "Chao", "Limite", "Ruas", "Relevo", "Agua", "Pontes", "Tuneis", "Florestas", "Obras", "Lote" },
	-- peças com estes nomes nunca soltam (faixas e calçadas finas, gramado, parede invisível)
	ExcludedNames = {
		Sidewalk = true, Crosswalk = true, LineEdge = true, LineCenter = true, Grass = true, ParedeInvisivel = true,
		Baseplate = true, TreePit = true, TreeSoil = true, FlorCanteiro = true,
		Fio = true, -- fiação dos postes: Server/Destruction/WireService
	},
	MinSize = 1.5,            -- a maior dimensão tem de ter pelo menos isto (sem migalhas)
	MaxActive = 250,          -- teto de peças com física ligada ao mesmo tempo (voando/assentando), somando todos os poderes
	MaxRubble = 1500,         -- teto de peças da cidade fora do lugar na partida (soltas + entulho congelado)
	CollisionGroup = "Debris", -- peças soltas batem no mapa, mas atravessam personagens (não empurram nem prendem ninguém)
	CharacterGroup = "p",     -- grupo dos corpos dos jogadores (ServerScriptService/NoCollision)
	FallY = -150,             -- se uma peça cair abaixo disto, volta na hora para o lugar (o motor apaga peças abaixo de -500)
	-- assentar: depois do tempo de efeito a peça fica com física livre; quando para (velocidade baixa por SettleCalm s) ou passa de
	-- SettleTimeout s, congela no lugar onde está (volta a colidir com personagens, como o resto do mapa)
	-- Cada prédio tem um bloco sólido gigante (ex.: Andares.Block 60x60x46) e paredes/lajes de dezenas de studs: grandes demais para
	-- voar inteiros. Quando uma Singularidade pega uma peça dessas (maior que MaxObjectSize e até FractureMaxDim) ela é QUEBRADA em
	-- blocos (grade de até FractureMaxPerAxis por eixo, ~FractureTarget studs cada); os blocos perto do núcleo são arrancados e os
	-- outros ficam no lugar, então o prédio ganha um buraco. A peça original fica invisível até RestoreAll (que apaga os blocos).
	FractureMaxDim = 64,
	FractureTarget = 14,
	FractureMaxPerAxis = 4,
	FracturePerUse = 4,       -- no máximo tantas peças grandes quebradas por uso de poder
	FractureTotal = 1500,     -- teto de blocos criados na partida
	ChunkShare = 0.4,         -- até esta fração das peças de um uso são blocos de peças quebradas (o resto são peças pequenas)
	SettleSpeed = 2.5,       -- studs/s (e rad/s) abaixo disto conta como parada
	SettleCalm = 0.6,
	SettleTimeout = 9,
	FreezeRetry = 0.5,        -- se um personagem estiver dentro da peça, tenta de novo depois disto
	FreezeMaxRetries = 20,    -- depois disso congela atravessável (grupo Debris) para ninguém ficar preso
}
