# Bots (jogadores falsos)

Decisão do dono do jogo: **os bots são jogadores falsos até o jogo ficar famoso por si próprio.** Eles parecem e agem como jogadores
(nome, roupa, acessórios, animações, combate), **não têm nenhuma marca de "bot" visível** e preenchem a partida só enquanto faltam
jogadores reais. Quando houver gente suficiente, somem naturalmente (a regra de preenchimento deixa de criá-los).

## Regra de preenchimento
`Config/Bots.Fill`: `Target = 20`, `MaxBots = 19`, `MinBots = 0`.
Bots por partida = `clamp(Target − jogadores reais, MinBots, MaxBots)`. 1 jogador real → 19 bots; 10 reais → 10 bots; 20 ou mais → 0.
`Bots.Enabled = false` desliga tudo. `Balance.Match.MaxPlayers` (16) não limita bots: o limite é só o `Target`.

## Arquitetura (`src/ServerScriptService/Server/Bots`)
- **BotService** — cria o corpo (clona `StarterPlayer.StarterCharacter`, R6), registra no `EntityService` (mesmo combate dos jogadores) e marca
  `e.IsBot = true` **só no servidor** (nenhum atributo/etiqueta replica para o cliente). Sorteia nível e personalidade, nome único (nunca igual
  ao de um jogador real) e aparência (acessórios/roupas amostrados de jogadores reais conectados + cores de pele/torso/pernas aleatórias).
  Um único loop central (Heartbeat a 10 Hz) chama o cérebro de cada bot com escalonamento e LOD (bots longe pensam mais devagar).
  Entra na partida pelo `MatchService.BotHook` (Count/Fill/Clear) e na queda por `DropService.BotDrive`.
- **BotBrain** — sentidos (campo de visão + raycast, audição de poderes/golpes, memória de 6 s, último agressor) e utilidades de objetivo
  (Zona, Lutar, Lootear, Fugir, Vagar) com histerese (objetivo "gruda" 2,2–3,5 s) para não oscilar. Coleta orbes/cristais pelo mesmo fluxo
  de segurar F (`BeginHold` → espera → `CompleteHold`; cancela ao tomar dano) e escolhe evolução ao subir de nível.
- **BotNav** — anda reto quando perto e com linha livre; senão `PathfindingService` com fila (máx. 3 cálculos simultâneos, intervalo mínimo
  de 1,5 s por bot), `Path.Blocked` (a Singularidade muda o mapa), detecção de preso e destinos marcados como inalcançáveis.
- **BotCombat** — executa golpes, bloqueio, esquiva e poderes pelas **mesmas APIs que os remotes dos jogadores**
  (`MeleeService.Attack/SetBlocking/Dash`, `PowerService.TryCast`). Dificuldade muda a *execução* (reação 200–320 ms, erro de mira,
  velocidade de giro, antecipação), não as decisões.
- **BotDrop** — descida guiada pelo servidor espelhando o `DropController` (planar/mergulho/freio, fase de pouso, limite do mapa).
- **BotAnim** — animações no Animator do servidor (parado/andar/correr/cair/pular, golpes leve/pesado, bloqueio, dash, escalada).
- **BotParkour** — telhados. O Pathfinding não liga chão a telhado (os jogadores sobem pelo parkour do LXSTRZG), então o bot faz o
  equivalente: `Plan` acha, por ponto de telhado, as bordas do telhado e a base da fachada no chão (parede reta, nada de beiral em
  cima, chão firme; cache); o cérebro leva o bot até a base com a navegação normal, `StartClimb` sobe a parede com
  `LinearVelocity` (17 studs/s, clipe "Base/Climbing" que o jogador também usa), passa da beirada e dá um passo para dentro.
  Sem orbe para pegar lá em cima (ou com outro objetivo), o bot **desce sozinho**: anda até a borda mais próxima e sai por ela.
  Subidas que dão errado (tempo, deriva, atordoamento) são abortadas e o cérebro tenta outra fachada; sem nenhuma, marca a orbe
  como inalcançável. Orbes de telhado custam +45 no score do cérebro. Caixas de suprimentos (`docs/CAIXAS.md`) também entram no loot do cérebro (+60 no score com poderes faltando). `Workspace.DevBotDebug = true` avisa subidas abortadas.

- **BotStairs**: escadas. Cria um `PathfindingLink` por lance de escada quando o bot precisa; é o caminho principal para telhados e
  andares na cidade nova (a escalada externa só serve em ~3% dos telhados).

## Níveis e personalidades (`Config/Bots`)
Níveis: Fácil (40 %) / Normal (45 %) / Difícil (15 %). Personalidades: Brawler (luta), Looter (coleta), Careful (cautelosa).
`Looks = {}`: o dono pode colocar UserIds próprios para aparências fixas.

## Recompensas
Bots **não** recebem nem gravam nada: `PlayerData.RecordMatch` só roda para entradas com `Player` real. O resultado da partida lista os bots
como participantes normais (sem marca).

## Debug (só Studio)
Atributos no Workspace: `DevBotDebug=true` (atributos `BotGoal/BotTier/BotNav/BotDest/BotTarget` nos modelos dos bots e `BotCostMs` com o custo
médio/máx. do loop), `DevBotCount=<n>` (força a quantidade de bots). **Remova os atributos `Dev*` antes de publicar.**

## Testes
`Server/Tests/BotParkourTests` (7 checagens: cobertura de telhados, 9 subidas/descidas diretas de 19 a 74 studs de altura e um bot
indo buscar sozinho a orbe de telhado; roda no jogo real com um Script temporário, ver o cabeçalho do arquivo).
`Server/Tests/BotTests` (19 checagens: contagem de preenchimento, nomes únicos, registro no EntityService, nada que revele "bot", navegação
~130 studs, coleta de orbe com validação de tempo, golpe, poder, bloqueio com custo de estamina).
Rodar em Play (datamodel Server) com `DevMinPlayers=99`, `DevCombatAlways=true`, `DevNoMovementCheck=true`:
`print(require(game.ServerScriptService.Server.Tests.BotTests).RunAll())`.
Também verificado jogando: partida completa com 1 jogador + 19 bots (queda, loot, lutas com os 3 poderes, zona, fim com resultado),
tempo de quadro ~16,7 ms médio (p95 ≈ 18 ms) com 19 bots.

## Limites conhecidos
- Telhados: na medição da cidade nova, 36 de 40 rotas rua -> telhado foram encontradas. Bots não levam dano de queda ao descer.
- Bots não têm ragdoll; o corpo some depois de `CorpseSeconds` (8 s).
- Com um único jogador real como "doador", todos os bots ficam com a mesma camisa/calça (a variedade cresce com mais jogadores reais).
- Não verificado: aparência/animações vistas em tela (a janela 3D do Studio renderiza preta nesta máquina), sons, comportamento com
  vários jogadores reais simultâneos, Duplas/Esquadrões com bots.
- Pesquisa de base: docs de Pathfinding do Roblox, DevForum (NPCs: `SetNetworkOwner(nil)`, gerente central, IA a 5–10 Hz), GDC 2016
  "Designing AI for Competitive Games", artigos gamebot.ai, devlog do Voidgun, PR #839 do UnitSportSwitzerland (objetivos por utilidade,
  histerese, sentidos "humanos") e Butter Royale.
