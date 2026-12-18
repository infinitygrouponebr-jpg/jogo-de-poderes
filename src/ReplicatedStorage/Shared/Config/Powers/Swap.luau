-- Troca: LANÇA um disparo de marca. O que ele acertar (jogador, bot ou objeto solto) fica marcado (visível para todos).
--   * Um 2º disparo que acerte OUTRO alvo -> depois de ActivationDelay s os dois marcados trocam de lugar entre si.
--   * Com um alvo marcado, AGACHAR -> SelfActivationDelay s depois (no meio do agachar) VOCÊ troca de lugar com ele, de
--     qualquer distância enquanto a marca durar.
-- A troca usa a posição de cada um no FIM do tempo de ativação (os dois pontos brilham enquanto isso). Sem dano.
-- Cada disparo gasta EnergyCost e tem recarga curta (Cooldown). Quando a troca é ativada, a recarga do poder vira a do tipo:
-- você<->objeto SelfObjectCooldown, você<->jogador SelfPlayerCooldown, alvo<->alvo PairCooldown.
-- A marca dura MarkDuration s; se vencer sem troca, recarga MarkExpireCooldown. Objetos: peças soltas (sem âncora) e o entulho
-- da Singularidade, de tamanho entre ObjectMinSize e ObjectMaxSize.
return {
	Id = "Swap", Name = "Troca", Category = "Control", Archetype = "Swap", Rarity = "Rare",
	Description = "Lança um disparo que marca o que acertar: jogador ou objeto solto (como entulho de casas). Acerte um segundo alvo e os dois trocam de lugar; ou agache para trocar de lugar você com o marcado. A troca acontece depois de um instante.",
	Weakness = "O disparo é visível e precisa acertar, e a troca demora um instante com os dois pontos brilhando: dá para reagir.",
	Stats = {
		Range = 55, ProjectileSpeed = 75, ProjectileRadius = 1.3,
		Cooldown = 1, EnergyCost = 12, CastTime = 0.35, Interruptible = true,
		MarkDuration = 6, ActivationDelay = 1, SelfActivationDelay = 0.3,
		ObjectMinSize = 1.5, ObjectMaxSize = 30,
		SelfObjectCooldown = 4, SelfPlayerCooldown = 10, PairCooldown = 14, MarkExpireCooldown = 2,
		StaggerStun = 0.3, HitRefundWindow = 2, HitRefundFraction = 0.4,
	},
	Levels = {
		[2] = { Mult = { EnergyCost = 0.85 } },
		[3] = { Flags = { HitRefund = true } }, -- trocar você com quem você acabou de acertar no soco devolve parte da recarga
	},
	Choices = { [2] = {
		{ Id = "Long", Name = "Alcance maior", Mult = { Range = 1.3, ProjectileSpeed = 1.15 } },
		{ Id = "Quick", Name = "Recargas menores", Mult = { SelfObjectCooldown = 0.8, SelfPlayerCooldown = 0.8, PairCooldown = 0.8 } },
		{ Id = "Stagger", Name = "Troca atordoa", Flags = { Stagger = true } },
	} },
}
