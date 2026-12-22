# Destruição de prédios

Vale para a cidade inteira (`Workspace.Cidade.Predios`, tag `DestructibleRoot`). Cada prédio só é registrado quando alguém o atinge.
`ServerStorage.GerarQuarteirao` é o protótipo antigo.

## Como funciona (`Server/Destruction/DestructionService`, servidor)
- **Buraco:** `Carve(centro, raio)` tira da peça só o que está na esfera; o resto vira poucas peças grandes. A colisão é a real.
- **O que quebra:** golpe leve quebra vidro e letreiro; 5º golpe, golpe pesado, explosões, Singularidade, objeto arremessado médio ou
  pesado e corpo arremessado (6 de dano extra) abrem buraco.
- **Queda:** andar com menos de 36% da sustentação, ou parte sem ligação com o chão, treme 0,55 s e desaba. Quem está embaixo leva 22.
- **Fios dos postes:** `WireService` troca o fio esticado por uma corda presa ao poste que ficou de pé. Teto em `MaxLooseWires`.
- **Reset:** `MapInteraction.RestoreAll` devolve tudo, inclusive no meio de uma queda.
- Cacos que voam são só visuais (`Client/VFX/DestructionVFX`). Ajustes em `Shared/Config/Destruction`.

## Para um prédio novo ser destrutível
Tag `Destructible` no Model e atributo `Andares` ("0,14,26": altura de cada piso e do topo). Nas peças: `Est = true` (parede, coluna,
laje) e `Fragil = true` (vidro, letreiro). Chão: tag `NoDestroy`.
