return {
	Id = "Singularity", Name = "Singularidade", Category = "Control", Archetype = "Singularity", Rarity = "Rare",
	Description = "Lança uma esfera lenta que abre um buraco negro onde bate. Ele puxa inimigos e objetos próximos e causa dano contínuo; no fim, explode e arremessa tudo para longe.",
	Weakness = "Esfera lenta e telegrafada: dá para sair do raio antes da implosão.",
	-- Lança uma esfera que abre um buraco negro onde bate (ou no fim do alcance): PUXA inimigos e blocos/objetos
	-- próximos para o centro por Duration segundos (dano contínuo) e então EXPLODE: dano no centro e arremessa
	-- players e objetos para longe. Os objetos são pedaços de casas e prédios da cidade (Powers/MapInteraction): até MaxObjects peças de
	-- até MaxObjectSize studs; SettleDelay s depois do fim do efeito assentam e ficam no chão como entulho até a próxima partida.
	Stats = {
		Range = 55, ProjectileSpeed = 65, ProjectileRadius = 1.4,
		Duration = 2.4, PullRadius = 20, PullSpeed = 24, TickDamage = 3, TickEvery = 0.5,
		Damage = 22, AreaRadius = 10, KnockbackSpeed = 85, KnockbackUp = 32,
		ObjectRadius = 32, MaxObjects = 70, MaxObjectSize = 30, SettleDelay = 1.5,
		Cooldown = 15, EnergyCost = 30, CastTime = 0.7, Interruptible = true,
	},
	Levels = {
		[2] = { Mult = { Damage = 1.2 } },
		[3] = { Mult = { PullRadius = 1.2, ObjectRadius = 1.2, Duration = 1.15 } },
	},
	Choices = { [2] = {
		{ Id = "Wide", Name = "Atração maior", Mult = { PullRadius = 1.3, ObjectRadius = 1.3 } },
		{ Id = "Crush", Name = "Explosão mais forte", Mult = { Damage = 1.3, KnockbackSpeed = 1.25 } },
		{ Id = "Quick", Name = "Recarga menor", Mult = { Cooldown = 0.8 } },
	} },
}
