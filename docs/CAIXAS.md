# Caixas de suprimentos

Loot a mais no mapa, além das orbes de poder. A caixa é o modelo **Crate_Weapon_Rig** (Creator Store, asset `96704554545475`), aberta
segurando **F** como a orbe, e dá **cartas de atributo** e outras coisas. Todos os números são parâmetros iniciais de teste e ficam em
`ReplicatedStorage/Shared/Config/Loot.luau`, bloco `Crate`.

## Como funciona
- **Modelo:** guardado no lugar em `ServerStorage.LootCrate` (Model com `Body`, `Lid` e `Body_Part2`, `PrimaryPart = Body`, em pé, base
  em y = 0, atributo `AssetId`). O servidor clona, aumenta por `Crate.Scale` (1,6: ~3,5 x 2,9 x 8,6 studs) e apoia no chão ou telhado.
  Sem o modelo, o servidor avisa uma vez e usa uma caixa simples. Para recriar: inserir o asset, deixar só as 3 `MeshPart` num Model
  chamado `LootCrate` (ancoradas, sem colisão), em pé (`Orientation` 0, 0, 0 no `Body`) e com a base em y = 0.
- **Nascimento (`LootService.StartMatch`):** depois das orbes. `PerPlayer` x jogadores (1 por jogador: ~20 com 20 jogadores), entre
  `Min` (6) e `Max` (24). Pontos de `Workspace.LootPoints` (chão e telhado, `RoofShare` 25% em telhados), a `MinSpacing` (150 studs)
  uma da outra e a `MinOrbDistance` (45) de qualquer orbe; o afastamento relaxa 30% por rodada se não couber. Mesma semente, mesmo mapa.
  Não há reposição durante a luta (só as orbes têm).
- **Abrir:** `ProximityPrompt` "Abrir", segurar F por `CollectSeconds` (1,2 s), no mesmo canal da orbe (`BeginHold`/`CompleteHold`,
  `LootService.HoldSeconds`): quem abre fica **exposto no mapa** e o canal cancela se levar dano. O servidor valida distância
  (`PickupDistance`), partida e tempo. Ao abrir, a tampa levanta (tween no servidor), a caixa fica `OpenedSeconds` (6 s) e some.
- **Conteúdo (`LootService.RollCrate`):** de `Rolls.Min` a `Rolls.Max` (1 a 2) coisas, cada uma sorteada por `Contents.Weights`:
  `Card` 50 · `Fragment` 20 · `Energy` 20 · `Heal` 10 (a **taxa** de cada coisa é o peso, mude lá).
  - **Carta:** raridade por `CardRarityWeights` (Comum 55 / Rara 33 / Épica 12) e carta por `CardWeights` (1 cada; ex.: `{ Vampirism = 0.5 }`).
    Entra por `CardService.Grant` (os tetos de `Config/Cards.Caps` e `MaxCards` continuam valendo).
  - **Fragmento:** `EvolutionService.GrantFragment` (45 XP no poder mais fraco). **Energia:** +`Energy` (50). **Vida:** +`Heal` (35).
  - Carta que não cabe (cartas cheias) ou fragmento sem poder para evoluir viram `Contents.Fallback` (energia).
- **Mapa:** marcador em `ReplicatedStorage.LootMarkers` com `Kind = "Crate"` (ponto dourado quadrado no mapa). Ícone de baú (`Icons.Chest`)
  acima da caixa, visível até `IconMaxDistance`.
- **Cliente (`Client/VFX/CrateVFX`):** barra de progresso acima da caixa enquanto alguém segura F (vermelha se cancelada por dano), brilho
  dourado + fagulhas + som `LootOpened` ao abrir. Eventos do servidor: `CrateChannel` e `CrateOpened` (`CombatFeedback`).
- **Bots:** `BotBrain.pickLoot` considera caixas (`want` = cartas não cheias; +60 no score se ainda faltam poderes, 0 com os slots cheios;
  telhado passa pelo BotParkour como as orbes). Seguram F pelo mesmo `BeginHold` e abrem pelo `CompleteHold`.

## Testes
- `Tests/LootTests` (89): quantidade/afastamento/telhado, modelo e prompt, apoio no chão, marcador, taxas do sorteio (20000 caixas),
  semente, abrir (carta, energia, vida, tampa, dupla), cartas cheias, segurar F cedo/completo, limpeza.
- `Tests/CrateBotTests` (jogo real, Script temporário, ver o cabeçalho): com só uma caixa livre, um bot abriu a do chão (4 s) e a de um
  telhado (36 s, com escalada).
- Não verificado: a aparência (as capturas de tela deste ambiente não desenham o mundo 3D nem os BillboardGuis), o som, a barra e o
  brilho vistos por um jogador.
