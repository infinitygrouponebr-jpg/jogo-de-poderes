-- Zona segura (independente do mapa). Cada fase: espera (zona marcada), depois encolhe até o novo raio.
-- O novo círculo sempre fica dentro do anterior. Raios escalados da arena antiga (170) para a cidade (1200): mesmas
-- proporções. A zona encolhe no máximo ~10 studs/s (correr = 22), então dá para acompanhar a pé.
local Loot = require(script.Parent.Loot)

return {
	Initial = { Center = Loot.Area.Center, Radius = Loot.Area.Radius },
	TickSeconds = 1,       -- frequência da checagem de dano (1 Hz, não por frame)
	Phases = {
		{ Hold = 40, Shrink = 35, Radius = 840, Damage = 1.5 },
		{ Hold = 30, Shrink = 30, Radius = 560, Damage = 3 },
		{ Hold = 25, Shrink = 25, Radius = 320, Damage = 5 },
		{ Hold = 20, Shrink = 20, Radius = 140, Damage = 8 },
		{ Hold = 15, Shrink = 15, Radius = 40,  Damage = 12 },
	},
}
