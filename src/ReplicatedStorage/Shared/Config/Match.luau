-- Modos, queda, recompensas e resultado (valores iniciais de teste).
return {
	Mode = "Solo",                                   -- "Solo" | "Duos" | "Squads"
	TeamSize = { Solo = 1, Duos = 2, Squads = 4 },

	-- Queda: todos saltam da linha de voo, em altitude, e escolhem onde pousar (mouse = direção, W mergulha, S frena).
	-- Mapa 2400 x 2400 studs (zona inicial raio 1200). Alcance medido: planando ~1300 studs, mergulhando ~850.
	Drop = {
		Altitude = 800,        -- altura inicial (studs)
		MaxSeconds = 80,       -- quem ainda não pousou é colocado no chão (planando até o pouso leva ~25 s)
		LineScale = 0.85,      -- a linha de voo fica DENTRO da zona inicial (fração do raio da área)
		Modes = {              -- H = velocidade horizontal, V = velocidade de descida (studs/s)
			Glide = { H = 62, V = 36 },
			Dive = { H = 105, V = 85 },
			Brake = { H = 26, V = 22 },
		},
		-- Sem paraquedas: os jogadores têm poderes. Perto do chão a energia das mãos e dos pés amortece a descida sozinha
		-- ("pouso de impacto", sem dano). Height = altura do chão em que começa; V cai ainda mais nos últimos metros.
		Land = { Height = 110, H = 38, V = 30, BoostH = 50, BrakeH = 22, BrakeV = 14 },
		Accel = 70,            -- studs/s² para mudar de velocidade (o amortecimento do pouso freia em ~1 s)
		Strafe = 0.4,          -- A/D: fração da velocidade horizontal para o lado
	},

	Rewards = {
		Participation = 10,
		PerKill = 15,
		Placement = { [1] = 100, [2] = 50, [3] = 25 },
	},
}
