# Log de partida (MatchLog)

Registra **tudo** o que acontece numa partida e gera, no fim, um relatório para analisar e ajustar o balanceamento — inclusive
**jogador x bot** (dano, poderes, golpes, sobrevivência, coleta). Código: `Server/Core/MatchLog.luau`, config:
`Shared/Config/MatchLog.luau`, testes: `Server/Tests/MatchLogTests` (21 checagens).

## O que é registrado
| Evento | Dados |
|---|---|
| `MatchBegin` / `Phase` / `MatchEnd` | modo, jogadores/bots, lista de participantes (tipo, nível e personalidade do bot), fases Drop → InMatch |
| `Landed` | quem pousou, quando e onde |
| `Damage` | atacante (tipo), vítima (tipo), dano real, dano pedido (antes de teto/resistência/escudo), causa, vida restante, distância |
| `Kill` | vítima, quem abateu (ou ambiente), causa |
| `Cast` / `CastCancelled` | poder, slot, nível, custo de energia (tentativas recusadas viram contador por motivo: Energy, Cooldown…) |
| `Swing` / `SwingResolved` | golpe leve/pesado, número no combo, acertos, defendidos, guardas quebradas |
| `Dash`, bloqueios | dashes e guardas levantadas |
| `Loot` | orbe (com o poder), cristal, carta etc.; tempo do primeiro item |
| `Evolution` | poder, nível, escolha |
| `Zone` | fase, estágio (espera/fechando), raio, dano por segundo |
| `BotGoal` | tempo que cada bot passou em cada objetivo (Zona, Lutar, Lootear, Fugir, Vagar) |

Causas de dano: nome do poder (`Fireball`, `ElectricFist`, `Singularity`), `MeleeLight`, `MeleeHeavy`, `MeleeBlocked`, e do ambiente
`Zone`, `Fall`, `Meteor`. Bonecos de treino e dano fora da partida (lobby, testes) **não** entram.

## O relatório (impresso no fim de cada partida)
1. **Jogador x Bot:** médias por participante (dano, sofrido, abates, tempo vivo, DPS, poderes usados, golpes, % de acerto, orbes,
   tempo até o 1º loot, colocação média, vitórias) e o mesmo **por nível de bot** (Easy/Normal/Hard).
2. **Quem causou dano em quem:** Jogador→Jogador, Jogador→Bot, Bot→Jogador, Bot→Bot e dano do ambiente.
3. **Poderes (J/B):** usos, % que acertou, acertos, dano, dano por uso, maior dano, abates.
4. **Corpo a corpo:** golpes leves/pesados (usos, % de acerto, dano por golpe), golpes defendidos, guardas quebradas, dashes.
5. **Classificação** (maiores danos, com quem eliminou cada um), **linha do tempo de abates** e **zona**.

O mesmo relatório existe em JSON (`Groups`, `Tiers`, `Powers`, `Melee`, `Matrix`, `Environment`, `Entities` — cada participante com
dano por causa, dano sofrido por causa, usos de poder, tempo por objetivo etc.) e os eventos em NDJSON (uma linha JSON por evento,
`t` = segundos desde o início da queda).

## Onde ver
- **Output / log do servidor:** o relatório é impresso no fim da partida (`Config.PrintReport`).
- **Studio:** `ServerStorage/MatchLogs/<id da partida>/` com `Report` (texto), `ReportJson_NN` e `Events_NN` (NDJSON em pedaços de até
  150 mil caracteres). Ficam as últimas 3 partidas. Em servidor publicado isso fica desligado (`Config.StoreInstances = nil` = só
  Studio); o relatório continua saindo no log do servidor.
- **Em tempo real (só Studio):** `Workspace.DevLogVerbose = true` imprime cada evento na hora. Remova antes de publicar.
- **Por código:** `MatchLog.GetLastText()`, `GetLastReport()`, `ExportReportJson()`, `ExportEvents()`.

## Como o log é ligado ao jogo
Chamadas pequenas e seguras (erro no log nunca derruba o jogo; fora de partida não gravam nada): `CombatService` (dano, cura, abate),
`MeleeService` (golpes, defesa, dash), `PowerService` (usos, cancelamentos, recusas), `LootService` (coletas), `EvolutionService`,
`DropService` (pouso), `ZoneService` (fases), `MatchService` (início, fases, fim) e `BotBrain` (objetivos).

## Primeira leitura (partida de teste: 1 jogador parado + 19 bots, 296 s)
Só serve como amostra — o jogador do Studio não jogou, então a comparação jogador x bot precisa de partidas de verdade.
- Dano por uso: **Singularidade 20,5** (65% acertam), **Projétil 6,2** (38%), **Punho 3,7** (37%). Golpe leve 4,6 / pesado 8,5 (85-93% acertam).
- Bots **Hard** viveram bem menos (52 s em média) que Easy/Normal (133/204 s): lutam cedo demais; vale olhar a agressividade deles.
- A Singularidade causou 3 abates com 20 usos e arrancou casas (70 peças soltas): é a que mais pesa na partida.

## Limites
- O "acerto" de um poder é aproximado: conta o 1º dano em até 8 s depois do lançamento do mesmo poder.
- Teto de 40 mil eventos por partida (`Config.MaxEvents`); as estatísticas continuam somando depois do teto.
- Não há envio para fora do jogo (analytics/webhook): hoje o relatório fica no log do servidor e no Studio.
