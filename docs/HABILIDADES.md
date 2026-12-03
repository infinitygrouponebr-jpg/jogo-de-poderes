# Relatório das habilidades (poderes)

Estado em 2026-12-03. Os valores vêm de `ReplicatedStorage.Shared.Config.Powers.<Id>`. O servidor resolve os
números por nível e escolha (`Shared.Utilities.PowerStats.Resolve`) e o comportamento fica em
`ServerScriptService.Server.Powers.Behaviors.<Archetype>`. O cliente só desenha (VFX em `Client.VFX`).

## Regras gerais

| Regra | Valor |
|---|---|
| Espaços de poder (Q / E / R) | 3 |
| Energia | 100, regenera 6/s, pausa 0,8 s depois de lançar |
| Intervalo mínimo entre dois poderes (anti-spam) | **0,8 s** (servidor e cliente) |
| Limite de pedidos `CastPower` | 8 por segundo |
| Maior dano de um golpe só | 60 |
| Resistência máxima | 20 % |
| Controle (stun/root) | no máximo 2 s; retorno decrescente 100 % / 50 % / 25 % em 8 s; imunidade de 0,75 s depois |
| Fadiga de defesa | escudo/reflexo não reativa antes de max(1,5 s, duração × 1,5) |
| Projéteis | até 150 ativos, vivem até 6 s; explosão causa 60 % do dano; cadeia causa 70 % (até 18 studs) |
| Evolução | nível 1 → 3; no nível 2 o jogador escolhe 1 de 3 opções |

**Como mirar:**
- **PC:** Q / E / R lançam para o cursor. Com **Ctrl** a câmera trava no ombro e o poder vai para o centro da tela.
- **Celular:** o botão **MIRA** (retícula, acima do AGACHAR) é o mesmo Ctrl. Travado, a câmera fica no ombro e a
  retícula original aparece no centro. Em qualquer modo não existe mira automática: o poder vai para onde a câmera
  aponta (centro da tela) e quem mira é o jogador, movendo a câmera com o dedo.

## Poderes em uso no loadout de teste (Q, E, R)

### Q: Projétil de Fogo (`Fireball`)
- Ataque, arquétipo `Projectile`, comum.
- **Dano** 22 no alvo atingido e **explosão em área de raio 6** desde o nível 1: 13,2 de dano (60 %) em quem estiver
  perto. A explosão acontece ao acertar alguém, o chão/parede ou no fim do alcance. O alvo do acerto direto não
  leva o dano da área em dobro.
- Alcance 70, velocidade 90, raio do projétil 1,2.
- Recarga 3,5 s, energia 18, **preparação 0,5 s** (lançamento aos 0,5 s), interrompível.
- **Nível 2:** dano ×1,1. **Nível 3:** área de raio 9.
- **Escolhas:** Mais dano (+15 % dano, +25 % custo) / Mais rápido (+30 % velocidade) / Mais alcance (+30 %).
- **Fraqueza:** velocidade média e trajetória reta.
- **Visual:** `FireballVFX` (bola em camadas + explosão com marca no chão do mesmo tamanho da área). O personagem toca a
  animação de lançamento `PowerLaunch` sincronizada com o disparo.

### E: Punho Elétrico (`ElectricFist`)
- Ataque, arquétipo `ElectricFist`, comum. Serviço: `Server.Combat.ElectricFistService`.
- Fica **7 s** ativo: cada soco que acerta causa **+3** de dano elétrico. O último golpe do combo (ou o golpe pesado)
  solta um **raio em cadeia** de 9 de dano no inimigo mais próximo (até 14 studs), com stun de 0,35 s.
- Com o punho ativo, a **esquiva vira descarga elétrica**: 2 cargas. Quem estiver no caminho do dash (largura 4,5)
  leva 12 de dano e stun de 0,45 s. As cargas têm 0,35 s de intervalo, e o caminho é limitado a 40 studs.
- Recarga 13 s, energia 25, **preparação 0,45 s** (palmas aos 0,36 s, ativação aos 0,45 s), interrompível.
- **Nível 2:** dano ×1,35, cadeia ×1,2. **Nível 3:** todo golpe solta raio em cadeia.
- **Escolhas:** Carga mais longa (×1,4) / Mais descargas (×1,5) / Recarga menor (×0,8).
- **Visual:** as duas mãos ficam com as mesmas camadas do rastro do dash elétrico (raio, raio escuro, faíscas, linhas
  de velocidade, pontinhos e luz azul) **durante toda a duração**, deixando rastro quando a mão se mexe. Na ativação,
  sai uma explosão elétrica em cada mão. O atributo `ElectricFistUntil` (hora do servidor) liga e desliga o efeito.

### R: Singularidade (`Singularity`)
- Controle, arquétipo `Singularity`, raro.
- Lança uma esfera (alcance 55, velocidade 65). No ponto de impacto abre um **buraco negro por 2,4 s** que:
  - **puxa jogadores** num raio de 20 (velocidade 24) com 3 de dano a cada 0,5 s e interrompe conjurações;
  - **puxa blocos e objetos** num raio de 24 (até 20 objetos, tamanho até 16 studs), em órbita.
- No fim, **explode**: 22 de dano num raio de 10 e **arremessa** jogadores (85 para fora + 32 para cima) e objetos para
  longe, com giro. Os blocos fixos do mapa voltam sozinhos ao lugar 7 s depois.
