-- Animação de preparação + lançamento de cada poder (R6). Gerada por tools/make_cast_anims.py.
-- Release = segundo da animação em que o poder é solto; o cliente toca em velocidade Release / CastTime para o
-- lançamento coincidir com o instante em que o servidor executa o poder (mude CastTime em Powers/* sem regravar a animação).
-- Hands: mãos que recebem os VFX de preparação ("Right" | "Both").
return {
	-- HandOffset: onde a bola de fogo está no lançamento, relativo ao HRP virado para a mira (+X direita, +Y cima, -Z frente)
	Fireball = { AnimId = 100983672966684, Release = 0.50, Hands = "Right", HandOffset = Vector3.new(1.46, 0.83, -3.76) },
	Singularity = { AnimId = 109790356583010, Release = 0.70, Hands = "Right" },
	ElectricFist = { AnimId = 98724016873721, Release = 0.45, Hands = "Both", Clap = 0.36 },
	-- Troca: o mesmo arremesso de uma mão da Bola de Fogo (o disparo de marca sai da mão direita)
	-- Corrente: o mesmo arremesso de uma mão (a corrente sai da mão direita)
	Chain = { AnimId = 100983672966684, Release = 0.50, Hands = "Right", HandOffset = Vector3.new(1.46, 0.83, -3.76) },
	Swap = { AnimId = 100983672966684, Release = 0.50, Hands = "Right", HandOffset = Vector3.new(1.46, 0.83, -3.76) },
}
