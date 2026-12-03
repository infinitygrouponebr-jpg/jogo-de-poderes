-- Modos, queda, recompensas e resultado (valores iniciais de teste).
return {
	Mode = "Solo",                                   -- "Solo" | "Duos" | "Squads"
	TeamSize = { Solo = 1, Duos = 2, Squads = 4 },

	Drop = {
		Altitude = 250,        -- altura inicial
		HSpeed = 40,           -- velocidade horizontal ao planar (studs/s)
		VSpeed = 22,           -- velocidade de descida (studs/s)
		MaxSeconds = 40,       -- quem ainda não pousou é colocado no chão
		LineScale = 0.85,       -- a linha de voo fica DENTRO da zona inicial (fração do raio da área)
	},

	Rewards = {
		Participation = 10,
		PerKill = 15,
		Placement = { [1] = 100, [2] = 50, [3] = 25 },
	},
}
