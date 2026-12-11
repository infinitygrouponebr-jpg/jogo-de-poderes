-- Cartas de atributos (passivas). Todos os valores são parâmetros iniciais de teste.
-- Regra de design: nenhuma carta sozinha passa de 50% do teto do seu atributo; raridade muda o valor,
-- mas o teto total é o mesmo para todos (raridade só "enche" o teto com menos cartas).
return {
	MaxCards = 8,

	-- Tetos de acúmulo (somados de todas as cartas, o excedente é descartado)
	Caps = {
		Health = 0.30,      -- +30% vida máxima
		Resist = 0.20,      -- -20% dano recebido
		Speed = 0.10,       -- +10% velocidade
		Energy = 0.30,      -- +30% energia máxima
		Regen = 2.0,        -- HP por segundo
		Precision = 0.15,   -- +15% velocidade de projétil e área dos poderes de Ataque/Controle
		Lifesteal = 0.08,   -- 8% do dano causado vira vida
	},

	-- Enabled = false: NENHUMA vida volta sozinha por enquanto (regeneração automática desligada de propósito; os meios de se curar
	-- serão criados depois). A carta Recuperação continua existindo e somando o atributo, mas não cura nada até ligar isto.
	Regen = { Enabled = false, DelayAfterDamage = 4, TickSeconds = 0.5 },
	Lifesteal = { MaxHealPerSecond = 6 },

	RarityWeights = { Common = 70, Rare = 25, Epic = 5 },
	RarityOrder = { "Common", "Rare", "Epic" },
	RarityNames = { Common = "Comum", Rare = "Rara", Epic = "Épica" },
	-- cor da aura da carta no chão (e das bordas): Comum branca, Rara azul, Épica roxa
	RarityColors = { Common = Color3.fromRGB(240, 240, 245), Rare = Color3.fromRGB(70, 150, 255), Epic = Color3.fromRGB(175, 85, 255) },

	StatNames = {
		Health = "Vida máxima", Resist = "Resistência", Speed = "Velocidade", Energy = "Energia máxima",
		Regen = "Regeneração", Precision = "Precisão", Lifesteal = "Vampirismo",
	},

	Cards = {
		Vitality   = { Name = "Vitalidade",   Stat = "Health",    Values = { Common = 0.06, Rare = 0.09, Epic = 0.12 } },
		Resistance = { Name = "Resistência",  Stat = "Resist",    Values = { Common = 0.04, Rare = 0.06, Epic = 0.08 } },
		Agility    = { Name = "Agilidade",    Stat = "Speed",     Values = { Common = 0.02, Rare = 0.03, Epic = 0.04 } },
		Energy     = { Name = "Energia",      Stat = "Energy",    Values = { Common = 0.07, Rare = 0.10, Epic = 0.14 } },
		Recovery   = { Name = "Recuperação",  Stat = "Regen",     Values = { Common = 0.4, Rare = 0.6, Epic = 0.8 } },
		Precision  = { Name = "Precisão",     Stat = "Precision", Values = { Common = 0.03, Rare = 0.045, Epic = 0.06 } },
		Vampirism  = { Name = "Vampirismo",   Stat = "Lifesteal", Values = { Common = 0.02, Rare = 0.03, Epic = 0.04 } },
	},
}
