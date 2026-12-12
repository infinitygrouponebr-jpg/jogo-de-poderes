# Consumíveis consumíveis (vida e energia)

Substituem o "+35 de vida / +50 de energia" que a caixa aplicava na hora. Agora vida e energia saem das caixas como **consumíveis 3D**
que se pegam do chão, ficam na **mochila** (a mesma das cartas e poderes) e se **usam nas teclas numéricas**.

## Regras (servidor: `Loot/ConsumableService`)
- Dois consumíveis: **Health** (líquido vermelho, +35 de vida) e **Energy** (líquido azul, +50 de energia). Números, cores e nomes em
  `Config/Loot.Consumables` (`Kinds`, `Slots` = 4, `MaxStack` = 3 por slot, `UseSeconds` = 0,9, `Hover` = 1,7).
- Guardar: `ConsumableService.Grant(e, kind)` completa primeiro um slot do mesmo tipo; senão usa o primeiro slot livre. Sem espaço, o consumível
  **fica no chão** e o jogador recebe o aviso "Sem espaço para consumíveis".
- Usar: `Use(player, slot)` (remote `UseConsumable`, rate limit 6/s). Leva `UseSeconds` bebendo (o efeito e a saída do slot vêm no **fim**).
  Uma por vez (`e.UsingConsumable`); vida/energia cheias recusam (o consumível não se gasta à toa); morrer ou reiniciar a partida cancela.
  `SwapConsumable` troca dois slots (a tecla de cada um troca junto).
- Estado: `e.Consumables[slot] = { Kind, Count }`, replicado no `StateSync` (`Consumables`, `UsingConsumable`); zera no `ResetMatchState`.
- O consumível **não persiste** entre partidas e **não pode ser jogada no chão** (por enquanto).

## Do chão à mão
- **Caixa:** `Contents.Weights` não mudou (Energy 20 / Heal 10 = consumível de energia / de vida). `LootService.dropLoot` joga cartas e consumíveis em
  volta da caixa; cada consumível é um item `Kind = "Capsule"` (atributos `CapsuleKind`, `From`, `Born`), prompt "Pegar" com F na hora
  (ligado depois do salto de `Crate.CardDrop.PopSeconds`), exatamente como a carta.
- **No chão (`Client/VFX/CapsuleDropVFX`):** mesma animação da carta (salta da caixa em arco, gira 1,7 rad/s, sobe e desce 0,3 studs).
  **Luz** (`PointLight`) na cor do líquido, suave mas visível (brilho 1,9, alcance 14, pulsa ±12%), brilho que pulsa, fagulhas e anel no chão
  na mesma cor; nome de perto; clarão ao pegar (`CapsuleCollected`).
- **Modelo (`Shared/Utilities/CapsuleModel`):** tubo de vidro (1,6 x 0,6 studs) com tampas de metal, anel e líquido Neon na cor do tipo; o
  nível do líquido desce ao beber. Cabe na mão do R6 (o braço tem 1 stud). Só peças ancoradas, sem solda: `Place(cframe, fill, scale)` a cada quadro.
- **Na mão (`Client/VFX/CapsuleUseVFX`):** ao usar (`ConsumableUse`), o consumível aparece na mão direita, o braço sobe até o rosto, o líquido
  desce no tempo do uso e um clarão sobe pelo corpo no fim. Vale para jogadores e bots (todos veem); a pose é função do progresso, como a de abrir caixa.

## Interface
- **HUD:** 4 slots ao lado esquerdo da barra de vida/energia (`HUD` → "Consumables", móvel no editor de layout), ícone 3D, tecla, quantidade e
  barra de consumo; tocar/clicar também usa.
- **Mochila (B):** o inventário **se expande para a esquerda**: painel "CONSUMÍVEIS" colado ao principal (conjunto centrado), 4 slots com ícone
  3D girando, nome, efeito e quantidade. Clicar usa; arrastar sobre outro slot troca as teclas; dica ao passar o mouse.
- **Teclas:** `Use1` a `Use4` = 1 a 4 (`Keybinds`, trocáveis em Configurações); `ConsumableController` pede o uso ao servidor.

## Bots
Pegam consumíveis do chão quando cabem (`BotBrain.pickLoot`, `ConsumableService.CanHold`) e bebem o de vida abaixo de 55% de vida e o de energia
abaixo de 30% (mesma `ConsumableService.Use`, mesmo tempo).

## Testes
`Tests/LootTests`: item físico (atributos, hover, prompt, raio), pegar (longe rejeita, vai para o slot certo), empilhar até `MaxStack`,
usar (uma por vez, efeito só no fim, vida cheia recusa, slot vazio/inválido), trocar de lugar, esvaziar no reset, fragmento vira consumível.
Conferido no Play por valores e capturas de tela da interface (hotbar e painel).
