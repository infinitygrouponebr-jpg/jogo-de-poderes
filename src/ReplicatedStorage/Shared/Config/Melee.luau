-- Combate corpo a corpo, bloqueio, dash básico e movimentação (wall run / escalada). Lido pelo servidor (autoridade)
-- e pelo cliente (animação e previsão). Valores iniciais de teste: ajuste aqui, não no código.
local Melee = {}

-- Combo leve (clique esquerdo): 4 golpes + finalizador. HitTime = quando acerta (s após o clique);
-- Recovery = tempo mínimo até o próximo. Hitstun = lentidão no alvo; o finalizador empurra e quebra a defesa.
Melee.Hits = {
	{ Damage = 5, HitTime = 0.18, Recovery = 0.36, Range = 5.5, Width = 5, Hitstun = 0.45 },
	{ Damage = 5, HitTime = 0.18, Recovery = 0.36, Range = 5.5, Width = 5, Hitstun = 0.45 },
	{ Damage = 6, HitTime = 0.18, Recovery = 0.38, Range = 5.5, Width = 5, Hitstun = 0.45 },
	{ Damage = 6, HitTime = 0.18, Recovery = 0.4, Range = 6, Width = 5.5, Hitstun = 0.5 },
	{ Damage = 9, HitTime = 0.28, Recovery = 0.5, Range = 6.5, Width = 6, Hitstun = 0.6, Knockback = 55, GuardBreak = true },
}

-- Golpe pesado (botão direito / R / PESADO). Qual sai depende de quantos golpes leves vieram antes na sequência:
-- Heavies[1] = sozinho, Heavies[2] = depois de 1 leve, ... Heavies[5] = depois de 4 leves. Todo pesado quebra a
-- defesa e encerra a sequência. HitTimes: um acerto por tempo (White Fang acerta 2x). Stun = atordoa em vez de hitstun.
Melee.Heavies = {
	{ Name = "Direto Pesado", Damage = 10, HitTimes = { 0.38 }, Recovery = 0.7, Range = 6, Width = 5.5, Hitstun = 0.6, Knockback = 35, GuardBreak = true },
	{ Name = "Corkscrew", Damage = 9, HitTimes = { 0.3 }, Recovery = 0.6, Range = 6, Width = 5, Hitstun = 0.6, Knockback = 40, GuardBreak = true },
	{ Name = "Cotovelada Giratória", Damage = 10, HitTimes = { 0.24 }, Recovery = 0.6, Range = 5.5, Width = 6, Stun = 0.8, GuardBreak = true },
	{ Name = "White Fang", Damage = 6, HitTimes = { 0.32, 0.48 }, Recovery = 0.75, Range = 6, Width = 5.5, Hitstun = 0.5, Knockback = 30, GuardBreak = true },
	{ Name = "Chute Circular", Damage = 13, HitTimes = { 0.29 }, Recovery = 0.8, Range = 7, Width = 7, Hitstun = 0.6, Knockback = 75, GuardBreak = true },
}
Melee.HeavyEndLag = 0.45 -- pausa extra depois de um golpe pesado
Melee.ComboReset = 0.9        -- sem atacar por esse tempo, o combo volta ao golpe 1
Melee.EndLag = 0.55           -- pausa extra depois do 5º golpe (não dá para emendar infinito)
Melee.HitstunFactor = 0.35    -- velocidade do alvo durante o hitstun
Melee.AttackMoveFactor = 0.55 -- velocidade de quem ataca durante o golpe
Melee.Tolerance = 0.12        -- folga de latência na cadência validada pelo servidor
Melee.Buffer = 0.22           -- golpe pedido até este tempo ANTES de poder sair fica na fila e sai assim que der (cliente e servidor)
Melee.HitLock = 0.4           -- quem leva um golpe leve (sem empurrão/atordoamento) não ataca nem levanta a guarda por este tempo: o combo é real
Melee.AimAssist = 1.5         -- largura extra da hitbox (studs) e, se o alvo saiu da frente, usa a direção do clique

Melee.Block = {
	DamageFraction = 0.15, -- dano que passa pelo bloqueio (só golpes corpo a corpo; poderes não são bloqueados)
	MoveFactor = 0.45,     -- velocidade enquanto bloqueia
	FacingDot = 0.5,       -- só bloqueia golpes vindos da frente (cone de 120°); pelas costas/lado a guarda QUEBRA
	PerfectWindow = 0.15,  -- defesa perfeita: o golpe chega até este tempo depois de levantar a guarda. Anula (até golpe que quebra guarda), atordoa quem bateu
	PerfectStun = 0.6,     -- atordoamento de quem bateu na defesa perfeita
	PerfectRefund = 10,    -- stamina devolvida na defesa perfeita
	RaiseCooldown = 0.35,  -- depois de baixar a guarda, só dá para levantar de novo depois disto (sem spam de guarda)
	GuardBreakStun = 0.9,  -- atordoamento quando a guarda quebra (golpe que quebra guarda, pelas costas ou sem stamina)
}

