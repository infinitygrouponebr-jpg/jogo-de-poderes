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
    **Sai física da caixa** (ver "Cartas no chão"); entra no jogador por `CardService.Grant` quando ele a pega (os tetos de
    `Config/Cards.Caps` e `MaxCards` continuam valendo).
  - **Fragmento:** `EvolutionService.GrantFragment` (45 XP no poder mais fraco). **Energia** e **Vida** saem como **consumíveis físicos**
    (vermelho = vida, azul = energia; ver `docs/CONSUMIVEIS.md`): caem em volta da caixa como as cartas, F para pegar, ficam na mochila e se
    usam nas teclas 1 a 4. Já NÃO aplicam nada direto.
  - Fragmento sem poder para evoluir vira `Contents.Fallback` (um consumível de energia). Carta inválida vira consumível de energia.
- **A caixa vira para quem abre:** ao começar a segurar F (`LootService.BeginHold` → `faceCrateTo`) a caixa gira em ~0,25 s em torno do
  próprio centro até a borda livre da tampa (+X local) apontar para o jogador: a tampa abre para o lado dele (as dobradiças ficam do lado
  oposto) e ele vê o interior. Sem mexer se outra pessoa já está abrindo a mesma caixa. O giro inicial de cada caixa continua aleatório.
- **Mapa:** marcador em `ReplicatedStorage.LootMarkers` com `Kind = "Crate"` (ponto dourado quadrado no mapa). Ícone de baú (`Icons.Chest`)
  acima da caixa, visível até `IconMaxDistance`.
- **Cliente (`Client/VFX/CrateVFX`):** barra de progresso acima da caixa enquanto alguém segura F (vermelha se cancelada por dano), brilho
  dourado + fagulhas + som `LootOpened` ao abrir. Eventos do servidor: `CrateChannel` e `CrateOpened` (`CombatFeedback`).
- **Bots:** `BotBrain.pickLoot` considera caixas (`want` = cartas não cheias; +60 no score se ainda faltam poderes, 0 com os slots cheios;
  telhado passa pelo BotParkour como as orbes). Seguram F pelo mesmo `BeginHold` e abrem pelo `CompleteHold`.

## Cartas no chão
- Ao abrir, `Delay` (0,3 s) depois, cada carta sorteada vira um item físico `Kind = "Card"` (`LootService.createItem`), em volta da caixa
  (`CardDrop.MinRadius` a `MaxRadius`, apoiada no chão ou telhado). O servidor só cria o ponto de coleta (invisível, `Hover` = 2,6 studs
  acima do chão) com os atributos `CardId`, `Rarity`, `From` (a caixa) e `Born`; o cliente desenha tudo.
- **Pegar:** `ProximityPrompt` "Pegar", **F na hora** (sem segurar), ligado depois do salto (`PopSeconds` 0,75 s). `handlers.Card` chama
  `CardService.Grant`; com as 8 cartas cheias avisa "Cartas cheias" e a carta **fica no chão** (vale de novo ao descartar uma).
  Fica no mapa até o fim da partida; não aparece no mapa M.
- **Cliente (`Client/VFX/CardDropVFX`):** a carta é uma placa fina (2,7 x 3,7 studs) com a arte na frente e verso liso. **Salta** da caixa
  em arco (girando rápido e crescendo) e depois **gira devagar e sobe e desce de leve**. A **aura** muda com a raridade
  (`Config/Cards.RarityColors`: Comum branca, Rara azul, Épica roxa) e quanto mais rara, maior e mais forte (`LOOK` no módulo): brilho que
  pulsa, luz, fagulhas e um anel no chão. Nome da carta de perto e brilho na cor da raridade ao ser pega (evento `CardCollected`).
- **Pose de abrir (`Client/VFX/CrateOpenPose`):** enquanto segura F o jogador (ou bot) inclina, alcança, força o trinco e levanta a tampa; a pose é função do tempo da
  segurada (`Seconds` do `CrateChannel`), então acaba junto com a abertura. O jogador local vira para a caixa.
- **Arte:** `Config/Icons.CardArt(cardId)`; os ids ficam em `cardArt` no `Icons.luau` (1 imagem por carta, as 7 já têm). As artes ficam em
  `assets/card-art/art/` e `tools/make_card_frames.py` monta a carta pronta em `assets/card-art/cards/` (moldura, nome, atributo). Sem id, a carta é
  desenhada com o ícone do atributo e o nome (provisório).
- **Bots:** pegam cartas do chão enquanto não estão com as cartas cheias (`BotBrain.pickLoot`).

## Testes
- `Tests/LootTests` (119): quantidade/afastamento/telhado, modelo e prompt, apoio no chão, marcador, taxas do sorteio (20000 caixas),
  semente, abrir (carta, consumíveis, tampa, dupla), cartas cheias, segurar F cedo/completo (e a caixa virando para o jogador), consumíveis
  (item físico, pegar, empilhar, usar, trocar, esvaziar no reset), limpeza.
- `Tests/CrateBotTests` (12, jogo real, Script temporário, ver o cabeçalho): com só uma caixa livre, um bot abriu a do chão e a de um
  telhado (com escalada), as 2 cartas saltaram e bots as pegaram.
- Conferido no cliente por valores (não por imagem): cartas com 2,7 x 3,7 x 0,1, girando, com altura variando; cor do anel e da luz
  branca / azul / roxa, luz e anel maiores nas mais raras, emissores ligados.
- Não verificado: a aparência (as capturas de tela deste ambiente não desenham o mundo 3D nem os BillboardGuis), o som, a barra e o
  brilho vistos por um jogador.
