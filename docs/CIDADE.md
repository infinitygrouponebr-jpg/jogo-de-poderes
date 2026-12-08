# Lugar "cidade" (mapa final)

Lugar novo na mesma experiência do jogo de poderes (placeId 84289321068174). O lugar de testes (133440619389430) continua como
estava. A cidade veio do mapa 83122185541026; o resto é o mesmo jogo (scripts deste repositório).

## O que veio da cidade
`Workspace.Cidade` e `Workspace.Condominios` (22.127 partes, 3.490 malhas, 1.846 modelos, placas, luzes), o terreno de água
(61.118 voxels), céu, atmosfera, bloom e nuvens. **Ficou de fora:** todos os scripts, a loja e os produtos expostos, os carros,
`MoveisCasa`, ProximityPrompts, partículas (fontes e chafarizes), tags e atributos de loja/casa/carro.

## Área da partida
Quadrado de 2400 x 2400 studs (|x|, |z| <= 1200) sem as montanhas da borda. `Config/Loot` `Area` = centro (0,0), raio 1200; a zona
inicial é esse círculo. 1 stud = 0,28 m, então são ~670 m de lado. Mapa: `Config/MapGrid` (60 x 60 células de 40 studs, com `Heights` para o relevo 3D). Ver "Mapa" abaixo.

## Loot (20 jogadores)
- Pool: `Workspace.LootPoints`: 1.485 pontos ao ar livre (caixa livre de 8 x 5 x 8 studs acima de cada um, 45 studs entre si; 188 de
  tier 2 nos quarteirões do centro e nos distritos de prédios) **+ 313 pontos de telhado** (`Roof = true`, sempre tier 2: telhado de prédio,
  casa, loja, posto; trecho de no máximo ~37 graus de inclinação, a 6 a 90 studs de altura, 28 studs entre si). Gerador:
  `tools/studio/gerar_pontos_cidade.luau` (`WHAT = "all" | "ground" | "roofs"`).
- Por partida: `jogadores x 4` orbes (mín. 12, máx. 100) = **80 para 20 jogadores**, escolhidos do pool com afastamento mínimo de 105 studs
  (relaxa 30% por rodada se não couber): 30% em telhados, 25% no chão tier 2 e o resto no chão tier 1.
- Conta: 80 orbes em 5,76 milhões de studs² -> orbe mais próximo de um ponto qualquer a ~134 studs (6 s correndo a 22 studs/s). Medido no
  Studio (semente 4242, 20 jogadores): 80 orbes, 24 em telhados, poderes 21 / 28 / 31 (Projétil, Punho, Singularidade).
- Depois do começo o loot vem das mortes (poderes viram orbes), da **reposição** (a cada 25 s completa 1 orbe solto na zona por jogador
  vivo, até 3 por rodada) e dos eventos (meteoros, cristais, dentro da zona atual; cristais poucos e afastados).

## Zona
Raios 1200 -> 840 -> 560 -> 320 -> 140 -> 40 (mesmas proporções da arena antiga de 170). O gás fechava rápido demais (~10 studs/s):
agora a parede anda 2,5 a 4 studs/s, com esperas maiores (60/50/45/40/30 s) e encolhimentos de 90/80/70/60/40 s; a partida dura
~9 min. O dano de cada fase não mudou (1,5 / 3 / 5 / 8 / 12 por segundo).

## Lobby
`Workspace.SpawnPoints`: 21 `SpawnLocation` (Neutral, invisíveis) em volta de (340, 0, 60), em chão livre.

## Queda
Ver `docs/CHANGELOG.md` (2026-12-07). Altitude 800 studs, três modos (planar, mergulho, frear) e, sem paraquedas, pouso de impacto
automático nos últimos 110 studs (a energia das mãos e dos pés amortece a descida, sem dano).

## Gás (zona)
O gás cósmico (violeta/índigo com nebulosa rosa e azul, raios, estrelas, destroços de pedra girando) fecha o mapa e o chão fora da área se desfaz
em fissuras: `Client/VFX/ZoneVisuals` (só visual, no cliente). O dano continua no `ZoneService` (servidor). Raios e tempos em `Config/Zone`.
- **Parede opaca:** quem está dentro da área segura não enxerga o que há atrás do gás (cascas de névoa quase opacas, 1200 studs de altura).
- **Visão curta dentro do gás:** a atmosfera fecha (`GAS_VIEW` em `ZoneVisuals`: Density 0,95, Offset 0, Haze 3) e as coisas distantes somem
  no violeta; dá para ver uns 100 a 150 studs. Ajuste os três números para mais ou menos visão.

## Interação dos poderes com o mapa
A cidade tem ~25 mil peças ancoradas e sem solda (cada parede/janela/telhado é uma peça). `Server/Powers/MapInteraction` escolhe, solta e
deixa o entulho no chão (hoje só a Singularidade usa): as peças **não voltam sozinhas**, ficam onde caíram até a próxima partida. Cada
prédio tem um bloco sólido gigante (ex.: `Andares.Block` 60x60x46); quando um poder pega um, ele é quebrado em blocos (clones) e a original
fica invisível até o reset. Regras e lista de exclusões em `Shared/Config/MapInteraction`. Detalhes em `HABILIDADES.md`.

## Mapa (M)
`Client/UI/MapUI`, embaixo à direita (M amplia; em celular fica no canto de cima e o toque amplia). Vale na queda e na partida e
substituiu o minimapa que só existia na queda. Visto de cima, com um pouco de 3D: prédios e montanhas têm telhado levantado e parede sul
(altura exagerada 2,4x, lida de `MapGrid.Heights`, em unidades de 6 studs). Mostra:
- **poderes no chão**, um ponto por orbe (laranja = Projétil de Fogo, azul = Punho Elétrico, roxo = Singularidade) com anel pulsando. Com
  StreamingEnabled o cliente não vê orbes distantes, então o servidor replica a posição de cada uma em `ReplicatedStorage.LootMarkers`
  (um `Vector3Value` por orbe, atributo `PowerId`; some quando a orbe é coletada ou na limpeza);
- **alertas de coleta**: quem segura F numa orbe fica exposto num ponto vermelho piscando, que continua um tempo depois (15 s depois de
  coletar, 5 s se cancelou). `ReplicatedStorage.LootAlerts`, tempos em `Config/Loot` `Orb`;
- você (bolinha ciano com a ponta na direção da câmera) e o gás (roxo). **Não há marca de zona segura nem da próxima zona**, nem no
  mundo: só o gás;
- na queda, a linha e o ponto estimado de pouso (o `DropController` chama `MapUI.SetLanding`).
Todos os jogadores veem todas as orbes soltas (decisão de design: achar poderes estava difícil). Para esconder, é só filtrar em
`LootService` antes de criar o marcador.

