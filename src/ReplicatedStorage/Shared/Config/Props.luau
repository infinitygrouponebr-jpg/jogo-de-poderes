-- Objetos do mapa que os golpes quebram e que os jogadores pegam e arremessam (Server/Props/PropService).
-- Só modelos com estes NOMES (props da cidade) entram; o resto do mapa (prédios, chão, ruas...) continua com as regras do MapInteraction.
-- Tudo aqui é derivado do tamanho do modelo (Describe): quanto MAIOR o objeto, mais golpes para quebrar, mais dano ao arremessar,
-- mais devagar ele voa e mais devagar o jogador anda carregando. Overrides por nome no fim.
local Props = {}

Props.Names = {
	Cadeira = true, Banco = true, Canteiro = true, Arbusto = true, Vaso = true, Lixeira = true, Hidrante = true, Mesa = true,
	Caixa = true, Pinheiro = true, ArvoreRedonda = true, Poste = true, PosteLuz = true, Semaforo = true, Flor = true,
	Bandeja = true, Prateleira = true, Balcao = true, Sofa = true, MesaGuardaSol = true,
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
}

function Props.Describe(name: string, size: Vector3)
	local maxDim = math.max(size.X, size.Y, size.Z)
	local ov = Props.Overrides[name] or {}
	local class = ov.Class or (maxDim <= LIGHT and "Light" or (maxDim <= MEDIUM and "Medium" or "Heavy"))
	local c = CLASS[class]
	local flat = size.Y < 0.55 * math.max(size.X, size.Z)
	local hold, throw
	if class == "Light" and maxDim <= 2.6 then hold, throw = "OneHand", "Overhand"
	elseif class == "Heavy" then hold, throw = "Overhead", "Heave"
	elseif flat then hold, throw = "TwoHandsLow", "Underhand"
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
