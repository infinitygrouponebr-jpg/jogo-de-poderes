-- Configuração central da evolução de poderes (valores iniciais de teste).
return {
	Thresholds = { [2] = 100, [3] = 220 },  -- XP necessário no nível anterior para chegar ao nível indicado
	TotalLevelCap = 7,                      -- soma máxima dos níveis dos 3 poderes (máximo teórico: 9)
	LevelUpCooldown = 20,                   -- segundos mínimos entre duas evoluções do mesmo jogador
	MaxXPPerAction = 60,                    -- nenhuma ação isolada concede mais que isso

	Damage = { XPPerDamage = 0.6, PerVictimCap = 45 },   -- limite de XP de dano por vítima na partida
	Kill = { Base = 50, PerVictimLevel = 8 },            -- recompensa de eliminação (+ nível total da vítima)
	Fragment = { XP = 45 },
	Event = { XP = 40 },

	-- Anti-bola-de-neve: quem está abaixo da média de níveis ganha um pouco mais; quem está acima, menos.
	CatchUp = { PerLevelDifference = 0.1, Min = 0.8, Max = 1.3 },
}
