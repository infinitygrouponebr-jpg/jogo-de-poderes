-- Objetos do mapa que os golpes quebram e que os jogadores pegam e arremessam (Server/Props/PropService).
-- Só modelos com estes NOMES (props da cidade) entram; o resto do mapa (prédios, chão, ruas...) continua com as regras do MapInteraction.
-- Tudo aqui é derivado do tamanho do modelo (Describe): quanto MAIOR o objeto, mais golpes para quebrar, mais dano ao arremessar,
-- mais devagar ele voa e mais devagar o jogador anda carregando. Overrides por nome no fim.
local Props = {}

Props.Names = {
	Cadeira = true, Banco = true, Canteiro = true, Arbusto = true, Vaso = true, Lixeira = true, Hidrante = true, Mesa = true,
	Caixa = true, Pinheiro = true, ArvoreRedonda = true, Poste = true, PosteLuz = true, Semaforo = true, Flor = true,
	Bandeja = true, Prateleira = true, Balcao = true, Sofa = true, MesaGuardaSol = true, Pedra = true,
}
Props.Display = { ArvoreRedonda = "Árvore", Pinheiro = "Pinheiro", PosteLuz = "Poste de luz", MesaGuardaSol = "Mesa com guarda-sol" }

Props.MaxParts = 60          -- modelo com mais peças que isto não quebra
Props.MaxExtent = 18         -- maior dimensão aceita
Props.PickupRange = 9        -- distância (studs) do jogador até a borda do objeto para pegar (o servidor confere)
Props.PickupSeconds = 0.45   -- segurar o botão por este tempo para pegar
Props.ThrowRecovery = 0.35   -- depois de arremessar, tempo até poder pegar/golpear de novo
Props.BreakSettle = 2.2      -- tempo de efeito antes de assentar (MapInteraction.Release)
Props.MaxLoose = 40          -- teto de objetos soltos/em uso ao mesmo tempo (somando todos os jogadores)

-- classes por maior dimensão (studs)
local LIGHT, MEDIUM = 4.6, 9

local CLASS = {
	Light  = { Speed = 72, MoveFactor = 0.92, Knock = 0 },
	Medium = { Speed = 58, MoveFactor = 0.8,  Knock = 12 },
	Heavy  = { Speed = 46, MoveFactor = 0.6,  Knock = 22 },
}
-- tempo de preparo (s) de cada tipo de arremesso (a animação do cliente usa o mesmo número)
Props.Windup = { Overhand = 0.28, Push = 0.3, Underhand = 0.32, Heave = 0.42 }

-- ajustes por nome (qualquer campo de Describe)
Props.Overrides = {
	Hidrante = { Class = "Medium" },   -- metal maciço, pequeno mas pesado
	Lixeira = { Class = "Medium" },
	Flor = { Hits = 1 },
	ArvoreRedonda = { Hold = "Overhead", Throw = "Heave" }, -- sempre pelo tronco, até as baixas e largas
	Pinheiro = { Hold = "Overhead", Throw = "Heave" },
	Pedra = { Class = "Medium", Hits = 2 },   -- pequena, mas pesada
}

-- ARREMESSO COM CARGA: segurar o botão de golpe com um objeto na mão carrega a força (o SERVIDOR mede o tempo desde o PropCharge)
Props.ChargeTime = 1.1       -- segundos segurando até a força máxima
Props.RangeMin = 14          -- alcance (studs) de um toque rápido
Props.RangeMax = 72          -- alcance com a carga cheia (objeto leve; os mais pesados alcançam menos: RangeFactor)
Props.SpeedMin, Props.SpeedMax = 0.7, 1.1   -- fator da velocidade do voo (x Speed da classe) sem carga e com carga cheia
Props.DamageMin, Props.DamageMax = 0.55, 1.2 -- fator do dano conforme a carga
Props.RangeFactor = { Light = 1, Medium = 0.8, Heavy = 0.6 }
Props.Gravity = 0.9          -- fração da gravidade cancelada durante o voo (o objeto vai "para onde a câmera olha"; no fim do alcance ele cai)
Props.ShatterGrace = 0.15    -- depois de soltar, tempo sem quebrar no chão/parede (para não quebrar na própria mão)

