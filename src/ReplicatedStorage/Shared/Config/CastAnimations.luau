-- Animação de preparação + lançamento de cada poder (R6). Gerada por tools/make_cast_anims.py.
-- Release = segundo da animação em que o poder é solto; o cliente toca em velocidade Release / CastTime para o
-- lançamento coincidir com o instante em que o servidor executa o poder (mude CastTime em Powers/* sem regravar a animação).
-- Hands: mãos que recebem os VFX de preparação ("Right" | "Both").
return {
	Fireball = { AnimId = 100983672966684, Release = 0.50, Hands = "Right" },
	Singularity = { AnimId = 109790356583010, Release = 0.70, Hands = "Right" },
	ElectricFist = { AnimId = 98724016873721, Release = 0.45, Hands = "Both", Clap = 0.36 },
}
