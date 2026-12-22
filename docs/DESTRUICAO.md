# Destruição de prédios e quarteirão de teste

Estado: **em avaliação**. Só existe em `Workspace.QuarteiraoTeste` (X = 3400, longe da cidade). A cidade atual não foi alterada.

## Como testar
- Com `Workspace.QuarteiraoTeste.AbrirNoPlay = true`, o Play no Studio não inicia partida, libera o combate, equipa Fireball,
  Singularity e Chain e coloca o jogador no quarteirão. Com `false`, o Play é o normal. Fora do Studio não faz nada.
- Refazer o quarteirão (barra de comandos): `require(game.ServerStorage.GerarQuarteirao:Clone()).Build()`.

## Como funciona (`Server/Destruction/DestructionService`, servidor)
- **Buraco:** `Carve(centro, raio)` tira da peça só o que está na esfera; o resto vira poucas peças grandes. A colisão é a real.
- **O que quebra:** golpe leve quebra vidro e letreiro; 5º golpe, golpe pesado, explosões, Singularidade, objeto arremessado médio ou
  pesado e corpo arremessado (6 de dano extra) abrem buraco.
- **Queda:** andar com menos de 36% da sustentação, ou parte sem ligação com o chão, treme 0,55 s e desaba. Quem está embaixo leva 22.
- **Reset:** `MapInteraction.RestoreAll` devolve tudo, inclusive no meio de uma queda.
- Cacos que voam são só visuais (`Client/VFX/DestructionVFX`). Ajustes em `Shared/Config/Destruction`.

## Para um prédio novo ser destrutível
Tag `Destructible` no Model e atributo `Andares` ("0,14,26": altura de cada piso e do topo). Nas peças: `Est = true` (parede, coluna,
laje) e `Fragil = true` (vidro, letreiro). Chão: tag `NoDestroy`.
