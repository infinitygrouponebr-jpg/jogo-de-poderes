-- Textos das dicas (tooltips) do inventário: o que cada tipo de poder, cada forma de poder, cada atributo e cada carta faz.
-- Só texto: nada aqui muda regra de jogo. Poder ou forma nova sem entrada aqui aparece só com o nome.
return {
	-- tipo (PowerDef.Category)
	Categories = {
		Attack = { Name = "Ataque", Text = "Serve para causar dano aos inimigos." },
		Control = { Name = "Controle", Text = "Atrapalha o inimigo: prende, puxa ou tira de posição." },
		Defense = { Name = "Defesa", Text = "Protege você do dano." },
		Mobility = { Name = "Mobilidade", Text = "Move você rápido pelo mapa." },
	},
	-- forma (PowerDef.Archetype)
	Archetypes = {
		Projectile = { Name = "Projétil", Text = "Sai da sua mão em linha reta e atinge o primeiro alvo no caminho. Dá para desviar." },
		ElectricFist = { Name = "Corpo a corpo", Text = "Fortalece os seus golpes e a sua esquiva por um tempo." },
		Singularity = { Name = "Zona de gravidade", Text = "Abre uma zona que puxa tudo para o centro e depois explode." },
		Swap = { Name = "Troca de lugar", Text = "Lança um disparo que marca o que acertar. Acerte outro alvo para os dois trocarem de lugar, ou agache para você trocar com o marcado." },
		Chain = { Name = "Corrente", Text = "Lança uma corrente. Em uma superfície ou objeto, você se pendura e balança (um ponto alto leva você até ele; solte com o botão do poder ou pulando). Em um inimigo, ele é puxado até você e fica atordoado por um instante." },
		AreaBurst = { Name = "Explosão em área", Text = "Atinge todos dentro de um círculo." },
		Blink = { Name = "Salto curto", Text = "Leva você instantaneamente para a frente." },
		Dash = { Name = "Investida", Text = "Lança você para a frente em linha reta." },
		Reflect = { Name = "Reflexo", Text = "Devolve os projéteis que te acertarem." },
		Shield = { Name = "Escudo", Text = "Absorve uma quantidade de dano." },
	},
	-- atributos mostrados na linha de números dos poderes (chave = campo de Stats)
	PowerStats = {
		Damage = { Name = "Dano", Text = "Vida que o alvo perde ao ser atingido." },
		Absorb = { Name = "Absorção", Text = "Dano que o escudo aguenta antes de quebrar." },
		Cooldown = { Name = "Recarga", Text = "Tempo até poder usar o poder de novo." },
		EnergyCost = { Name = "Energia", Text = "Custo para usar o poder. Sua energia volta sozinha com o tempo." },
		CastTime = { Name = "Conjuração", Text = "Tempo de preparo antes de sair. Sofrer um golpe forte nesse tempo cancela o poder." },
		Range = { Name = "Alcance", Text = "Distância máxima do poder, em studs." },
		AreaRadius = { Name = "Área", Text = "Raio da explosão ou da zona, em studs." },
		Duration = { Name = "Duração", Text = "Por quanto tempo o efeito dura." },
		ControlDuration = { Name = "Controle", Text = "Tempo em que o inimigo fica preso ou atordoado." },
	},
	-- cartas: o que cada atributo faz (o valor e o teto vêm de Config/Cards)
	CardStats = {
		Health = "Aumenta a sua vida máxima.",
		Resist = "Reduz o dano que você recebe.",
		Speed = "Aumenta a sua velocidade de movimento.",
		Energy = "Aumenta a sua energia máxima, que paga os poderes.",
		Regen = "Recupera vida aos poucos, começando depois de um tempo sem sofrer dano. (Desligado por enquanto: a vida não volta sozinha.)",
		Precision = "Aumenta a velocidade do projétil e a área dos poderes de Ataque e Controle.",
		Lifesteal = "Parte do dano que você causa volta para você como vida.",
	},
	CardRarity = "A raridade só muda o valor da carta; o limite total de cada atributo é o mesmo para todas.",
}
