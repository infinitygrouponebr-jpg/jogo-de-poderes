-- Configuração CENTRAL de balanceamento. Todos os valores são parâmetros iniciais de teste.
return {
	Slots = 3,

	Health = {
		Max = 100,
		-- Regeneração natural BEM sutil, para quem está quase morto não ficar sem saída. Não substitui consumíveis nem o
		-- Vampirismo: só volta vida depois de DelayAfterCombat s sem levar NEM causar dano, e para em MaxFraction da vida máxima.
		PassiveRegen = { Enabled = true, PerSecond = 0.5, DelayAfterCombat = 10, MaxFraction = 0.4, TickSeconds = 1 },
	},
	-- recuperação lenta de propósito: 100 de energia voltam em ~40 s (era ~29 s, no começo 17 s) e só começam a voltar 2 s depois do último poder
	Energy = { Max = 100, RegenPerSecond = 2.5, RegenDelayAfterCast = 2.0 },
	Movement = { WalkSpeed = 16, JumpHeight = 7.2, SprintMultiplier = 1.4 }, -- correr: 16 -> 22.4 studs/s

	Cast = {
		GlobalCooldown = 0.8,       -- tempo mínimo entre quaisquer dois casts do mesmo jogador
		MaxOriginError = 14,        -- studs: distância máxima entre posição do servidor e origem declarada
		MinAimMagnitude = 0.5,      -- direção enviada precisa ser quase unitária
	},

	RateLimit = {                 -- por jogador: { máximo de chamadas, janela em segundos }
		CastPower = { 8, 1 },
		EquipSwap = { 4, 1 },
		SwapSlots = { 6, 1 },
		DropPower = { 4, 1 },
		DropCard = { 4, 1 },
		ChooseUpgrade = { 4, 1 },
		DiscardCard = { 4, 1 },
		UseConsumable = { 6, 1 },
		SwapConsumable = { 6, 1 },
		PickupLoot = { 6, 1 },
		Sprint = { 6, 1 },
		Melee = { 6, 1 },
		Block = { 8, 1 },
		BasicDash = { 3, 1 },
		FistDash = { 3, 1 },
		SwapActivate = { 3, 1 },
		ChainRelease = { 4, 1 },
		PropThrow = { 3, 1 },
		PropDrop = { 4, 1 },
		PropCharge = { 4, 1 },
		FallDamage = { 3, 1 },
		StaminaUse = { 8, 1 },
	},
	-- Stamina (servidor manda): esquiva, dash no ar e pulo duplo gastam um pouco; bloquear drena enquanto segura
	-- e cada golpe defendido custa. Sem stamina o bloqueio quebra.
	Stamina = {
		-- recuperação: 8/s depois de 2 s sem gastar (era 12/s e 1,5 s, no começo 26/s e 0,8 s): uma esquiva volta em ~2,3 s e a barra cheia em ~12 s
		Max = 100, Regen = 8, RegenDelay = 2.0,
		Costs = { Dodge = 18, AirDash = 16, DoubleJump = 12 },
		MinInterval = { Dodge = 0.5, AirDash = 0.12, DoubleJump = 0.12 }, -- aviso mais rápido que isso é suspeito (esquiva: recarga 0,8 s)
		BurstSpeed = 56, BurstTime = 0.1,    -- velocidade horizontal (studs/s) acima do teto de momento (48) por BurstTime s sem esquiva/dash/gancho avisado = rajada escondida
		RopeWindow = 6, RopeMinInterval = 0.5, -- um aviso de gancho justifica rajadas por RopeWindow s (puxada máxima 6 s); no máximo 1 aviso a cada RopeMinInterval s
		FlagsToViolation = 6, FlagWindow = 10, -- avisos suspeitos nessa janela (s) viram 1 violação de movimento
		BlockStart = 8,   -- para levantar a guarda
		BlockDrain = 7,   -- por segundo segurando
		BlockHit = 14,    -- por golpe defendido
	},

	MaxKicksBeforeWarn = 20,      -- violações de rate limit antes de logar aviso

	Damage = {
		MaxResistance = 0.20,       -- teto global de redução de dano
		MaxSingleHit = 60,          -- nenhum golpe causa mais que isso
		MinFractionAfterResist = 0.4,
	},

	Control = {
		MaxDuration = 2.0,                       -- teto absoluto de qualquer controle individual
		DiminishingReturns = { 1, 0.5, 0.25 },   -- multiplicador da 1ª, 2ª, 3ª+ aplicação dentro da janela
		DRWindow = 8,                            -- segundos para o DR resetar
		ImmunityAfter = 0.75,                    -- imunidade a controle logo depois que ele termina
	},

	Mobility = {
		WindowSeconds = 6,          -- janela do orçamento de mobilidade
		MaxDistancePerWindow = 70,  -- studs de deslocamento por poder de mobilidade na janela
	},

	Defense = {
		FatigueSeconds = 1.5,       -- depois que um escudo/reflexo acaba, não pode ser reativado antes disso
		FatigueFactor = 1.5,        -- a fadiga é o maior entre FatigueSeconds e (duração × fator): defender muito tempo expõe pelo mesmo tempo
		MinCooldownToDuration = 2,  -- regra do lint: Cooldown >= Duration * este valor
	},

	AntiExploit = {
		SampleSeconds = 0.5,        -- validação de movimento a 2 Hz (não por frame)
		SpeedFactor = 1.35,         -- tolerância sobre a velocidade máxima permitida
		FlatTolerance = 8,          -- studs de folga para jitter de replicação
		StrikesToCorrect = 2,       -- amostras ruins seguidas antes de corrigir a posição
		KickAfter = 8,              -- correções acumuladas antes de expulsar (fora do Studio)
		MaxUpSpeed = 130,           -- studs/s de subida (gancho: lineCap 125); acima disso em uma amostra é impossível
		VerticalTolerance = 8,      -- studs de folga vertical (jitter de replicação)
		MaxAirTime = 30,            -- segundos seguidos sem tocar o chão (fora de graça/queda): pairar não existe no jogo
		MaxAirAscent = 500,         -- ganho máximo de altura no ar desde o último chão (3 ganchos de alcance 200 = 600 só em teoria)
		ClipProbe = Vector3.new(1.2, 2.2, 0.8), -- caixa do corpo testada contra paredes fixas e sólidas
	},

	Feedback = { Radius = 300 },    -- eventos locais só vão a quem está perto (ou sem personagem: espectador)

	Targets = {                     -- metas do simulador de balanceamento
		MaxDamageRatio = 1.3,       -- melhor combinação / percentil 90 (dano em 30 s): detecta combinação isolada e dominante
		MaxControlUptime = 0.35,    -- fração do tempo que um alvo pode ficar sob controle
		MaxDefenseUptime = 0.55,    -- fração do tempo com algum escudo/reflexo ativo (nenhum é invulnerável: absorção é limitada)
		MaxAbsorbPerSecond = 8,     -- vida efetiva ganha por segundo só com escudos
		MaxBurst5 = 90,             -- dano máximo em 5 s (todos os golpes acertando) contra 100 de vida
		MinTimeToKill = 4,          -- segundos mínimos para matar 100 de vida em dano sustentado
	},

	Projectile = { MaxActive = 150, MaxPerOwner = 8, MaxLifetime = 6, MaxChainRange = 18, ChainDamageFraction = 0.7, ExplodeDamageFraction = 0.6 },

	Match = {
		-- lugar da partida (o lobby é outro lugar): sem espera por mínimo de jogadores e sem contagem
		MinPlayers = 1, MaxPlayers = 16,
		Countdown = 0, ResultTime = 12,
		DropTime = 15,
	},
}
