-- Troca: MARCA um alvo (jogador, bot ou objeto solto) e, no segundo aperto, troca de lugar com ele. Com a marca num jogador,
-- apertar de novo MIRANDO OUTRO jogador troca os dois de lugar entre si. Sem dano: o poder é a posição.
-- Uso 1 (marcar): grátis. A marca aparece para todos e dura MarkDuration s. Se vencer sem uso: recarga curta (MarkExpireCooldown).
-- Uso 2 (trocar): o custo e a recarga dependem do alvo (Object* / padrão = jogador / Pair*). Objetos: peças soltas (sem âncora) e
-- o entulho da Singularidade (MapInteraction), de tamanho entre ObjectMinSize e ObjectMaxSize.
-- EnergyCost = 0 de propósito: o custo real sai do plano de cada uso (Behaviors/Swap.Plan), não do aperto de marcar.
return {
	Id = "Swap", Name = "Troca", Category = "Control", Archetype = "Swap", Rarity = "Rare",
	Description = "Marca um jogador ou um objeto solto (como entulho de casas) e troca de lugar com ele. Com um jogador marcado, mire em outro jogador para trocar os dois de lugar entre si.",
	Weakness = "A marca é vista por todos por alguns segundos: o alvo pode fugir do alcance ou se esconder antes da troca.",
	Stats = {
		Range = 45, AimRadius = 1.6, AimAssistDeg = 6, MarkDuration = 4, ConfirmRangeMult = 1.3,
		ObjectMinSize = 1.5, ObjectMaxSize = 30,
		-- você <-> jogador
		Cooldown = 10, PlayerEnergy = 20, CastTime = 0.3, Interruptible = true,
		-- você <-> objeto
		ObjectCooldown = 4, ObjectEnergy = 10, ObjectCastTime = 0,
		-- jogador A <-> jogador B
		PairCooldown = 14, PairEnergy = 30, PairCastTime = 0.3,
		EnergyCost = 0, MarkCooldown = 0.3, MarkExpireCooldown = 1.5,
		StaggerStun = 0.3, HitRefundWindow = 1.5, HitRefundFraction = 0.4,
	},
	Levels = {
		[2] = { Mult = { PlayerEnergy = 0.85, ObjectEnergy = 0.85, PairEnergy = 0.85 } },
		[3] = { Flags = { HitRefund = true } }, -- trocar com quem você acabou de acertar no soco devolve parte da recarga
	},
	Choices = { [2] = {
		{ Id = "Long", Name = "Alcance maior", Mult = { Range = 1.3 } },
		{ Id = "Quick", Name = "Recargas menores", Mult = { Cooldown = 0.8, ObjectCooldown = 0.8, PairCooldown = 0.8 } },
		{ Id = "Stagger", Name = "Troca atordoa", Flags = { Stagger = true } },
	} },
}
