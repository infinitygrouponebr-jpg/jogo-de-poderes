-- Zona segura (independente do mapa). Cada fase: espera (zona marcada), depois encolhe até o novo raio.
-- O novo círculo sempre fica dentro do anterior. Raios escalados da arena antiga (170) para a cidade (1200): mesmas
-- proporções. A zona fechava rápido demais (~10 studs/s, 4 min de partida): agora a parede anda 2,5 a 4 studs/s (correr = 22), as
-- esperas são maiores e a partida dura ~9 min (565 s). O dano de cada fase continua o mesmo.
local Loot = require(script.Parent.Loot)

return {
	Initial = { Center = Loot.Area.Center, Radius = Loot.Area.Radius },
	TickSeconds = 1,       -- frequência da checagem de dano (1 Hz, não por frame)
	Phases = {
		{ Hold = 60, Shrink = 90, Radius = 840, Damage = 1.5 },
		{ Hold = 50, Shrink = 80, Radius = 560, Damage = 3 },
		{ Hold = 45, Shrink = 70, Radius = 320, Damage = 5 },
		{ Hold = 40, Shrink = 60, Radius = 140, Damage = 8 },
		{ Hold = 30, Shrink = 40, Radius = 40,  Damage = 12 },
	},
}
