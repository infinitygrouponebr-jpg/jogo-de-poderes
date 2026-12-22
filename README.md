# Jogo de Poderes: Battle Royale de poderes (Roblox)

Battle royale original em Roblox (R6). Os jogadores caem no mapa sem nada, coletam **orbes de poder**, evoluem cada
poder até o nível 3 com escolhas e lutam com **poderes + combate corpo a corpo + parkour** até sobrar um. Feito para
**PC e celular** (controles de toque próprios em volta do botão de pulo).

## Proposta

- **Fantasia:** cada partida monta um "kit de herói" diferente com 3 poderes encontrados no mapa.
- **Ciclo da partida:**
  1. Saltar no mapa.
  2. Coletar orbes de poder e cristais de energia.
  3. Equipar e evoluir poderes (cartas de evolução).
  4. Sobreviver à zona que fecha.
  5. Ser o último vivo.
- **Pilares:**
  1. **Leitura e contrajogo.** Todo poder tem uma fraqueza, conjuração telegrafada ou recarga. Bloqueio só pela frente.
  2. **Movimento expressivo.** Esquiva, deslizar, dash no ar, pulo duplo, corrida na parede, mantle e gancho, com
     stamina limitando o spam.
  3. **Servidor manda em tudo.** O cliente só pede e desenha. Dano, alcance, recarga e stamina são validados no servidor.
  4. **Visual estilizado.** VFX em camadas (flipbooks 4x4, brilho HDR e camadas escuras de contraste).

## Estrutura do código (`src/`)

| Pasta | O que tem |
|---|---|
| `ServerScriptService/Server/Main` | inicialização em ordem explícita |
| `.../Server/Combat` | EntityService, CombatService, MeleeService, StatusService, StaminaService, ProjectileService, ElectricFistService, FallDamage |
| `.../Server/Powers` | PowerService e um `Behaviors/<Archetype>` por tipo de poder |
| `.../Server/Match`, `Loot`, `Zone`, `Cards`, `Evolution`, `PlayerData` | partida, loot, zona, cartas, evolução, salvamento |
| `.../Server/Core` | Remotes, Feedback (eventos para o cliente), BlockyAvatar (avatar R6 clássico) |
| `.../Server/Dev` | DevTools e TrainingDummies (dummy de treino) |
| `ReplicatedStorage/Shared/Config` | Balance, Powers (um módulo por poder), Melee, Loot, Icons |
| `StarterPlayer/StarterPlayerScripts/Client` | Controllers (Cast, Combat, TouchAim, LaunchAnimation...), UI (HUD, TouchStyle, LayoutManager...), VFX |
| `StarterPlayer/StarterPlayerScripts/LXSTRZG_Movement` | sistema de movimento/parkour (moves, input, toque) |
| `StarterPlayer/StarterCharacterScripts` | Crouching (agachar), CustomShiftLock (Ctrl / mira), Animate, Turning |

Os arquivos `.server.luau` são Scripts, os `.client.luau` são LocalScripts e os `.luau` são ModuleScripts. O
caminho da pasta é o caminho no Explorer do Studio.

## Documentos

- [Habilidades: relatório técnico completo](docs/HABILIDADES.md)
- [Destruição e quarteirão de teste](docs/DESTRUICAO.md)
- [Histórico de mudanças](docs/CHANGELOG.md)

## Antes de publicar

No Workspace, remova os atributos de desenvolvimento `DevCombatAlways`, `DevAutoLoadout`, `DevNoMovementCheck` e
`DevMinPlayers`.
