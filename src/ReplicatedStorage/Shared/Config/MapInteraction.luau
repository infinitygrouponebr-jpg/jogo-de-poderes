-- Interação dos poderes com o mapa: quais peças da cidade os poderes podem soltar (Server/Powers/MapInteraction).
-- A cidade tem ~25 mil peças ancoradas e sem solda: cada parede, janela e telhado é uma peça separada, então dá para arrancar
-- "pedaços de casas". Só o que é prédio, casa, poste, posto, prop e pedra entra; chão, rua, calçada, água, ponte, túnel, relevo e as
-- paredes invisíveis do limite NUNCA são soltos.
return {
	-- a peça tem de estar dentro de um destes (filhos diretos de Workspace)
	AllowedRoots = { "Cidade", "Condominios" },
	-- se QUALQUER ancestral tiver um destes nomes, a peça não solta
	ExcludedAncestors = { "Chao", "Limite", "Ruas", "Relevo", "Agua", "Pontes", "Tuneis", "Florestas", "Obras", "Lote" },
	-- peças com estes nomes nunca soltam (faixas e calçadas finas, gramado, parede invisível)
	ExcludedNames = {
		Sidewalk = true, Crosswalk = true, LineEdge = true, LineCenter = true, Grass = true, ParedeInvisivel = true,
		Baseplate = true, TreePit = true, TreeSoil = true,
	},
	MinSize = 1.5,            -- a maior dimensão tem de ter pelo menos isto (sem migalhas)
	MaxActive = 80,           -- teto de peças soltas ao mesmo tempo, somando todos os poderes
	CollisionGroup = "Debris", -- peças soltas batem no mapa, mas atravessam personagens (não empurram nem prendem ninguém)
	CharacterGroup = "p",     -- grupo dos corpos dos jogadores (ServerScriptService/NoCollision)
	FallY = -150,             -- se uma peça cair abaixo disto, volta na hora para o lugar (o motor apaga peças abaixo de -500)
	ReturnSeconds = 0.8,      -- duração do deslize de volta ao lugar
}
