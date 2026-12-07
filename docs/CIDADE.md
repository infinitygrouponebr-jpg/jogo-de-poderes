# Lugar "cidade" (mapa final)

Lugar novo na mesma experiência do jogo de poderes (placeId 84289321068174). O lugar de testes (133440619389430) continua como
estava. A cidade veio do mapa 83122185541026; o resto é o mesmo jogo (scripts deste repositório).

## O que veio da cidade
`Workspace.Cidade` e `Workspace.Condominios` (22.127 partes, 3.490 malhas, 1.846 modelos, placas, luzes), o terreno de água
(61.118 voxels), céu, atmosfera, bloom e nuvens. **Ficou de fora:** todos os scripts, a loja e os produtos expostos, os carros,
`MoveisCasa`, ProximityPrompts, partículas (fontes e chafarizes), tags e atributos de loja/casa/carro.

## Área da partida
Quadrado de 2400 x 2400 studs (|x|, |z| <= 1200) sem as montanhas da borda. `Config/Loot` `Area` = centro (0,0), raio 1200; a zona
inicial é esse círculo. 1 stud = 0,28 m, então são ~670 m de lado. Minimapa: `Config/MapGrid` (60 x 60 células de 40 studs).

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
Raios 1200 -> 840 -> 560 -> 320 -> 140 -> 40 (mesmas proporções da arena antiga de 170), tempos e dano iguais.

## Lobby
`Workspace.SpawnPoints`: 21 `SpawnLocation` (Neutral, invisíveis) em volta de (340, 0, 60), em chão livre.

## Queda
Ver `docs/CHANGELOG.md` (2026-12-07). Altitude 800 studs, três modos (planar, mergulho, frear) e, sem paraquedas, pouso de impacto
automático nos últimos 110 studs (a energia das mãos e dos pés amortece a descida, sem dano).

## Gás (zona)
O gás cor de rocha com tempestade cósmica (raios violeta, nebulosa, estrelas, destroços girando) fecha o mapa e o chão fora da área se desfaz
em fissuras: `Client/VFX/ZoneVisuals` (só visual, no cliente). O dano continua no `ZoneService` (servidor). Raios e tempos em `Config/Zone`.
