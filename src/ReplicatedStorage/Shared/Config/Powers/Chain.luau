-- Corrente: LANÇA uma corrente na direção da mira.
--   * Acertou uma superfície ou objeto: o jogador fica PENDURADO e balança como um pêndulo (a corda encurta devagar: um ponto alto
--     leva o jogador até ele). Solta com o botão do poder de novo, pulo, ao chegar ao ponto, ao tocar o chão ou depois de MaxSwing s.
--   * Acertou outro jogador/bot/entidade: ele é PUXADO até você (PullSpeed) e, ao chegar perto, leva um stun curto (StunDuration).
-- Recarga: errou MissCooldown; balanço ObjectCooldown (conta quando solta); puxão EntityCooldown (conta no acerto).
-- A física do balanço roda no cliente do dono (Client/Controllers/ChainController); o servidor decide acerto, ponto, tempo máximo,
-- recarga e a graça do anti-trapaça.
return {
	Id = "Chain", Name = "Corrente", Category = "Control", Archetype = "Chain", Rarity = "Rare",
	Description = "Lança uma corrente. Em uma superfície ou objeto, você se pendura e balança (um ponto alto leva você até ele). Em um inimigo, ele é puxado até você e fica atordoado por um instante.",
	Weakness = "A corrente é um projétil visível e precisa acertar; pendurado você vira alvo fácil e a recarga do puxão é longa.",
	Stats = {
		Range = 70, ProjectileSpeed = 140, ProjectileRadius = 1.1,
		EnergyCost = 15, CastTime = 0.3, Interruptible = true, Cooldown = 1,
		MissCooldown = 1, ObjectCooldown = 1.5, EntityCooldown = 6,
		MaxSwing = 6, ReelSpeed = 14, SwingGravity = 0.9, SteerAccel = 30, MaxSpeed = 95,
		PullSpeed = 85, PullStopDistance = 4.5, PullMaxTime = 1.3, StunDuration = 0.5,
		PullDamage = 0,
	},
	Levels = {
		[2] = { Mult = { EnergyCost = 0.85 } },
		[3] = { Mult = { StunDuration = 1.4 } },
	},
	Choices = { [2] = {
		{ Id = "Long", Name = "Alcance maior", Mult = { Range = 1.3, ProjectileSpeed = 1.15 } },
		{ Id = "Quick", Name = "Recargas menores", Mult = { ObjectCooldown = 0.7, EntityCooldown = 0.75 } },
		{ Id = "Hard", Name = "Puxão com dano", Set = { PullDamage = 8 } },
	} },
}
