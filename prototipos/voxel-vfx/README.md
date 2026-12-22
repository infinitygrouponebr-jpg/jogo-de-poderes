# Protótipo: soco em estilo voxel/pixel

Só existe no lugar de testes **"jogo de poderes"** (não está na cidade, por isso fica fora de `src/`, que espelha a cidade).

- **Onde aparece:** ao socar o `DummyTreino`. Nos outros alvos o impacto continua o antigo.
- **Soco normal:** estrela de pixels branca/vermelha/preta, faíscas, redemoinho atrás do alvo e 5 rajadas de vento no chão.
- **Golpe final ou pesado:** tudo maior, 7 rajadas, coluna de luz em blocos e um instante em preto e branco.
- **Só visual:** não muda dano, alcance nem velocidade.

## Instalação
1. `VoxelHitVFX.luau` em `StarterPlayer.StarterPlayerScripts.Client.VFX.VoxelHitVFX`.
2. Em `VFXManager`: `local VoxelHitVFX = require(script.Parent.VoxelHitVFX)` e, no começo de `defaults.MeleeHit(d)`:

```lua
if VoxelHitVFX.Handles(d) then
	VoxelHitVFX.Hit(d, folder, Settings.EffectsQuality)
	return
end
```

Ajustes no topo do módulo: `Enabled` (liga/desliga), `Targets` (quem usa), `GRID` (tamanho do pixel), `STEP` (quadros por segundo) e cores.

`simulacao.png` NÃO é captura do jogo: é um desenho feito fora do Studio com as posições e cores reais dos cubos durante o teste.

## Testado no Play (1 jogador, Studio)
5 socos com cliques reais: 5 efeitos, até 451 cubos visíveis nas amostras, 0 visíveis no fim, pior quadro 24 ms, sem erros do efeito.
Não testado: aparência dentro do Studio (captura sai preta), golpe pesado, qualidade baixa, celular, vários jogadores.
