# Lugar "cidade" (mapa final)

Lugar novo na mesma experiência do jogo de poderes (placeId 84289321068174). O lugar de testes (133440619389430) continua como
estava. A cidade foi refeita em 2026-12-21, no mesmo tamanho; a antiga está guardada em `ServerStorage.CidadeAntiga`.

## O que tem na cidade (`Workspace.Cidade`)
234 quadras, 1.427 prédios destrutíveis com interior, escada e saída no telhado, 23 parques e 18 passarelas com degraus. Pastas:
`Predios`, `Ruas`, `Objetos` (dá para quebrar, pegar e arremessar), `Mundo` (chão, relevo, túneis, pontes).

Geradores em `ServerStorage` (Edit, barra de comandos, com `:Clone()` no require), nesta ordem:
1. `GerarCidade`: ruas, prédios e objetos.
2. `GerarMontanha`.`Build()`: montanha do túnel em Terrain, trilha de degraus e santuário no mirante.
3. `GerarBorda`.`Build()`: serra em volta do mapa (limite), em Terrain, com mata e rochedos.
   `GerarNatureza`.`Trocar()`, `.Pedras()`, `.Assentar()` e `.Canteiros()`: troca árvores/arbustos simples pelos modelos de
   `ServerStorage.PackNatureza`, põe pedras, assenta tudo no relevo e faz o canteiro das árvores plantadas em piso.
4. `GerarPontosEMapa`.`Loot()` e `.Minimapa()`: pontos de item e `Config/MapGrid`.

Andar livre pela cidade no Studio: `Workspace.Cidade.AbrirNoPlay = true` (não inicia partida). Deixe `false` para o jogo normal.

## Árvores e pedras (Creator Store, grátis, sem scripts)
| Asset | Criador | Uso |
|---|---|---|
| 79689531752352 | mvyasu | árvores, cerejeiras e arbustos |
| 125414030762826 | Jesuismoi_etpastoi | árvores de praça e de outono |
| 8734034621 | Glistreal | pinheiros |
| 14882871033 e 13433995306 | kkchi_team e robtheidiot | pedras |

## Área da partida
Quadrado de 2400 x 2400 studs (|x|, |z| <= 1200) sem as montanhas da borda. `Config/Loot` `Area` = centro (0,0), raio 1200; a zona
inicial é esse círculo. 1 stud = 0,28 m, então são ~670 m de lado. Mapa: `Config/MapGrid` (60 x 60 células de 40 studs, com `Heights` para o relevo 3D). Ver "Mapa" abaixo.

## Loot (20 jogadores)
- Pool: `Workspace.LootPoints`: 1.434 pontos na rua, 309 dentro de prédios, 485 em telhados (`Roof = true`) e 2 no mirante. Gerador:
  `ServerStorage.GerarPontosEMapa`.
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
`Server/Powers/MapInteraction` solta peças e deixa o entulho no chão até a próxima partida. Os prédios são cortados pelo
`DestructionService` (ver `DESTRUICAO.md`). Regras e lista de exclusões em `Shared/Config/MapInteraction`. Detalhes em `HABILIDADES.md`.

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