- Para não ser puxado, use a tag `NoSingularity` (o Baseplate e o SpawnLocation já ficam de fora).
- Recarga 15 s, energia 30, **preparação 0,7 s** (lançamento aos 0,7 s), interrompível.
- **Nível 2:** dano ×1,2. **Nível 3:** atração, objetos e duração maiores.
- **Escolhas:** Atração maior (×1,3) / Explosão mais forte (dano ×1,3, empurrão ×1,25) / Recarga menor (×0,8).
- **Visual (`SingularityVFX`, feito com a skill de VFX):**
  - **abertura:** núcleo, disco de acreção girando, anéis encolhendo e sucção de partículas;
  - **explosão:** flash, anéis claro e escuro, onda de choque, raios, estilhaços, fumaça e tremida de câmera.

## Outros poderes do jogo (aparecem no loot)

| Poder | Tipo | Números principais | Recarga / energia / conjuração | Nível 3 |
|---|---|---|---|---|
| Teleporte (`Teleport`) | Mobilidade, `Blink`, raro | alcance 30, para em paredes | 10 s / 30 / 0,15 s | alcance ×1,2 |
| Explosão Sísmica (`SeismicBlast`) | Ataque, `AreaBurst` na mira, raro | 35 de dano, raio 10, alcance 30 | 12 s / 40 / 0,9 s | dano ×1,15 |
| Onda de Repulsão (`RepulsionWave`) | Controle, `AreaBurst` em volta de si, comum | 4 de dano, raio 14, empurrão 55, stagger 0,3 s | 12 s / 30 / 0,2 s | dano 10, empurrão ×1,2 |
| Reflexão (`Reflection`) | Defesa, `Reflect`, raro | reflete projéteis por 1,5 s no dono, com o mesmo dano | 16 s / 30 / 0 | dano refletido ×1,25 |
| Prisão de Gelo (`IcePrison`) | Controle, `Projectile`, raro | 6 de dano + root 1,5 s, velocidade 70 | 14 s / 35 / 0,4 s | explode em área de raio 8 |
| Lança Elétrica (`ElectricLance`) | Ataque, `Projectile`, comum | 18 de dano, alcance 80, velocidade 140 | 4,5 s / 22 / 0,35 s | explode em área de raio 6 (escolha "Chain" atinge um 2º alvo) |

O arquétipo `Dash` e o behavior `Shield` existem no código, mas nenhum poder atual usa. O antigo
`EnergyBarrier` foi substituído pela Singularidade.

## Combate corpo a corpo e movimento (contexto)

- **Golpes:**
  - Combos de 5 leves, ou N leves + 1 pesado.
  - **PC:** clique = leve; segurar 0,32 s = pesado.
  - **Animações:** do **MMA Animation Pack** (R6), misturando Boxe, Muay Thai, Karatê e MMA. As reações de quem apanha
    também vêm do pack (`Config.Melee.MMA`, `CombatController`, `HitReactions`).
- **Bloqueio (botão direito / F):**
  - Levantar a guarda custa 8 de stamina, e segurar drena 7/s. Cada golpe defendido custa 14.
  - Só defende golpes **pela frente**. Golpe pelas costas ou sem stamina quebra a guarda (stun).
- **Stamina** (100, regenera 26/s após 0,8 s): esquiva 18, dash no ar 16, pulo duplo 12.
- **Anti-spam de movimento:** esquiva com recarga de **0,8 s** e dash no ar com recarga de **0,7 s**.
- **Agachar:**
  - **PC:** X. **Celular:** botão **AGACHAR** acima da esquiva, que muda para LEVANTAR e fica amarelo.
  - **Pular estando agachado levanta** e pula.
  - O sistema de deitar/rastejar foi **removido**. A **jetpack** também foi **removida** (item de loot, voo e barra de
    combustível).
- **Avatar:** R6 no padrão do rig clássico (asset 9983142905). Não usa malhas de pacote, usa a cabeça clássica, e os
  pontos de encaixe dos acessórios são refeitos para o cabelo ficar no lugar.
- **Dummy de treino:**
  - Fica no mapa, em (0, 3, -22).
  - Regenera 4 s depois de parar de apanhar, renasce 3 s depois de morrer e volta se for arremessado longe.

## Sistema de preparação dos poderes (Bola de Fogo, Punho Elétrico, Singularidade)
Fluxo: pedido → servidor valida (energia, recarga, estado) e abre a **preparação** → todos os clientes próximos recebem
`CastStart` (inimigos veem a preparação) → animação exclusiva + VFX presos às mãos crescem de 0 a 100 % → no tempo de
preparação o servidor solta o poder de verdade (projétil, bloco do punho ou esfera da singularidade).
- **Bola de Fogo (0,5 s):** braço à frente, palma para o alvo; bola de fogo cresce na mão (núcleo, chamas, brasas, chamas
  orbitando, energia sugada, luz). Lançada pelo sistema de projétil existente, saindo da posição da mão (`HandOffset`).
- **Singularidade (0,7 s):** braço para cima, palma para cima; anomalia escura acima da mão (núcleo, disco e anéis que
  encolhem, partículas sugadas, esferas orbitando, pulsos, casca de distorção).
- **Punho Elétrico (0,45 s):** os dois braços recuam, os punhos se chocam (palma) soltando arcos entre as mãos e descargas
  pelos braços, e terminam em guarda com uma descarga forte.
- **Cancelamento:** morte, eliminação, atordoamento/interrupção ou perda da capacidade de conjurar cancelam a preparação
  **e devolvem** energia e recarga. O próprio jogador não consegue cancelar por vontade própria (sem apagar a janela de
  reação do adversário). Spam é bloqueado enquanto prepara.
- Configuração: `Config/CastAnimations` (animação, instante de lançamento, mãos) e `CastTime` em cada `Config/Powers/*`.
  Animações geradas por `tools/make_cast_anims.py` (R6, marcador `Release`).