-- ENCAIXE NA MÃO (o servidor POSICIONA o objeto e o cliente aponta os braços com estes mesmos números, então as mãos tocam o objeto).
-- Espaço do tronco: +X direita, +Y cima, -Z frente. O braço R6 gira no ombro (±1, 0.5, 0) e a palma fica SEMPRE a HAND_REACH dele, então
-- os pontos das mãos são escolhidos em cima dessa esfera.
-- Devolve { Offset = centro do objeto, R / L = mãos (nil = livre), Stem = onde fica o "cabo" (tronco, poste, caule): só X e Z }.
Props.HandReach = math.sqrt(0.5 ^ 2 + 1.5 ^ 2)
local function hand(x: number, y: number, side: number): Vector3
	local dx, dy = x - side, y - 0.5
	return Vector3.new(x, y, -math.sqrt(math.max(Props.HandReach ^ 2 - dx * dx - dy * dy, 0)))
end

function Props.HoldFit(hold: string, size: Vector3)
	local w, h, d = size.X, size.Y, size.Z
	if hold == "OneHand" then
		local r = hand(1.3, 0.2, 1)
		return { Offset = r + Vector3.new(0, h * 0.2, 0), R = r, Stem = r }
	elseif hold == "Overhead" then
		-- as mãos seguram a base (tronco) logo acima da cabeça
		return { Offset = Vector3.new(0, 1.95 + h / 2, -0.2), R = Vector3.new(0.8, 2.05, -0.2), L = Vector3.new(-0.8, 2.05, -0.2), Stem = Vector3.new(0, 0, -0.2) }
	elseif hold == "Staff" then
		-- comprido e fino: em pé na frente, uma mão mais alta que a outra, abraçando o cabo
		return { Offset = Vector3.new(0, -2.5 + h / 2, -1.5), R = hand(0.6, 0.8, 1), L = hand(-0.6, 0.0, -1), Stem = Vector3.new(0, 0, -1.5) }
	end
	local y = hold == "TwoHandsLow" and -0.3 or 0.1
	if hold ~= "TwoHandsLow" and w <= 3.4 then
		-- cabe entre os braços: palmas nas laterais
		local r = hand(w / 2 + 0.2, y, 1)
		return { Offset = Vector3.new(0, 0.3, math.min(r.Z, -(0.7 + d / 2))), R = r, L = Vector3.new(-r.X, r.Y, r.Z) }
	end
	-- largo: palmas na face de trás
	local r = hand(1.05, y, 1)
	return { Offset = Vector3.new(0, y + 0.1, r.Z + 0.1 - d / 2), R = r, L = Vector3.new(-r.X, r.Y, r.Z) }
end

function Props.Describe(name: string, size: Vector3)
	local maxDim = math.max(size.X, size.Y, size.Z)
	local ov = Props.Overrides[name] or {}
	local class = ov.Class or (maxDim <= LIGHT and "Light" or (maxDim <= MEDIUM and "Medium" or "Heavy"))
	local c = CLASS[class]
	local flat = size.Y < 0.55 * math.max(size.X, size.Z)
	local thin = math.min(size.X, size.Z)
	local hold, throw
	if class == "Light" and maxDim <= 2.6 then hold, throw = "OneHand", "Overhand"
	elseif flat then hold, throw = "TwoHandsLow", "Underhand"
	elseif size.Y > 6.5 and thin <= 4.5 then hold, throw = "Staff", "Heave"
	elseif thin > 4.5 then hold, throw = "Overhead", "Heave"
	else hold, throw = "TwoHands", "Push" end
	return {
		Class = class,
		Hits = ov.Hits or math.clamp(math.ceil(maxDim / 2.4), 1, 8),       -- golpes leves para quebrar (pesado/finalizador valem 2)
		Damage = ov.Damage or math.clamp(math.round(5 + maxDim * 1.6), 6, 24),
		Speed = ov.Speed or c.Speed,
		MoveFactor = ov.MoveFactor or c.MoveFactor,
		Knock = ov.Knock or c.Knock,
		Hold = ov.Hold or hold,
		Throw = ov.Throw or throw,
		Windup = Props.Windup[ov.Throw or throw],
	}
end

return Props