Melee.Dash = { Speed = 62, Duration = 0.22, Cooldown = 1.4 }

Melee.WallRun = { Speed = 24, MaxTime = 1.3, MinHeight = 4, Gravity = 16, StartLift = 9, JumpOff = Vector3.new(30, 38, 10) }
Melee.Climb = { UpSpeed = 11, DownSpeed = 8, MaxTime = 2.6, VaultUp = 32, VaultForward = 14 }

-- Animações por tipo de rig. Os controllers escolhem pelo Humanoid.RigType do personagem.
Melee.AnimationSets = {
	-- R6: originais do Kryfall
	R6 = {
		Hits = { 100048381563428, 118959625904242, 90781210055658, 123377777137752, 83189282363264 },
		Walk = 128379686995247,
		Run = 117869267964440,
		Sprint = 75250724472682,
		Dash = 130252769064664,
		Fall = 106470084556558,
		Climb = 123323732424160,
		WallRunL = 139301617613510,
		WallRunR = 123003871240576,
	},
	-- R15: as mesmas convertidas pelo conversor do Roblox
	R15 = {
		Hits = { 85996761921260, 139566359580470, 116061552633497, 93676523740805, 122972079927071 },
		Walk = 112451146541698,
		Run = 105006515746617,
		Sprint = 112324603477561,
		Dash = 74872041169134,
		Fall = 122689850372991,
		Climb = 74223842311668,
		WallRunL = 115960524393927,
		WallRunR = 117907341270715,
	},
}

-- Golpes do MMA Animation Pack (R6), misturando Boxe, Muay Thai, Karatê e MMA. Hit = momento do impacto na animação
-- (marcador do pack ou medido); o cliente ajusta a velocidade para o impacto coincidir com o HitTime do servidor.
-- Os golpes leves têm 2 variações (A/B) que se alternam a cada sequência. Id 0 = ainda não publicado (usa o antigo).
Melee.MMA = {
	Lights = {
		{ A = { Id = 75885674913783, Hit = 0.2, Name = "Boxing Swing1" }, B = { Id = 120585851082305, Hit = 0.24, Name = "Muay Thai Swing1" } },
		{ A = { Id = 86904217144899, Hit = 0.2, Name = "Adam Dudley’s MMA Swing2" }, B = { Id = 138195525471534, Hit = 0.19, Name = "Karate Swing2" } },
		{ A = { Id = 106678048044925, Hit = 0.25, Name = "Muay Thai Swing3" }, B = { Id = 99905906669931, Hit = 0.2, Name = "Adam Dudley’s MMA Swing3" } },
		{ A = { Id = 134715654489408, Hit = 0.18, Name = "Karate Swing4" }, B = { Id = 98153459716926, Hit = 0.2, Name = "Boxing Swing4" } },
		{ A = { Id = 112496971513177, Hit = 0.32, Name = "Side Kick" } },
	},
	Heavies = {
		{ Id = 137626302486058, Hit = 0.42, Name = "Boxing M2" },
		{ Id = 118525708217958, Hit = 0.33, Name = "Boxing Corkscrew" },
		{ Id = 76672082426676, Hit = 0.26, Name = "Muay Thai Spinning Elbow" },
		{ Id = 130056003309188, Hit = 0.35, Name = "Boxing White Fang" },
		{ Id = 79554713848080, Hit = 0.32, Name = "Muay Thai Roundhouse Kick" },
	},
	Block = { Id = 104829306346466, Name = "Boxing Block" },
	React = {
		Hits = { { Id = 107510758102624, Name = "GettingHit 1" }, { Id = 118754510425730, Name = "GettingHit 2" }, { Id = 78582610287755, Name = "GettingHit 3" } },
		GuardBreak = { Id = 77877233351505, Name = "GettingHit Guardbreak" },
		Knockback = { Id = 91418923314204, Name = "GettingHit Knockback" },
	},
}

-- AnimationId de uma entrada do MMA. Publicada: rbxassetid. Só no Studio, antes de publicar: ID temporário
-- registrado pelo KeyframeSequenceProvider (atributo DevAnim_<nome> no Workspace; some ao fechar o Studio).
function Melee.AnimId(entry): string?
	if not entry then return nil end
	if entry.Id ~= 0 then return "rbxassetid://" .. entry.Id end
	if game:GetService("RunService"):IsStudio() then
		local temp = workspace:GetAttribute("DevAnim_" .. entry.Name:gsub("[^%w]", "_"))
		if type(temp) == "string" and temp ~= "" then return temp end
	end
	return nil
end

function Melee.AnimationsFor(hum: Humanoid)
	return hum.RigType == Enum.HumanoidRigType.R6 and Melee.AnimationSets.R6 or Melee.AnimationSets.R15
end

return Melee
