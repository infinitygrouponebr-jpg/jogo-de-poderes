# Protótipo: efeitos em estilo voxel/pixel

Só existem no lugar de testes **"jogo de poderes"** (não estão na cidade, por isso ficam fora de `src/`, que espelha a cidade).
**Estilo aprovado pelo dono do projeto em 21/12/2026** para o novo jogo.

| Arquivo | Onde fica no Studio | O que é |
|---|---|---|
| `VoxelKit.luau` | `StarterPlayerScripts.Client.VFX` | Motor: cubos reaproveitados, grade, 24 quadros por segundo, teto de 1300 cubos |
| `VoxelHitVFX.luau` | `StarterPlayerScripts.Client.VFX` | Soco no `DummyTreino`: impacto e vento |
| `VoxelFireVFX.luau` | `StarterPlayerScripts.Client.VFX` | Todos os efeitos da Esfera Voxel de Fogo |
| `VoxelFireball.luau` | `ReplicatedStorage.Shared.Config.Powers` | O poder (mesmos números do Projétil de Fogo) |

## Esfera Voxel de Fogo
- **Esfera no chão:** chama viva com brasas girando. Ao segurar F, os cubos correm para a mão e o peito; ao pegar, espirais de fogo sobem.
- **Carga:** a chama cresce na mão, puxa energia em espiral e um círculo de pixels fecha no chão.
- **Disparo e voo:** anéis, estrela e faíscas; chama com cauda, brasas orbitando e rastro que esfria até virar fumaça.
- **Impacto:** clarão, explosão que esfria, onda colada na superfície (chão ou parede), línguas de fogo, pedaços em brasa, fumaça, marca queimada e foguinhos.
- **Em quem leva dano:** o corpo pega fogo por 1 segundo (só visual).

## Encaixes nos scripts do jogo
- `VFXManager`: `MeleeHit` chama `VoxelHitVFX.Hit` se `VoxelHitVFX.Handles(d)`; `ProjectileSpawn` usa `style.Spawn(p, size, quality, d.Direction)`
  se existir; `endProjectile` passa `pr.dir` ao `Impact`; `Hit` usa `style.Hit` no lugar do pulso branco; `Area` ignora estilos com `NoAreaPulse`.
- `PowerStyles.VoxelFireball` = `{ Spawn, Impact, Hit, NoAreaPulse = true, Scale = 1.3, ImpactSize = 6.5, Shape = "Ball", ... }`.
- `CastVFX.BUILDERS.VoxelFireball = VoxelFireVFX.CastBuilder`.
- `LootOrbVFX`: `STYLES.VoxelFireball = VoxelFireVFX.OrbStyle`; se o estilo tiver `Pickup`, `Stream` ou `Collected`, usa no lugar das partículas.
- `PowerRegistry`: poder com `Prototype = true` existe, mas não entra em `All()` (sorteio e balanceamento).
- `CastAnimations` e `Icons`: mesma animação e ícone do Projétil de Fogo. `DevTools`: 4ª esfera de demonstração em (-5, 0, -8).

## Imagens
`simulacao.png` e `simulacao-fogo.png` NÃO são capturas do jogo: são desenhos feitos fora do Studio com as posições e cores reais dos cubos.

## Testado no Play (1 jogador, Studio)
- Coleta com F e lançamentos reais no boneco, no chão e no ar; na parede só o visual, sem projétil do servidor.
- 0 cubos visíveis no fim, sem erros no console. Pior quadro: 25 ms numa rodada, 59 ms em outra com vários lançamentos.
- O dono do projeto viu os efeitos no jogo e aprovou.
- Não testado: qualidade baixa, celular, vários jogadores, golpe pesado. As suítes automáticas (CombatTests, LootTests) não foram rodadas
  depois desta mudança; `BalanceLint` sem problemas.
