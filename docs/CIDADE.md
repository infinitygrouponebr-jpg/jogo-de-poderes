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
- Pool: `Workspace.LootPoints` (1.485 pontos ao ar livre, com caixa livre de 8 x 5 x 8 studs acima de cada um e 45 studs entre si;
  188 de tier 2 nos quarteirões do centro e nos distritos de prédios). Gerador: `tools/studio/gerar_pontos_cidade.luau`.
- Por partida: `jogadores x 2,5` orbes (mín. 8, máx. 60) = **50 para 20 jogadores**, escolhidos do pool com afastamento mínimo de 150 studs
  (relaxa 30% por rodada se não couber) e 30% nos pontos de tier 2.
- Conta: 50 orbes em 5,76 milhões de studs² -> orbe mais próximo de um ponto qualquer a ~165 studs (7 s correndo a 22 studs/s). Medido no
  Studio com 5 sementes: 50 orbes, distância mínima entre orbes 150 a 157, distância média até o orbe mais próximo 152 a 169 studs.
  Com 8 jogadores, 20 orbes (~275 studs); com 2, 8 orbes.
- Depois do começo o loot vem das mortes (poderes viram orbes) e dos eventos (meteoros, cristais, dentro da zona atual).

## Zona
Raios 1200 -> 840 -> 560 -> 320 -> 140 -> 40 (mesmas proporções da arena antiga de 170), tempos e dano iguais.

## Lobby
`Workspace.SpawnPoints`: 21 `SpawnLocation` (Neutral, invisíveis) em volta de (340, 0, 60), em chão livre.

## Queda
Ver `docs/CHANGELOG.md` (2026-12-07). Altitude 800 studs, três modos (planar, mergulho, frear) e, sem paraquedas, pouso de impacto
automático nos últimos 110 studs (a energia das mãos e dos pés amortece a descida, sem dano).

## Gás (zona)
O gás cor de rocha fecha o mapa e o chão fora da área se desfaz em fissuras: `Client/VFX/ZoneVisuals` (só visual, no cliente). O dano
continua no `ZoneService` (servidor). Raios e tempos em `Config/Zone`.
