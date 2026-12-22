# Histórico de mudanças

## 2026-12-22 (árvores, fios, montanhas da borda, pedras e câmera)
- **Árvores no ar:** a copa ganhava colisão ao quebrar, enganchava em volta e a árvore congelava em pé. Agora a copa não colide e a árvore
  tomba pela base; se parar em pé ou sem encostar em nada, cai de novo (`PropService.topple`). A Singularidade leva tronco e copa juntos.
- **Canteiros:** 756, um para cada árvore plantada em piso (`GerarNatureza.Canteiros`).
- **Fios dos postes** (`Server/Destruction/WireService`): poste caiu ou fio cortado, a ponta solta cai e pende do poste que ficou.
- **Montanhas da borda** refeitas em Terrain, no estilo da montanha do túnel (`ServerStorage.GerarBorda`).
- **Rochedos** deitados na inclinação, enterrados e com a cor da rocha em volta (`GerarNatureza.Rochedos`).
- **Câmera em lugar apertado** (`SmoothShiftLock/CameraSpace`): ombro encolhe ou troca de lado, aproxima sem atravessar parede, recua
  suave, sobe um pouco e apaga o corpo quando fica colada nele.
- Testado no Play: 38 árvores quebradas, 0 em pé ou no ar (antes, cerca de 7 de 36); 8 postes/fios rompidos, reset com os 948 fios e as
  árvores no lugar; câmera em 16 pontos internos x 8 direções (1.664 quadros), 0 dentro de parede e 0 com a visão tapada; 146 rochedos
  sem base no ar; uma queda e início de partida com 20 participantes, 44 fps em média no Studio.
  Não testado: celular, vários jogadores, Singularidade em cima de fios e árvores, suítes automáticas.

## 2026-12-21 (6) (protótipo: Esfera Voxel de Fogo, só no lugar de testes)
- **Poder novo "Esfera Voxel de Fogo"**, com a esfera perto do spawn. Mesmos números do Projétil de Fogo; todos os efeitos em cubos.
- **Motor comum `VoxelKit`**, usado também pelo soco voxel. Fica fora de sorteio e balanceamento (`Prototype = true`).
  Código, encaixes e testes em [prototipos/voxel-vfx](../prototipos/voxel-vfx/README.md). A cidade não mudou.

## 2026-12-21 (5) (protótipo: soco em estilo voxel, só no lugar de testes)
- **Efeito voxel** ao socar o `DummyTreino` no lugar "jogo de poderes": impacto em pixels, redemoinho e rajadas de vento no chão.
  Código e detalhes em [prototipos/voxel-vfx](../prototipos/voxel-vfx/README.md). A cidade não mudou.

## 2026-12-21 (4) (cidade nova inteira, montanha, árvores prontas)
Detalhes em [CIDADE.md](CIDADE.md).
- **Cidade refeita** no mesmo tamanho, com prédios destrutíveis, interiores, escadas até o telhado e passarelas com degraus.
- **Montanha do túnel** refeita: trilha, torii e santuário no mirante.
- **Árvores, arbustos e pedras** trocados por modelos prontos. Continuam dando para quebrar, pegar e arremessar; pedras pequenas também.
- **Bots** sobem por escadas (`BotStairs`).
- **Corrigido:** itens marcados para dentro dos prédios nasciam no telhado (`LootService.pointPosition`).
- Testado no Play: 99/99 lances de escada e 150/150 saídas de telhado; 16/16 árvores, arbustos e pedras soltos, pegos, arremessados e
  desmontados; reset sem diferenças; partida de 90 s com 20 participantes: servidor 16,7 ms em média, p99 19,9, pior 57,5.
  Suítes: CombatTests 59/59 e BotParkourTests 7/7 (antes da troca das árvores); BotTests 19/19; LootTests 119/119 (na 1ª rodada, 2 falhas
  porque o modo livre equipava poderes ao mesmo tempo); MapInteractionTests 40/42 (as 2 de entulho já falhavam antes).
  Não testado: aparência das árvores já na cidade (vistas só lado a lado, fora dela), celular, ping real, vários jogadores.

## 2026-12-21 (3) (quarteirão de teste e destruição de prédios)
Detalhes em [DESTRUICAO.md](DESTRUICAO.md). A cidade atual não mudou.
- **Quarteirão de teste** (`Workspace.QuarteiraoTeste`, gerado por `ServerStorage.GerarQuarteirao`): prédios de alturas e larguras
  diferentes, beco diagonal, passarela, praça, postes com fios, carros.
- **Destruição:** golpes fortes, poderes, objetos e corpos arremessados abrem buracos reais; prédio sem sustentação desaba.
- Testado no Play: golpe pesado, bola de fogo e Singularidade cortam o prédio; corpo arremessado atravessa a parede; 4 prédios caem
  com 11 a 16 golpes em volta (um deles com 5, batendo em outros pontos); dano de quem está dentro 100 -> 78; mesa e banco abrem buraco, cadeira e
  caixa não abriram; reset no meio de uma queda devolve todos os prédios; pior quadro 22 ms no servidor e 50 ms no cliente (1 jogador, Studio).
  Suítes: CombatTests 59/59 no mapa normal (58/59 dentro do quarteirão, na bola de fogo); MapInteractionTests 39/42 (mesmas 3 falhas de antes).
  Não testado: aparência no Studio (captura sai preta), celular, ping real, vários jogadores ao mesmo tempo, bots no quarteirão.

## 2026-12-21 (2) (objetos: encaixe na mão, arremesso com carga, desmonte e VFX)
Substitui o arremesso e a pose de segurar da entrada abaixo.
- **Encaixe:** as mãos são postas na superfície do objeto (`Props.HoldFit`, usa a caixa real do modelo) e o objeto segue as mãos no
  cliente (`CarryPose.follow`, solda `PropHold`). Objeto fino e alto (pinheiro, poste) é seguro pelo tronco.
- **Carga:** segurar GOLPE carrega (até 1,1 s, barra na tela), soltar arremessa. O servidor mede o tempo (`PropCharge` -> `PropThrow`) e
  define alcance, velocidade e dano. Leve: ~20 studs num toque, ~44 na metade, ~75 na carga cheia; médio x0,8 e pesado x0,6.
- **Desmonte:** ao acertar alguém, o chão ou algo firme, o objeto se desfaz e some (volta no reset da partida). Objeto frágil no
  caminho quebra e o arremesso continua mais lento.
- **VFX:** carga (energia + estouro na carga cheia), rastro no ar, quebra, impacto e desmonte com cacos na cor real do objeto.
- Testado no Play: distância mão-objeto 0 a 0,15 stud em 7 objetos; alcance por carga; dano no alvo; parede não é atravessada;
  atordoar/morrer solta; reset devolve tudo; mouse e teclado reais (21 e 76 studs).
  Não testado: aparência das poses/VFX (captura sai preta), celular, ping real, R15 (sem pose de braço). Sem sons.
  Suítes: CombatTests 59/59; BotTests 17/19 (as 2 de coleta rodaram fora de partida, onde `CanLoot` bloqueia);
  MapInteractionTests 39/42 (as 3 dependem do ponto sorteado: caiu numa prateleira dentro do mercadinho).

## 2026-12-21 (objetos do mapa: quebrar, pegar, arremessar, puxar com a Corrente)
- **Quebrar:** golpes corpo a corpo quebram objetos leves da cidade (lista em `Config/Props.luau`: cadeira, banco, mesa, árvore, poste,
  vaso, lixeira...). Quanto maior o objeto, mais golpes (`ceil(maior lado / 2,4)`, 1 a 8; pesado e finalizador valem 2). Ao quebrar, o
  objeto fica solto (mesma física dos poderes destrutivos: `MapInteraction`, entulho, volta ao lugar no reset).
- **Pegar:** objeto solto tem prompt "Pegar" (segurar a tecla de coletar por 0,45 s; funciona no PC e no celular). O servidor confere
  vivo, alcance, estado do objeto e que ninguém o segura. Carregar deixa o jogador mais lento (0,6x–0,92x conforme o peso).
- **Arremessar:** com o objeto na mão, GOLPE arremessa (câmera define a direção; o servidor limita direção e inclinação). Dano de 6 a 24
  pelo tamanho, escala com a velocidade, uma vez por alvo, sem aliados; pesados empurram. Objeto arremessado também quebra outros objetos.
  DEFESA com objeto na mão solta o objeto. Atordoar/morrer solta.
- **Corrente:** acertar objeto solto (ou entulho pequeno) PUXA o objeto até o jogador (`PropService.Pull`).
- **Animações:** pose de braços por IK (R6) com 4 estilos de segurar (uma mão, duas mãos, duas mãos baixo, acima da cabeça) e 4 de
  arremesso (por cima, empurrão, por baixo, impulso) escolhidos pelo tamanho/forma do objeto; VFX de quebra, golpe e impacto.
- Testado no Play (servidor): quebra por golpes reais (cadeira em 2 golpes efetivos, pinheiro em 5), pegar longe recusado, pegar perto,
  segundo pegar recusado, lentidão, direção inválida recusada, arremesso causou dano (13 em alvo a 14 studs), volta a solto, Corrente puxa
  (de 4+ studs até o dono), defesa solta o objeto, RestoreAll limpa soldas/prompts e devolve ao lugar. Cliente: pose dos braços muda e volta.
  Não testado: visual das poses e dos VFX (captura de tela sai preta), prompt/tecla no celular, ping real, queda ao atordoar/morrer, bots
  (bots quebram objetos ao bater mas não pegam).

## 2026-12-21 (combate corpo a corpo: consistência, defesa com leitura, bots justos; ícone da Corrente)
- **Golpe do jogador:** o golpe leve sai NO CLIQUE (antes só ao soltar, por causa do segurar-para-pesado). O pesado agora é a tecla
  **V** ("Golpe pesado", configurável); no celular continua segurar o GOLPE. Golpe pedido até 0,22 s antes de poder sair fica na fila
  (cliente e servidor), e a tolerância de latência subiu de 0,06 s para 0,12 s: acabou o soco animado que o servidor recusava.
  A hitbox ficou 1,5 stud mais larga e, se o alvo saiu da frente no instante do impacto, vale a direção do clique.
- **Hitstun real:** quem leva um golpe leve (sem empurrão/atordoamento) fica 0,4 s sem atacar e sem levantar a guarda
  (atributo `HitLocked`, o cliente nem toca a animação). O combo é garantido e quem bate primeiro vence a troca (o golpe em andamento de
  quem foi atingido é cancelado). Finalizador e pesados continuam empurrando.
- **Guarda:** cone de 120° (era ~170°); depois de baixar, só levanta de novo após 0,35 s; atacar com a guarda levantada derruba a guarda e
  bate (sem soltar o botão). **Defesa perfeita:** golpe que chega até 0,15 s depois de levantar a guarda é anulado (até pesado/finalizador
  que quebram guarda), atordoa quem bateu por 0,6 s e devolve 10 de stamina.
- **Bots mais justos:** pagam a stamina de cada golpe defendido (antes só o jogador pagava: guarda infinita); só reagem ao que veem (não
  "ouvem" golpe através de parede); a guarda reage só 0,25 s depois do início do golpe (não pega o 1º leve, pode aparar pesado) ou por
  antecipação; a esquiva leva no mínimo 0,2 s; a mira usa a velocidade ESTIMADA do alvo (a cada 0,25 s) e não a real; depois do
  finalizador ou de um pesado o bot recua e fica aberto por 0,6–1 s.
- **Ícone da Corrente** (assets/power-icons/Chain.png, rbxassetid://117939509863283) ligado em `Icons.luau`.
- Testado no Play (servidor): hitlock, buffer, defesa perfeita (leve e pesado), defesa normal (dano 15% e stamina), lado quebra a guarda,
  pesado quebra, atacar da guarda, direção do clique; BotTests 19/19. Não testado: sensação real com ping, celular, animações/VFX.

## 2026-12-20 (7) (Corrente: balanço sem arrastar; orbes da Troca e da Corrente com arte própria)
- **Corrente (balanço):** ao largar do chão o corpo é erguido e ganha impulso para cima (antes o atrito do chão o arrastava);
  nos primeiros 0,5 s há uma subida mínima, a gravidade pesa só 30% por 1,5 s (voo reto ao ponto, mesmo no nível do chão) e
  perto do ponto (22 studs) a trajetória se curva para ele (antes passava direto). Só solta no chão depois de ter saído dele.
  Chegada a 7 studs do ponto.
- **Orbes:** Troca = duas esferas (turquesa e violeta) que trocam de lado, casco pulsante, anéis encolhendo, sucção em
  espiral e flash a cada troca. Corrente = argola de elos de aço girando com energia carmesim correndo pelos elos.
- Testado no Play (lógica e posições); visuais não vistos (screenshot renderiza o 3D preto).

## 2026-12-20 (6) (novo poder: Corrente + correção da Troca)
- **Corrente** (`Config/Powers/Chain`, `Behaviors/Chain`, Controle, Rara, 15 de energia): lança uma corrente (projétil de efeito, 70 studs).
  **Superfície/objeto** → o dono fica pendurado e balança (pêndulo + guincho de 75 studs/s², a corda encurta 14 studs/s, direcional lateral;
  um ponto alto leva o jogador até ele; solta com o botão do poder de novo, pulo, ao chegar, ao tocar o chão ou em 6 s). A física roda no cliente
  (`Client/Controllers/ChainController`, LinearVelocity); o servidor decide ponto, tempo máximo, graça do anti-trapaça e recarga.
  **Jogador/bot/entidade** → é puxado até o dono (85 studs/s, até 1,3 s) e leva stun de 0,5 s ao chegar (aliados são só puxados). Bots usam como projétil (puxam).
  Recargas: errou 1 s; balanço 1,5 s (conta ao soltar); puxão 6 s (conta no acerto). Evolução: nível 2 −15% energia (escolhas: alcance +30%,
  recargas menores, puxão com 8 de dano); nível 3 stun +40%. Remote novo `ChainRelease` (4/s). Mesma animação de arremesso da Bola de Fogo.
- **VFX** (`VFX/ChainVFX`, estilo do pack): elos de metal de verdade (peças alternadas) numa curva da mão até a ponta, com ondulação ao ser lançada, folga que some ao
  esticar, feixe de energia carmesim com camada preta por baixo, gancho de 3 garras com núcleo e luz; clarão na mão; vento atrás de quem balança; impacto
  (anéis claro/escuro, vento preto, faíscas, fumaça); puxão com bolha de vidro (distorção sutil) e linhas de velocidade; stun com flash, anel e estrelas girando.
  Versão Alta/Baixa. Ícone provisório (estrela): prompt em `assets/power-icons/Chain-prompt.md`.
- **Troca (correção)**: agachar troca você em 0,3 s (no meio do agachar), sem limite de distância enquanto a marca durar; aviso na tela (`SwapFail`) quando falha;
  altura certa de objetos tombados e destino pisando no chão embaixo do objeto; sem chão no destino = troca cancelada; objetos soltos passam para o servidor.
- **Testes (Play, plataforma limpa):** puxão: boneco a 30 studs chegou a 2,6 studs do dono, eventos ChainFire/Pull/Stun/End, recarga ~6 s; balanço: subiu 26,8 studs
  até 7,9 do ponto (primeira versão não saía do chão: sem guincho a gravidade ganhava). **Não visto:** o visual (capturas pretas), soltar por tecla/pulo de verdade,
  celular (soltar = pulo; sem botão), bots balançando (só puxam), a Troca corrigida (não retestada: só carregou sem erro).

## 2026-12-20 (5) (escalada dos bots igual à do jogador; Troca: agachar de verdade, braço e VFX)
- **Bots sobem telhados como o jogador** (`Bots/BotParkour`): pulo → chute na parede (Wall Jump Flip) → pulo duplo (Flip Spin) → escalada de borda
  (Ledge Vault), com as alturas do `MovementConfig` (7,2 + 6 + 7 + borda de 5,6) e os mesmos clipes publicados. Antes subiam a fachada reto como aranha (17 studs/s).
  Agora só sobem telhados de até 24 studs (o que um jogador sem gancho alcança): 38 de 313 pontos de telhado (antes iam até 75).
  O plano mede a fachada em 3 alturas (usa a face mais saliente: prédios MeshPart têm colisão em caixa) e testa a coluna com uma esfera do tamanho do corpo.
  Durante a subida só a raiz do bot colide (grupo `BotClimb`): os mortais encostavam cabeça/tronco na parede e o atrito comia o pulo duplo.
- **Troca: agachar agacha de verdade** (`Crouching`, BindableEvent `SwapCrouch`, teclado e botão do celular): o personagem abaixa na hora, a troca acontece no fim
  da ativação (1 s) já agachado, e ele levanta sozinho 1,15 s depois.
- **Troca: animação de disparo no braço**: a mesma animação de arremesso de uma mão da Bola de Fogo (`CastAnimations.Swap`), no ritmo do CastTime 0,35 s; o disparo
  sai da mão (`Behaviors/Projectile.HandOrigin`).
- **Troca: VFX novo do disparo** (`SwapVFX.Build/Impact`, estilo do pack): núcleo turquesa com borda escura, vórtice turquesa e preto girando em sentidos opostos,
  faíscas sugadas, anel de dobra, rastro e luz; impacto pequeno (anel, vento preto, faíscas). **Distorção sutil depois da troca** nos dois pontos: bolha de vidro que
  refrata o fundo e some + casca de campo de força turquesa fraca + linhas de luz puxadas. (O vidro é ligado depois de entrar no mundo: o ZoneVisuals troca vidro
  novo por plástico na partida.) `VFXManager` passa a direção do voo para `Build` (a cauda da Bola de Fogo também passa a seguir o voo).
- **Testes (Play):** BotParkourTests 7/7 (9/9 subidas de 12 a 24 studs, 9/9 descidas, cérebro buscou orbe de telhado pela escalada); nenhum bot ficou no grupo
  `BotClimb`. Troca: agachar pelo evento real abaixa em 0,1 s, troca em ~1,0 s, levanta em ~1,2 s; disparo nasce na mão (1,46; 0,83; −3,76); Build/Impact/Done sem erro
  (7 emissores no Alto, 6 no Baixo), bolha continua vidro durante a partida. **Não visto:** o visual em si (capturas pretas), a animação tocando nos outros clientes,
  tecla/botão físicos (usei o evento que eles chamam), celular. Bots que usam a Troca não agacham (só trocam).

## 2026-12-20 (4) (Troca refeita: disparo de marca + agachar + tempo de ativação)
- **A marca agora é um DISPARO** (projétil turquesa, 75 studs/s, alcance 55, conjuração 0,35 s, 12 de energia, recarga 1 s) que precisa ACERTAR o alvo:
  jogador/bot ou objeto solto. Errou = nada marcado. A marca dura 6 s e é vista por todos.
- **2º disparo em outro alvo** → os dois marcados trocam de lugar (ex.: inimigo ↔ objeto). **Agachar com um alvo marcado** → VOCÊ troca com ele
  (tecla de agachar no PC; no celular o botão AGACHAR vira TROCAR em turquesa). Remote novo `SwapActivate` (limite 3/s).
- **Tempo de ativação de 1 s** (`ActivationDelay`): os dois alvos piscam com a marca girando rápido; a troca usa a posição de cada um no fim. Não dá para
  disparar de novo durante esse tempo. Recarga ao ativar: você↔objeto 4 s, você↔jogador 10 s, alvo↔alvo 14 s; marca vencida 2 s.
- `ProjectileService`: projétil pode ter `OnHit` (efeito em vez de dano). HUD: com marca, o ícone vira "trocar os dois" e o nome "Agache: trocar".
- Bots: com pouca vida e inimigo perto, disparam num objeto solto longe e "agacham" para trocar com ele.
- **Testes (Play, plataforma limpa criada só para o teste):** lint ok; disparo no céu não marca (gasta 12); marcar + agachar troca só depois de 1 s
  (recarga ~10); dois disparos trocam boneco ↔ caixa depois de 1 s (recarga ~14); 3º disparo durante a ativação recusado; marca vence; agachar pelo
  cliente (remote) troca; ícone do botão muda. **Não testado:** apertar a tecla/botão de agachar de verdade (testei o remote que eles chamam), bots usando,
  o visual (capturas pretas), celular. Na cidade, paredes bloqueiam o disparo (esperado).

## 2026-12-20 (3) (novo poder: Troca, protótipo)
- **Troca** (`Config/Powers/Swap`, `Behaviors/Swap`, Controle, Rara): 1º aperto MARCA um jogador/bot ou objeto solto (até 45 studs, com linha de visão; marca visível
  para todos por 4 s); 2º aperto troca de lugar com ele. Com a marca num jogador, apertar MIRANDO OUTRO jogador troca os dois entre si. Sem dano.
  Custos: marcar grátis; você↔objeto 10 de energia/4 s; você↔jogador 20/10 s (conjuração 0,3 s); par 30/14 s (0,3 s). Marca vencida: 1,5 s de recarga.
  Objetos: peças sem âncora (fora de personagens/loot, sem juntas) e o entulho da Singularidade; tamanho 1,5–30. Pode trocar alguém para o gás ou para o alto (decisão).
  Evolução: nível 2 custa 15% menos (escolhas: alcance +30%, recargas −20% ou a troca atordoa 0,3 s); nível 3: trocar com quem você acabou de socar devolve 40% da recarga.
- **PowerService**: comportamento pode ter `Plan()` que decide energia/recarga/conjuração de cada uso; o HUD mostra a recarga real do último uso (`CooldownLen`).
- **Cliente**: `VFX/SwapVFX` (marca girando sobre o alvo, clarão turquesa com camada escura nos dois pontos e faixa entre eles); o botão troca de ícone sozinho
  (marcar → confirmar → trocar os dois quando a mira está noutro personagem). Ícones em `assets/power-icons/Swap*.png` (ids em `Swap-ids.md`). Cor no mapa: verde-menta.
- **Bots**: usam a Troca só para fugir (vida < 35% e inimigo a menos de 18 studs): marcam um objeto solto a 20+ studs, mais longe do inimigo, e trocam.
- **Testes (Play, script temporário):** lint ok; sem alvo recusa; marcar grátis; você↔boneco inverte as posições (20 de energia, 10 s); par inverte os dois (30, 14 s);
  você↔caixa solta (10, 4 s); marca vencida some e deixa 1,5 s. Cliente: ícone mudou para "confirmar" e a marca apareceu sobre o alvo.
  **Não testado:** ícone "trocar os dois" (precisa mirar com a câmera), bots usando a Troca, o visual (as capturas de tela saem pretas), celular de verdade.

## 2026-12-20 (2) (balanceamento aprovado: cura, Punho, Singularidade, bots para iniciantes, cartas, simulador)
- **Mais cura nas caixas** (`Config/Loot`): pesos Carta 50→40, Fragmento 20→15, Vida 10→25 (Energia 20). ~7–8 consumíveis de vida por partida em vez de ~3.
- **Regeneração natural bem sutil** (`Balance.Health.PassiveRegen`, laço em `CombatService`): 0,5 de vida/s, só depois de 10 s sem levar **nem causar** dano, e só até 40% da vida
  máxima. Não substitui consumíveis nem Vampirismo. A carta Recuperação continua desligada (`Cards.Regen.Enabled = false`). Abater alguém **não** cura (decisão: talvez vire carta).
- **Punho Elétrico nível 3**: o raio dos golpes comuns sai com 50% do dano (`ChainEveryFraction`); o golpe final continua inteiro. Obs.: o raio só acerta OUTRO inimigo perto do alvo.
- **Singularidade**: explosão 22 → 18.
- **Cartas de vida**: teto 30% → 20%; Vitalidade 6/9/12% → 4/6/8% (regra "nenhuma carta passa de 50% do teto").
- **Bots que protegem o iniciante** (`Config/Bots.Adaptive`, `BotService.TierWeights/SkillProfile`): com menos de 5 partidas, 70% Fáceis / 30% Normais / 0 Difíceis; quem nas
  últimas 5 nunca ficou no top 5 e fez menos de 3 abates: 55/40/5. Vale o jogador real mais iniciante do servidor.
- **Simulador refeito** (`Tests/BalanceSim`): soco + Fogo/Punho/Singularidade em todos os níveis e escolhas (teto teórico 1x1). O antigo quebrava com só 3 poderes (1 combinação).
- **MatchLog**: cada abate registra quanto durou a luta e com quanta vida o matador ficou; média no relatório.
- **Testes (Play, script temporário no jogo):** regeneração 5/5 casos certos; perfil de bots "Novice" 70/30/0; CardTests 24/25 (a falha "Precisão" acontece só no lobby, onde o
  combate fica desligado; na partida passou). Valores do Punho e da Singularidade conferidos só pelo simulador, não numa luta real. Não vi uma partida inteira com os bots novos.
- Achado: `execute_luau` no servidor carrega cópias dos módulos (com seus próprios laços); testes de estado do jogo devem rodar num Script temporário dentro do jogo.

## 2026-12-20 (nome "consumíveis" + mergulhar/frear nos botões)
- **"Cápsulas" viraram "consumíveis"** em todos os textos do jogo e nos docs (`docs/CAPSULAS.md` → `docs/CONSUMIVEIS.md`). Nomes de código (`Capsule*`) ficaram iguais.
- **Queda inicial: AGACHAR = mergulhar e ESQUIVA = frear** (toque e teclado). No celular os botões Agachar/Esquiva trocam o nome para MERGULHAR/FREAR e mandam
  `DropDive`/`DropBrake` ao `DropController` (sem ações de kit durante a queda); no teclado, as teclas de Agachar (X) e Esquiva (C) fazem o mesmo, além de W/S.
  `Crouching.client` ignora a tecla enquanto `MovementLock`. Ao pousar os botões voltam ao normal. Conferido no Play: botão Agachar → mergulho (vy -85), botão Esquiva → freio (vy -22),
  soltar volta a planar, X mergulha, depois do pouso X agacha de novo. LootTests 119/119.
- **Efeitos de tela cheia no celular com entalhe**: a vinheta vermelha de vida baixa, o flash de dano, a vinheta de agachar e a tinta do gás ficavam recuados (área segura do aparelho).
  Agora `CombatFeedbackUI`, `DamageScreen`, `Crouching` e a nova `ZoneTint` (a tinta saiu da `ZoneUI`) usam `ScreenInsets = None` e cobrem a tela inteira. Conferido no Play: quadros da vinheta de ponta a ponta.
  Não testei num aparelho/simulador com entalhe de verdade.
- **Mapa pequeno mais limpo**: pontos de 3 px no celular (4 no PC), sem borda branca e um pouco transparentes (o mapa grande continua igual); o indicador do jogador ficou maior (`MapUI`).
- **Celular: o botão de GOLPE vira também um analógico de mira** (`Controllers/AttackAim`, ligado em `CombatController`). Segurando o botão, o lugar do dedo em relação a onde tocou
  é a direção: dedo à direita = câmera, corpo e mira viram à direita e continuam girando enquanto o dedo ficar ali (até ~210°/s a 80 px do ponto de toque, mais devagar perto do centro);
  dedo para cima/baixo inclina (até ~110°/s); de volta ao ponto de toque, para. O corpo vira junto para onde a câmera olha (o golpe sai na direção do corpo, que o servidor já usa);
  soltar bate como antes. O giro entra na própria câmera padrão (`CameraInput.getRotation` do PlayerModule embrulhado), com os limites de inclinação, zoom e colisão de sempre:
  girar o CFrame da câmera direto não funciona (a câmera padrão desfaz no mesmo quadro). Tocar sem sair de 12 px não mexe na câmera. Enquanto mira, o golpe pesado automático
  (segurar parado) fica de lado. Quem está com a mira travada (botão MIRA) não tem o corpo tocado.
  Conferido no Play com um botão de teste (este Studio não está em modo toque) ligado ao módulo no jogo: 80 px à direita girou ~170°/s, voltar ao ponto de toque parou, 70 px para cima
  inclinou até o limite da câmera, soltar devolveu o AutoRotate. **Não testado** no botão real nem num celular de verdade.

## 2026-12-19 (consumíveis de vida e energia + caixa vira para o jogador)
- **A caixa abre para o lado de quem abre** (`LootService.faceCrateTo`): ao segurar F a caixa gira ~0,25 s até a borda livre da tampa apontar para o
  jogador (antes o giro era aleatório e a tampa podia abrir de costas). Teste novo no `LootTests`. Não visto na tela.
- **Consumíveis** (`docs/CONSUMIVEIS.md`): vida (líquido vermelho) e energia (azul) deixam de ser aplicadas direto pela caixa; saem como consumíveis 3D
  físicos (mesmo salto, giro e F das cartas, com luz na cor do líquido), vão para a mochila (4 slots, 3 por slot) e se usam nas **teclas 1 a 4**
  (leva 0,9 s; o consumível aparece na mão e o braço sobe). O inventário se expande para a **esquerda** com o painel de consumíveis e há uma barra de 4 slots no HUD.
  Bots pegam e bebem consumíveis. Novos: `ConsumableService`, `CapsuleModel`, `CapsuleDropVFX`, `CapsuleUseVFX`, `CapsuleIcon`, `ConsumableController`.
- Caixas nascem em pontos aleatórios do mapa a cada partida (conferido no Play: sementes diferentes dão posições e giros diferentes, espalhadas pelo mapa).

## 2026-12-18 (abrir caixa com animação + pouso da queda)
- **Animação de abrir a caixa** (`Client/VFX/CrateOpenPose`, R6): enquanto segura F o corpo inclina para a caixa, os braços alcançam, tremem no trinco
  e levantam a tampa; é uma função do progresso (tempo / `Seconds` do `CrateChannel`), então termina exatamente quando a caixa abre, qualquer que seja
  `Crate.CollectSeconds`. Vale para jogadores e bots (todos veem). O jogador local vira o corpo para a caixa (sem Shift Lock). Solta em 0.28 s se
  abriu, 0.14 s se cancelou. Medido no Play (hold de 1.2 s): pose chega em p = 1.00 no mesmo instante do evento `CrateOpened` (1.20 s depois do
  começo); tronco inclina 14°, mão sobe de -0.5 para +1.4 studs ao levantar; o olhar vai de 179° para 0° da caixa em ~0.25 s.
  Não visto na tela (a captura do ambiente não desenha o 3D).
- **Pouso da queda do primeiro spawn sincronizado** (`Client/VFX/DropVisuals`): o servidor só tirava o `DropPhase` na próxima consulta (a cada 0.25 s,
  mais a rede), então a pose de pouso, a onda de choque, o estrondo e o tremor chegavam até ~0.5 s DEPOIS de os pés encostarem (medido: `Landed` em
  18.28 s, impacto em 18.80 s). Agora cada cliente detecta o toque pelo próprio chão (raiz a ≤ 3.4 studs) e nesse quadro solta a pose (0.14 s) e
  dispara o impacto; o `DropPhase = nil` do servidor virou só reserva. Medido de novo: impacto 35 ms depois de `Landed`, pose solta 0.14 s depois.

## 2026-12-17 (artes das 7 cartas)
- **As 7 cartas de atributo têm arte** (imagens enviadas pelo usuário em `assets/card-art/art/`) e agora saem como **carta de verdade**: `tools/make_card_frames.py`
  monta moldura com cantos cortados, plaquinha "ATRIBUTO", arte, faixa com o nome e plaquinha do atributo (`assets/card-art/cards/*.png`, 768x1052).
  A raridade continua só na cor da aura (a imagem não a mostra). A carta no chão mostra a imagem inteira, sem fundo nem contorno (`CardDropVFX`);
  ids em `Icons.cardArt`. Conferido no Play: as 7 cartas montam a imagem 260x360 e os 7 assets carregam (`PreloadAsync` = Success).
  Não visto na tela.

## 2026-12-16 (cartas físicas)
- **As cartas saem da caixa e caem no chão** (`docs/CAIXAS.md`, "Cartas no chão"): ao abrir a caixa, cada carta sorteada salta em arco e cai em
  volta como item físico (F na hora para pegar; com as 8 cartas cheias ela fica no chão). A carta é uma placa que gira devagar e sobe e desce
  de leve, com **aura na cor da raridade** (Comum branca, Rara azul, Épica roxa; mais rara = brilho, luz e anel maiores). Energia, vida e
  fragmento continuam entrando direto. Bots também pegam as cartas. `Client/VFX/CardDropVFX`, `Config/Cards.RarityColors`, `Icons.CardArt`.
  **A arte das 7 cartas ainda não foi aplicada** (aguardando as imagens; até lá a carta mostra o ícone do atributo e o nome).
  Testes (Play): LootTests 101/101, CrateBotTests 12/12. Não visto na tela (a captura do ambiente não desenha o 3D): aparência, salto e aura
  precisam de olho humano; conferi por valores no cliente que giram, flutuam e têm a cor da raridade.

## 2026-12-16 (caixas de suprimentos)
- **Caixas de loot pelo mapa** (modelo `Crate_Weapon_Rig`, asset 96704554545475, em `ServerStorage.LootCrate`; ver `docs/CAIXAS.md`): ~1 por
  jogador (6 a 24), 25% em telhados, afastadas das orbes e entre si. Abrem segurando F como a orbe (expõe no mapa, cancela com dano) e dão
  1 ou 2 coisas pela taxa configurada em `Config/Loot.Crate.Contents.Weights`: carta de atributo (50%, raridade 55/33/12), fragmento de
  evolução (20%), energia (20%) ou vida (10%). A tampa levanta ao abrir. Soma-se às orbes (que não mudaram); bots também abrem.
  Cliente: barra de abertura, brilho e som (`VFX/CrateVFX`), ponto dourado quadrado no mapa (`MapUI`).
  Testes (Play): LootTests 89/89, CrateBotTests 8/8 (bot abriu uma caixa no chão e uma em telhado), BotTests 19/19, CardTests 25/25,
  MatchTests 29/29. **Não visto na tela** (a captura deste ambiente não desenha o 3D nem os ícones): tamanho (escala 1,6), tampa, barra,
  brilho e som precisam de olho humano.

## 2026-12-16 (deslizar = correr + agachar)
- **Deslizar agora é correr + agachar** (PC: Shift/correndo + X; celular: botão AGACHAR). Antes só deslizava no sprint (depois de 1 s
  correndo, velocidade 29+) e, no celular, quem deslizava era o botão de esquiva. Agora `Moves/Slide` aceita a partir da velocidade
  de corrida (run, 21+) e exige o corpo realmente em movimento (parado + agachar só agacha). `Crouching.client` não agacha mais quando
  a tecla desliza. `TouchControls`: ESQUIVA volta a só esquivar (ou dash no ar); AGACHAR vira DESLIZAR (anel verde) correndo, segurando
  mantém (jato/slide-hop como antes), e agacha/levanta quando não está correndo.
  Testado em Play (teclado injetado): parado + X agacha; correndo + X desliza (RiftState Sliding, sem agachar). Não testado: andando
  sem correr + X (o Shift injetado ficou preso) e o botão de toque. Um slide que começa na velocidade de corrida, sem o boost (dentro de 1 s
  do slide anterior), dura bem pouco.

## 2026-12-15 (bots sobem nos telhados)
- **Bots pegam as orbes de telhado** (`Server/Bots/BotParkour`, ver `docs/BOTS.md`): antes ignoravam as 313 orbes de telhado (o
  Pathfinding não liga chão a telhado). Agora planejam a subida pela fachada (79% dos pontos, 247/313), andam até a base, escalam com
  a animação de escalada do jogador, e depois descem pela borda. Integração no `BotBrain` (loot de telhado, descida automática quando
  não há mais o que fazer lá em cima, troca de fachada se a subida falhar) e `BotAnim.SetClimb`.
  Testes (jogo real, Script temporário): `BotParkourTests` 7/7 (9 subidas+descidas de 19 a 74 studs, e um bot buscou sozinho uma orbe
  de telhado em 13-38 s pelo cérebro); `BotTests` 19/19; console sem erros. **Não visto na tela:** a aparência da escalada (animação
  e movimento) nem partidas longas com vários jogadores. Limites: 66 telhados sem fachada utilizável seguem ignorados; bots não levam
  dano de queda.

## 2026-12-14 (ícones das orbes encobertos pela névoa)
- **Ícone do poder sobre a orbe encoberto pela névoa** (`VFX/LootOrbVFX`): o BillboardGui comum não escreve profundidade, então a
  Atmosphere do jogo o "esmaecia" conforme o que está atrás (olhando para o horizonte, névoa por cima do ícone). Agora o ícone é
  `AlwaysOnTop` (nítido) e a oclusão é feita à mão: a cada ~0,12 s cada orbe confere a linha de visão câmera → ícone (raycast ignorando
  peças invisíveis, o próprio personagem e os visuais das orbes); atrás de parede/água o ícone some com fade. Tamanho acompanha a
  distância (30–52 px), alcance 160 studs.
  **Hipótese, não confirmada na tela:** a captura do Studio não desenha BillboardGui (nem um quadrado vermelho de teste), então só
  conferi os números (ícone habilitado/tamanho/oclusão coerentes com um raycast próprio, sem erros no console).

## 2026-12-13 (bug dos ícones na fonte, placar final novo)
- **Bug: ícones/corpos de orbes "nascendo" na fonte do parque.** Causa: `LootOrbVFX` criava as peças de cada orbe em (0,0,0) e só o `update`
  as levava ao lugar, e isso só acontecia com o jogador a menos de 130 studs. Toda orbe mais longe ficava empilhada na origem do mundo
  (corpo, fragmentos do Punho e, desde o ícone novo, o ícone flutuando). O ponto (0,0,0) fica ~150 studs atrás da fonte (0,-150): vinha dali o
  brilho vermelho/laranja visto através da água. Agora cada orbe nasce na posição da base. Antes: 54 de 54 orbes na origem; depois: 0 de 65
  e 0 peças na origem. (Bug antigo, só ficou visível com o ícone.)
- **Placar final redesenhado** (`UI/ResultUI`): faixa do vencedor, cartão "Você ficou em Nº de M" com eliminações/dano/recompensa, tabela com
  colunas de largura fixa (cabeçalho e linhas usam a mesma tabela `COLS`, sem desalinhar), medalhas ouro/prata/bronze, linha do jogador
  destacada com etiqueta VOCÊ e rolada até ela, melhor eliminação/dano em dourado, zeros apagados, poderes como ícones (arte nova), entrada
  suave. Conferido em Play com resultado de teste (20 jogadores, jogador em 4º e em 17º): sem texto cortado, sem peça fora da linha, rolagem
  até a linha do jogador, captura do Studio conferida. Não testado: celular/tablet de verdade e resultado de partida real.

## 2026-12-12 (ícones dos poderes)
- **Arte própria nos 3 poderes:** a imagem com os 3 ícones (Bola de Fogo, Punho Elétrico, Singularidade) foi separada em `assets/power-icons/*.png`
  (512x512, cantos arredondados) e enviada ao Roblox; ids em `Shared/Config/Icons` (`PowerFireball`, `PowerElectricFist`, `PowerSingularity`;
  `ForPower` aponta para eles). Como a arte é colorida, `Icons.PowerTint(powerId, cor)` devolve branco para esses poderes e os pontos que
  tingiam o ícone pela categoria (HUD, mochila + arrastar, troca de poder, ícone sobre a orbe) passaram a usá-lo.
  Conferido em Play: 74 ícones de orbe com os 3 ids novos e tinta branca, 3 slots do HUD idem, os 3 assets carregam (Success).
  **Não conferido:** a aparência na tela, a lista da mochila aberta e o cartão de troca de poder (só a mudança de tinta no código).

## 2026-12-11 (orbes visíveis, eliminação/espectador, mapa, teclas, layout)
- **Orbes de poder mais fáceis de achar** (`VFX/LootOrbVFX`): corpo 1,35x maior, coluna de luz (núcleo + manga neon) e disco pulsante
  na cor do poder, ícone do poder (`Icons.ForPower`) flutuando sobre o orbe e fade da coluna por distância. Conferido em Play: 32 orbes
  com 96 cilindros e 32 ícones. **Não vi o resultado na tela** (a captura do Studio sai preta aqui).
- **Eliminação** (`Server/Match/EliminationService`, `Client/Controllers/SpectateController`): o corpo agora cai (ragdoll: `NumberValue
  "Ragdoll"` no personagem; antes ficava duro em pé por `BreakJointsOnDeath=false`; vale para bots). Quem morre vê "Eliminado por X com
  <poder>" (ou "pelo gás/queda/meteoro") e escolhe **Assistir** ou **Sair da partida**. Espectador com ◀ ▶ (ou setas), "Voltar a X";
  se o alvo morre, passa para quem o eliminou ou o próximo vivo. Servidor move `Player.ReplicationFocus` (StreamingEnabled). Bots entram
  na lista como qualquer jogador. Remotes novos: `Spectate`, `LeaveMatch`, `SpectateState`.
- **Sair da partida / lobby:** `Shared/Config/Lobby` (`PlaceId = nil`, `TeleportCooldown`). Com `PlaceId` definido o botão teleporta
  para o lugar do lobby; **sem lobby (hoje)** o jogador só sai do espectador e espera a próxima partida (banner "Assistir de novo").
- **Mapa (M):** menos poluído (pontos de orbe 6/8 px, halo só no mapa grande, alertas e indicador do jogador menores, título menor).
  Celular/tablet: mapa no canto superior, à esquerda da engrenagem (alinhado ao topo dela, 10 px de folga), 110–170 px; PC: canto
  inferior direito, 150–230 px.
- **Controles > Teclas (só PC):** trocar Poder 1-3, Esquiva, Agachar, Correr, Gancho, Bloquear, Coletar, Mapa e Mochila
  (`Client/Keybinds`; troca de lugar se a tecla já é de outra ação; reservadas: Esc, WASD, Espaço, Tab, Enter, setas...). `LootKey`
  ajusta a tecla dos prompts de coleta no cliente; `LXSTRZG_Movement/Input` religa Correr/Esquiva/Agachar/Gancho; HUD mostra as teclas.
  Não persiste entre sessões (como as posições do layout).
- **Editor de layout:** o mapa agora também se move, e cada item tem uma alça ◢ para mudar o tamanho (0,5x–2x).
- **Testes:** `EliminationTests` 25/25 (via Script temporário no jogo real, ver cabeçalho do arquivo); verificação do cliente por
  atributos-gancho 15/15 (esquiva C→V, agachar troca com Poder 1, W recusado, mochila, gancho, reset, escala 1,5x/2x do slot e do
  mapa); troca da tecla de coleta: 66/66 prompts F→T e de volta. Console sem erros. **Não testado:** aparência na tela (orbes,
  mapa, cartões), posição padrão do mapa em celular (só pela fórmula), arrastar a alça com o mouse, captura de tecla por clique real,
  teleporte real do lobby, suítes antigas (Combat/Bots/Loot/Match) não foram rodadas de novo.

## 2026-12-10 (log de partida, coleta na queda, análise do mapa)
- **Bug: quem pousava primeiro não conseguia coletar nada.** O estado `Drop` só termina quando o ÚLTIMO participante (inclusive bots)
  pousa ou o tempo acaba, e coletar só valia em `InMatch`. Agora `MatchService.CanLoot(e)` libera a coleta (orbes, cristais, cartas) para
  cada um **assim que pousa** (`e.Dropping == false`), sem esperar os outros. O combate continua só em `InMatch` (ninguém apanha enquanto
  outros ainda caem). `LootService.BeginHold/Collect` e os bots usam `CanLoot`. Conferido numa partida com bots: primeiro pouso em
  12 s, primeira coleta em 33 s, `InMatch` só aos 41 s. **O caminho do jogador usa a mesma função, mas o Studio não faz o jogador cair**
  (o `DropController` não move o personagem aqui), então a coleta do jogador na queda precisa ser conferida jogando.
- **Log de partida completo** (`Server/Core/MatchLog`, ver `docs/LOGS.md`): dano (quem, em quem, causa, vida restante, distância), poderes,
  golpes básicos, defesas, dashes, coletas, evoluções, pouso, zona, abates e objetivos dos bots; relatório no fim com **jogador x bot**,
  matriz de dano, tabela por poder, corpo a corpo, classificação e linha do tempo; exporta JSON e NDJSON; `ServerStorage/MatchLogs` no
  Studio. `CombatService.ApplyDamage` agora recebe `Tag` nos golpes (`Light`/`Heavy`/`Blocked`). Testes: `MatchLogTests` 21/21.
- **Mapa (análise):** 1.798 pontos de loot sem nenhum na água, coberto ou sem chão; 45/45 rotas a pé do centro até pontos de chão sorteados;
  nenhum script solto na cidade; sem peças soltas fora o entulho da Singularidade; paredes invisíveis a ±1.500 (fora da zona de 1.200).
  **Atenção:** os 313 pontos de telhado (23-39 studs de altura) **não são alcançáveis a pé** (0/24 na rota; pulo de 7,2 studs): dependem
  do parkour (`LXSTRZG_Movement`: parede, mantle, dash no ar). Os bots só andam, então ignoram os orbes de telhado.
- **Testes:** BotTests 19/19, LootTests 67/67, MatchTests 29/29, CardTests 25/25, EvolutionTests 22/22, CombatTests 59/59 (sozinho; falha
  intermitente conhecida em "Projétil/Reflexão" quando roda logo depois de outras suítes), MatchLogTests 21/21.

## 2026-12-09 (3) (bots: jogadores falsos nas partidas)
- **Sistema de bots** (`Server/Bots/*`, `Shared/Config/Bots`, ver `docs/BOTS.md`): a partida é preenchida com bots até 20 participantes
  (`Target − jogadores reais`). São jogadores falsos, sem nenhuma marca de bot; somem sozinhos quando há jogadores reais suficientes.
  Usam as mesmas regras (EntityService, golpe, bloqueio, esquiva, poderes, estamina, orbes por F, evolução, zona, queda).
- **Integração:** `MatchService` (`BotHook`, `GetExpectedParticipants`, roster com entradas sem `Player`), `DropService.BotDrive`,
  `LootService` (BeginHold/EndHold/CompleteHold/Collect aceitam jogador ou entidade), `Feedback.Observe`, `MeleeService`/`StaminaService`/
  `EvolutionService` tratam bots como jogadores. Bots não gravam dados nem recompensas (`PlayerData`).
- **Conserto de passagem (`MapInteraction.Release`):** peças soltas sem colisão (decoração) atravessavam o chão e "voltavam" na hora; agora
  recuperam `CanCollide` ao assentar. `MapInteractionTests` ficou determinístico (peças sólidas; Singularidade abre sobre a casa) → 42/42.
- **Testes executados:** BotTests 19/19, LootTests 67/67, CardTests 25/25, EvolutionTests 22/22, MatchTests 29/29, CombatTests 59/59
  (rodado sozinho; uma falha intermitente conhecida em "Reflexão" quando roda logo após outras suítes), MapInteractionTests 42/42.
  Partida completa 1 jogador + 19 bots jogada até o resultado, sem erros no console; ~16,7 ms/quadro.
- **Não verificado:** visual dos bots em tela, sons, vários jogadores reais, Duplas/Esquadrões.

## 2026-12-09 (2) (vidro: a troca agora vale a partida inteira)
- **O conserto anterior não bastava:** a troca de vidro só ligava com a câmera DENTRO do gás. Quem está na área segura e olha pela janela para a
  parede de gás continuava vendo o céu e a cidade normais pelo vidro (e a parede pela porta aberta). Reproduzido na tela (câmera na área segura,
  janela do Residencial Aurora): com `Material.Glass` aparece o céu azul com nuvens; com plástico liso aparece a parede de gás rosa/violeta.
  Agora `ZoneVisuals.Update` chama `ensureGlassSwapped()` a partida inteira (o vidro só volta no `Hide`).
- Conferido por captura de tela dos dois estados. Depois do `Hide` os 301 vidros voltam a `Glass`.

## 2026-12-09 (vidro mostrava o mundo sem gás)
- **Bug:** dentro do gás, olhando por uma janela de vidro via-se o mundo claro, de dia e sem névoa, enquanto pela porta aberta tudo estava escuro
  e violeta. Causa (inferida): o `Material.Glass` do Roblox refrata a cena por trás dele antes dos efeitos de tela, e o gás é feito justamente
  de atmosfera + ColorCorrection, então o vidro "pula" o gás.
- **Correção (`Client/VFX/ZoneVisuals`, só no cliente):** com o gás entrando (`gasK` > 0,05) toda peça de vidro (~280 na cidade) vira
  `SmoothPlastic` (mesma cor e transparência), que é desenhada junto com a cena e leva a névoa e a cor; ao sair do gás (< 0,01) ou no `Hide`
  voltam a vidro. O vidro é achado por uma varredura em pedaços na primeira vez e por `Workspace.DescendantAdded` (streaming). A tabela é
  forte de propósito: com chaves fracas o Roblox soltava as peças e o vidro ficava preso em plástico.
- **Testado por código no Play:** 280 vidros → 0 no gás → 280 ao sair → 0 ao voltar → 280 depois do `Hide`. **Não foi visto na tela**: a
  janela 3D do Studio estava preta nesta sessão (a UI aparece, o mundo não), então o resultado visual precisa ser conferido jogando.

## 2026-12-07 (5) (casas desmontam de verdade e o entulho fica)
- **O entulho não volta mais ao lugar:** antes, 7 s depois as peças deslizavam de volta. Agora (`Server/Powers/MapInteraction`) a peça
  solta tem três estados: solta (o poder controla) → assentando (física livre, cai) → **congelada onde parou** (ancorada, volta a colidir
  como o resto do mapa) até o reset de `LootService.Cleanup` (início/fim da partida). Congela quando fica parada 0,6 s ou em até 9 s.
  Se um jogador estiver dentro da peça, ela não congela (tenta a cada 0,5 s, até 10 s, e depois fica atravessável) para ninguém ficar
  preso. Entulho pode ser puxado de novo. Config: `Shared/Config/MapInteraction` (`Settle*`, `FreezeRetry`, `FreezeMaxRetries`).
- **Desmonta mais:** Singularidade agora pega **70 peças** (era 24) num raio de **32** (era 24) e peças de até **30 studs** (era 16).
  Teto global: 250 peças com física ao mesmo tempo e 1500 fora do lugar na partida.
- **Blocos de prédio são quebrados:** cada prédio tem um bloco sólido gigante (ex.: `Andares.Block` 60x60x46) e paredes/lajes de até ~60 studs,
  grandes demais para voar. Peças maiores que 30 (até 64) perto do núcleo viram uma grade de blocos clonados (até 4 por eixo, ~14 studs):
  ~40 % das peças de cada uso são esses blocos, os outros ficam no lugar e o prédio fica com um buraco. A peça original fica invisível e
  volta (e os blocos são apagados) no reset. Até 4 peças grandes quebradas por uso e 1500 blocos por partida.
- **Testes:** `MapInteractionTests` 42/42 (entulho congela e não volta, não prende jogador, RestoreAll devolve tudo, quebra de bloco e
  restauração, e a Singularidade de verdade arrancando mais de 30 peças e deixando-as no chão); Loot 67, Match 29, Card 25. Conferido em
  captura: depois de um uso no Residencial Aurora o térreo ficou com um buraco e entulho espalhado na calçada; os andares de cima, que ficam
  fora do alcance, continuam de pé (um uso só come o que está perto do núcleo).

## 2026-12-07 (4) (visão no gás, energia/estamina, Singularidade arranca casas, sons novos)
- **Gás opaco e visão curta (`Client/VFX/ZoneVisuals`):** a parede ganhou cascas quase opacas e altas (quem está dentro da área segura não vê
  o que há atrás); dentro do gás a atmosfera fecha (`GAS_VIEW`) e só se enxerga a ~100-150 studs. Conferido em captura de tela com a câmera
  dentro do gás (prédios distantes somem no azul/violeta) e com a câmera dentro da área olhando para a parede (cortina violeta, horizonte
  fechado). Os números de `GAS_VIEW` são fáceis de ajustar.
- **Energia e estamina mais lentas:** energia 3,5 → **2,5/s** com pausa de 2 s depois de lançar (era 1,5 s); estamina → **8/s** com pausa de 2 s.
  (`Config/Balance`; `MovementConfig.stamina` alinhado, mesmo sem uso.)
- **Interação dos poderes com o mapa (novo `Server/Powers/MapInteraction` + `Shared/Config/MapInteraction`):** a Singularidade não puxava
  nada porque só aceitava peças em `Workspace.Map`, que não existe mais. Agora arranca **pedaços de casas e prédios** (até 24 peças de até
  16 studs perto do núcleo), orbitam, são arremessadas na explosão e **voltam ao lugar** 7 s depois. Nunca solta chão, rua, calçada, água,
  ponte, túnel, relevo nem a parede do limite; teto de 80 peças soltas; peças soltas não colidem com personagens (grupo `Debris`); queda no
  vazio e fim de partida devolvem tudo. `Singularity` (comportamento e config) e `LootService.Cleanup` ajustados.
- **Sons novos (`Client/Audio/SoundBank` + `AudioManager`):** trocados os sons de lançar poderes, carga, blink, escudo, explosões/meteoro, controle,
  raio em cadeia, Punho Elétrico (ativar, golpe, golpe forte), Singularidade (lançar, abrir, colapsar + estalo de peças), evoluir, melhoria pronta,
  coleta, baú, carta, eliminação, anúncio, aviso de meteoro e "negado". Vêm da biblioteca Pro Sound Effects e de efeitos de UI originais, **escolhidos
  pela descrição e não ouvidos**: troque só o Id da linha se algum não agradar (ids antigos guardados em comentário no `SoundBank`). Todos os 24 ids
  carregam no Play. O **combate corpo a corpo não mudou**: Swing, dash básico, defesa/Reflect, Hit, HitTaken e HitConfirm. Acerto de poder tem
  som próprio (`Hit_<PowerId>`, senão `PowerHit`); o Punho Elétrico não toca duas vezes.
- **Testes:** `MapInteractionTests` 20/20 (seleção, soltar/restaurar, volta sozinha, vazio, teto, e a Singularidade de verdade arrancando e
  devolvendo peças de uma casa); Loot 67/67, Card 25/25, Match 29/29, Evolution 22/22, Combat 59/59 (na primeira vez, logo depois dos outros
  testes, 2 falharam e passaram ao rodar de novo sozinho; causa não investigada). O teste de Singularidade precisa desligar o anti-teleporte (`DevNoMovementCheck`).

## 2026-12-07 (3) (mapa v2: indicador novo, alertas de coleta, sem zona segura)
- **Sem zona segura marcada:** só o gás aparece. Saíram o contorno da próxima área segura no mundo (`ZoneController`) e os anéis de zona
  segura/próxima zona do mapa (`MapUI`); o mapa só pinta o gás (roxo) fora do círculo atual. Os jogadores têm de descobrir para onde fugir.
  O texto "Gás n/5 — avança em Xs" continua (é só o tempo). Obs.: o servidor ainda replica o alvo da zona em `ZoneState` porque o
  cliente interpola a parede com ele; só não é desenhado em lugar nenhum.
- **Indicador do jogador novo:** era o texto "▲" (girava torto e ficava com uma caixa em volta). Agora é um Frame que gira inteiro: bolinha
  ciano com borda branca, ponta (losango) virada para onde a câmera olha e anel que pulsa; maior no mapa grande.
- **Alertas de coleta no mapa:** quem começa a segurar F numa orbe fica exposto para todos: ponto vermelho com "!" piscando e anel que se
  abre, na posição da orbe. Depois da coleta o ponto continua 15 s (laranja, piscando devagar e apagando); se o jogador soltar, levar dano ou
  morrer antes, continua 5 s. Servidor: `ReplicatedStorage.LootAlerts` (`Vector3Value`, atributos `State` = Channel/Done/Cancel e `EndedAt`),
  criado no `BeginHold` e fechado no `endChannel` (com rede de segurança de `CollectSeconds + 3` s). Tempos em `Config/Loot` `Orb.AlertDoneSeconds`
  e `AlertCancelSeconds`. Legenda do mapa grande ganhou "Alguém coletando".
- **Testes:** Loot 67/67 (novos: alerta Channel ao começar, Cancel ao soltar cedo, Done depois de coletar, limpeza dos alertas). A primeira
  execução logo depois de abrir o Play falhou 4 testes de coleta com "TooFar" porque o personagem ainda estava assentando; rodando de novo
  passou tudo. Conferido por captura de tela: mapa grande com o alerta vermelho, os alaranjados apagando, a legenda e o novo indicador;
  e a névoa cósmica no mundo, sem anel de zona.

## 2026-12-07 (2) (névoa cósmica, zona mais lenta, mapa novo, sem regeneração automática de vida)
- **Névoa cósmica de verdade (`Client/VFX/ZoneVisuals`):** a fumaça, as cascas e a nebulosa eram cinza-terra e pareciam barro. Agora a névoa é
  violeta/índigo (`GAS`, `GAS_MID`, `GAS_DARK`) com nebulosa rosa e azul e estrelas azuladas; rocha ficou só nos destroços, lascas e
  fissuras. Dentro do gás, a cor da tela (ColorCorrection) e a atmosfera tendem a violeta, com saturação só -0,3 (era -0,86). Medido no
  Play (valores): tint (197,169,255) / atmosfera (150,120,225) / saturação -0,30 com a câmera no gás. Conferido a olho na captura de tela
  (ver o item "Mapa v2" abaixo): céu e parede violeta/azul com destroços, sem cor de terra.
- **Zona mais lenta (`Config/Zone`):** a parede andava ~10 studs/s. Agora 2,5 a 4 studs/s: Hold 60/50/45/40/30 s e Shrink 90/80/70/60/40 s
  (partida ~9 min, era ~4). Dano por fase igual.
- **Mapa novo (`Client/UI/MapUI`):** substitui o minimapa da queda, no mesmo lugar (embaixo à direita; M amplia). 2D com um pouco de 3D
  (prédios e montanhas com volume) e **todos os poderes soltos no chão marcados** por cor. Servidor: `LootService` replica cada orbe em
  `ReplicatedStorage.LootMarkers`. `MapGrid` ganhou `Heights`/`HeightUnit` (raycast no mapa). `DropController` só manda o ponto de pouso. Ver
  `docs/CIDADE.md` ("Mapa (M)").
- **Sem regeneração automática de vida:** `Config/Cards` `Regen.Enabled = false`; o loop do `CardService` não cura mais ninguém sozinho. A
  carta Recuperação continua existindo (e o Vampirismo continua curando por dano causado), mas a Recuperação não cura por enquanto; o
  texto da carta avisa. Para ligar de novo basta `Enabled = true`.
- **Testes (Play):** Card 25/25 (novos: regeneração desligada não cura; ligada ainda funciona), Loot 63/63 (novos: marcador por orbe, some ao
  coletar, limpeza), Match 29/29. Mapa conferido por captura de tela da interface: mini e grande, 80 orbes, anéis da zona e gás, linha e
  ponto de pouso durante a queda. **Não testado:** celular, 20 jogadores reais, a aparência do gás no mundo (ver acima).

## 2026-12-07 (barra de vida extra, recuperação mais lenta, cristais, loot em telhados e reposição, gás com tempestade cósmica)
- **Barra de vida ao lado da engrenagem:** era a barra de vida padrão do Roblox (CoreGui `Health`), por cima da do jogo. O
  `Client/Bootstrap` agora desliga `Health` (e `PlayerList`) com repetição até pegar. Conferido no Play: `GetCoreGuiEnabled(Health) = false`
  e a captura de tela mostra só a engrenagem.
- **Energia (poderes) mais lenta:** `Balance.Energy` `RegenPerSecond` 6 -> 3,5 e `RegenDelayAfterCast` 0,8 -> 1,5 s (100 de energia voltam em
  ~29 s, eram ~17 s).
- **Estamina (esquiva, dash no ar, pulo duplo, bloqueio) mais lenta:** `Balance.Stamina` `Regen` 26 -> 12/s e `RegenDelay` 0,8 -> 1,5 s (uma
  esquiva volta em ~1,5 s; a barra cheia em ~8 s). Custos iguais. O `MovementConfig.stamina` do kit não é usado pelo jogo; foi alinhado só para
  ninguém se confundir.
- **Cristais de energia:** o evento criava 6 cristais num raio de 12 studs e cada meteoro (6 por chuva) deixava mais um. Agora: evento com
  3 cristais num setor de 90 studs, no mínimo 40 studs entre eles; meteoro deixa cristal só com 30% de chance, nunca a menos de 70 studs de
  outro cristal; no máximo 6 cristais ao mesmo tempo (`Config/Loot` `Events.Crystals` e `Events.Meteor`).
- **Loot mais abundante, também em telhados:** 4 orbes por jogador (eram 2,5; **80 para 20 jogadores**, eram 50; mín. 12, teto 100), afastamento
  mínimo 105 studs (era 150). 30% dos orbes nascem em **telhados de prédios, casas, lojas e postos** (313 pontos novos com `Roof = true`, tier 2:
  mais chance do poder raro, Singularidade). Geração: `tools/studio/gerar_pontos_cidade.luau` (agora com `WHAT = "roofs"`). O servidor usa a
  posição do ponto do telhado sem fazer raio para baixo.
- **Reposição de poderes durante a luta (`Config/Loot` `Resupply`):** a cada 25 s (a primeira com 20 s) o mapa conta os orbes soltos dentro da
  zona; se há menos que 1 por jogador vivo, cria até 3 orbes novos em pontos do pool (chão e telhados), a 70 studs de qualquer outro orbe.
- **Gás com tempestade cósmica (`Client/VFX/ZoneVisuals`):** cor de pedra (cinza-terra) em vez de marrom alaranjado; nas colunas da parede
  entram nebulosa roxa, espirais giratórias, estrelas, lascas de pedra levadas pelo vento e **raios** violeta (clarão de luz, clarão nas
  cascas e na tela e um trovão grave, que reaproveita o som do pouso porque o projeto não tem ID de trovão). Dentro do gás passa vento de
  tempestade em volta da câmera (riscos, lascas, poeira, faíscas). **Destroços** (lajes, vigas, tijolos, chapas) sobem em espiral em volta da
  parede e as fissuras agora soltam mais pedaços (6 a 9 em vez de 3 a 5, e lajes inteiras do chão). A atmosfera do jogo é azul: com Haze alto
  ela virava verde-água/oliva (medido), então a atmosfera no gás ficou moderada e quente. Medido no Play: 60 fps, ~2.650 peças, ~290
  emissores ativos com a câmera na parede.
- **Testes:** Loot 60 (novos: cristais poucos e afastados, meteoro com chance/espaçamento/teto, 80 orbes para 20 jogadores, orbes em telhados,
  reposição), Match 29, Combat 59 (Lobby1), Card 23, Evolution 22, Persistence 32. `BalanceSim.Run` falha com "index nil" porque o jogo só
  tem 3 poderes e a conta espera várias combinações (já era assim antes, não mexi). **Não testado:** 20 jogadores de verdade, celular,
  som do trovão (só fica "grave", não ouvi), alcançar todos os telhados a pé/gancho.

## 2026-12-07 (queda sem paraquedas, animação e câmera melhoradas, gás de rocha no lugar da zona)
- **Sem paraquedas** (os jogadores têm poderes): `Config/Match` `Drop.Chute` virou `Drop.Land` e a fase `Chute` virou `Land`. Nos últimos
  110 studs a energia das mãos e dos pés amortece a descida sozinha (V 30 studs/s, e 11 nos últimos 22 studs): "pouso de impacto", sem
  dano. No pouso: anéis de choque, poeira, pedras, clarão, estrondo 3D e tremor (vale para todos os jogadores).
- **Animação de queda (`Client/VFX/DropVisuals`):** os braços balançam (muito no começo, como a saída instável de um salto, e depois
  estabilizam), no mergulho o corpo vira "tracking" (braços para trás, pernas juntas), a saída tem roll instável, as pernas tremem.
  **Ar saindo das mãos e dos pés:** linhas de vento, rajadas e um redemoinho nas mãos, apontados contra a velocidade; no pouso viram
  jatos para baixo que levantam poeira do chão. Rastros nos quatro membros continuam.
- **Câmera:** tremor sutil só do jogador local, por "trauma" (intensidade = trauma², ruído suave, só pitch e roll, de ~0,3° parado a ~1,3°
  em velocidade máxima; no pouso um impulso de 0,9). Medido no Play: desvio do roll da câmera de ~0,5° em queda livre.
- **Gás no lugar da zona vermelha (`Client/VFX/ZoneVisuals`, só visual):** parede de gás cor de rocha (cascas translúcidas de longe +
  colunas de partículas e névoa rasteira perto da câmera), gás sobre o chão fora da área, e a tela fica cor de terra (atmosfera e cor,
  efeitos locais restaurados ao sair) quando a câmera está no gás. **O mapa se desfaz em fissuras:** onde a parede passa o chão racha
  (linhas escuras com brasa por dentro), escurece, solta brasas e cinzas e pedaços de rocha sobem e giram devagar. Determinístico por
  célula (todos veem iguais) e só perto da câmera (~200 a 300 peças), sem colisão. O dano segue no `ZoneService`; textos agora dizem
  "gás". O contorno da PRÓXIMA área segura continua (bege). Pesquisa usada: ver comentários no topo de `DropVisuals`.
- **Testes:** MatchTests ficou estável (a queda forçada agora usa 2 s e "pousou" vale estar em cima de algo, porque na cidade o chão pode
  ser um telhado); 6 execuções seguidas passaram (29/29). Combat 59 (quando o jogador nasce em Lobby1; em outros pontos 3 testes de
  projétil falham por obstáculo da cidade, como já anotado), Loot 49, Evolution 22, Card 23, Persistence 32.
  **Não testado:** partida com vários jogadores vendo a animação uns dos outros, celular/toque, desempenho com 20 jogadores e o gás ao
  mesmo tempo (limites: 24 colunas ativas, 12 em qualidade baixa), som do gás (não há).

## 2026-12-07 (lugar da partida: sem espera nem contagem)
- O lugar "cidade" é só a partida; o lobby será outro lugar. Por isso `Balance.Match` agora tem `MinPlayers = 1` e `Countdown = 0`:
  assim que o servidor tem um jogador a queda começa, sem "Aguardando jogadores" nem "Início em". O estado Countdown só existe se
  `Countdown` for maior que 0 (ou `DevCountdown` no Studio). Testado no Play sem nenhum atributo Dev: Drop em 0 s.
- **Pendente (depende do lobby):** jogador que chega depois da queda começar não entra na partida; depois do resultado o servidor
  começa outra partida sozinho com quem estiver (o lobby deve mandar os jogadores de volta).

## 2026-12-07 (orbes já no mapa durante a queda)
- **Os orbes de poder agora nascem quando começa a queda** (estado Drop), não só depois que todo mundo pousa. Antes o jogador caía
  de 800 studs sem ver nenhum orbe e só apareciam no começo da luta. Pegar continua só na luta (`IsCombatAllowed`); os eventos
  (meteoros, cristais) começam junto com a luta, e os mesmos orbes seguem no mapa (não sorteia de novo).
- Observação dos testes: Combat "Projétil: dano" e "Reflexão" dependem do ponto de nascimento do jogador (o dummy fica 30 studs ao norte;
  em alguns pontos do lobby da cidade há obstáculo no caminho). Falha de ambiente, não do jogo: nascendo em Lobby1 passam os 59.

## 2026-12-07 (lugar "cidade": mapa final, queda com escolha de pouso, loot para 20 jogadores, bug do telhado)
- **Lugar novo "cidade"** (placeId 84289321068174, mesma experiência): cidade copiada do mapa 83122185541026 (sem scripts, loja, carros,
  móveis) + todo o jogo de poderes. Detalhes e contas em `docs/CIDADE.md`. O lugar de testes não foi alterado.
- **Bug do telhado corrigido (`MovementValidator`):** ao pisar em telhado inclinado (partes cunha) o jogador era "corrigido" para a
  mesma posição a cada ~1 s (aviso "corpo dentro de parede sólida"), indo e voltando. O teste de sobreposição usa a caixa envolvente, que
  em cunha, cilindro, esfera e malha é maior que o sólido. Agora só partes cuja caixa é exata (bloco; malha com colisão Box) contam.
  Reproduzido no Play e, depois da correção, 0 correções em 3 telhados diferentes.
- **Queda reescrita:** altitude 800, o jogador escolhe onde pousar. Mouse = direção, **W/Shift mergulha** (105 studs/s, desce 85),
  **S/Ctrl frena** (26/22), A/D deslizam de lado, planar é o padrão (62/36). O paraquedas abre sozinho a 140 studs do chão (32/14).
  Não dá para sair da zona inicial. Minimapa (M amplia) com a posição, a zona e o **ponto estimado de pouso** (também um anel e uma
  coluna no chão), altímetro e modo atual. Botões Mergulhar/Frear para toque. O kit de movimento fica travado durante a queda
  (atributo `MovementLock` do jogador, novo gancho em `LXSTRZG_Movement.client`).
- **Animação de queda (`Client/VFX/DropVisuals`, vale para todos os jogadores):** de bruços com braços e pernas abertos, inclina de cabeça
  para baixo ao mergulhar, rola ao virar, rastros nas mãos e pés; o paraquedas de asa abre com um tranco, corpo na vertical com as mãos nas
  linhas; ao pousar fecha e sai um anel no chão. O servidor marca a fase no atributo `DropPhase` do personagem.
- **Loot para 20 jogadores:** pool de 1.485 pontos ao ar livre (nada dentro ou encostado em casas), sorteio com afastamento mínimo
  de 150 studs: `jogadores x 2,5` orbes (8 a 60) = 50 com 20 jogadores. Zona escalada de 170 para 1200 (raios 840/560/320/140/40).
  Lobby: 21 `SpawnLocation` em chão livre.
- **Testes:** Combat 59, Loot 49, Evolution 22, Card 23, Persistence 32, Match 29 passando na cidade. No Play: queda inteira com 1 jogador
  (planar, W, S, M, paraquedas, pouso sem dano, kit destravado) e capturas da pose e do paraquedas.
  **Não testado:** partida com 20 jogadores de verdade, vista de outros jogadores, botões de toque/celular, A/D, pouso na água,
  conflito do kit de movimento além do travamento.

## 2026-12-05 (soltar poderes no chão, no lugar da lixeira)
- **Arrastar um poder para fora do painel do inventário joga ele no chão** (a lixeira, a janela de confirmação e o botão Descartar
  das cartas saíram). Enquanto você arrasta para fora, o cartão fica com borda vermelha e mostra "Solte para jogar no chão". Soltar
  dentro do painel continua trocando a tecla (sobre outro slot) ou não faz nada (em espaço vazio). Sem confirmação.
- **O que cai:** uma **orbe nova (Nv1, sem XP nem melhorias)** do mesmo poder, 4 studs à frente do jogador (`Config/Loot` `Drop.Distance`),
  que qualquer jogador pega segurando F, como as orbes do mapa. Se o jogador pegar de volta, o poder volta como novo.
- **Servidor:** `LootService.DropPower` + remote `DropPower` (limite 4/s). Usa `PowerService.RemoveSlot`, que valida o slot (inteiro 1 a 3),
  recusa durante conjuração e com o jogador morto, e confere o id do poder (`Mismatch`); limpa a evolução pendente do slot.
- **Cartas: base pronta, desligada.** Remote `DropCard` (limite 4/s), validação e `LootService.DropCard` existem, mas
  `Config/Loot` `Drop.Cards = false` e ainda não há item de carta no chão; por isso as cartas não são arrastáveis por enquanto.
  Para ligar depois falta só criar o item de carta no mundo e trocar a flag.
- **Testes:** LootTests 49 (14 novos de soltar poder: orbe no chão perto do jogador, só uma orbe nova, pegar de volta = Nv1, slot vazio,
  id errado, id inválido, slot 9, conjuração, carta desligada). CombatTests 59 (testes do `RemoveSlot`). Evolution 22, Card 23,
  Persistence 32, Match 29. No Play com mouse real: arrastar o Punho Elétrico para fora do painel esvaziou o slot E e apareceu uma orbe
  do Punho Elétrico a 4 studs do jogador. Não testado: toque no celular e soltar com o mouse fora da janela do jogo.

## 2026-12-05 (inventário: arrastar para trocar a tecla e dica corrigida)
- **Dica (tooltip) corrigida:** aparecia como uma caixa preta vazia. O ScreenGui do jogo usa `ZIndexBehavior = Global`, então o texto
  (ZIndex 1) ficava atrás do fundo da dica (ZIndex 50). O inventário agora usa `Sibling`.
- **Trocar poderes por arrasto** (no lugar das setas ▲▼): segure um poder e solte sobre outro slot, ou sobre um slot vazio, para trocar a
  tecla (Q/E/R = slots 1/2/3). Aparece um cartão do poder seguindo o mouse, o slot de destino fica com borda amarela e o de origem
  fica apagado; cada poder tem uma alça de três barras. Só começa a arrastar depois de 8 px (um clique simples não arrasta e a dica
  continua funcionando). No celular o arrasto trava a rolagem da lista. A troca continua validada no servidor (`SwapSlots`).
- **Conferido no Play com mouse e tecla reais (Studio):** B abre o inventário; passar o mouse mostra a dica com todos os textos; arrastar
  o Projétil de Fogo do slot 1 para o slot vazio 3 mostrou o cartão e o destaque, e ao soltar o poder foi para a tecla R (servidor e tela).
  Não testado: toque no celular.

## 2026-12-05 (mochila na tecla B, trocar poderes de tecla, dicas dos itens)
- **Mochila abre com B** (era I). O texto do botão e as notas passaram a dizer B.
- **Coleta de orbe e a mira (Ctrl / botão MIRA):** com a mira ligada o jogador **não vira** para a orbe; quem gira o corpo é a mira.
  A checagem agora é só o atributo `ShiftLocked` do jogador (antes também exigia o mouse travado no centro, e por isso virava em alguns casos).
  Conferido no Play: com `ShiftLocked = true` o `AutoRotate` fica ligado e o corpo não é tocado; com `false` o giro assume o `AutoRotate`.
- **Trocar poderes de tecla pelo inventário:** cada poder tem setas ▲▼ que o trocam de lugar com o vizinho; as teclas Q/E/R são os slots
  1/2/3, então a tecla vai junto. Servidor: `PowerService.SwapSlots` (remote `SwapSlots`, limite 6/s). Valida os dois slots (inteiros
  de 1 a 3, diferentes), recusa durante uma conjuração e leva junto nível, XP, recarga e a evolução pendente.
- **Dicas (tooltips) nos itens:** passe o mouse (ou toque, no celular) em um poder, slot vazio ou carta. Mostra o **tipo** em etiquetas
  (Ataque/Controle/Defesa/Mobilidade + a forma: Projétil, Punho Elétrico, Singularidade...), o que o item faz, o significado de cada número
  (dano, recarga, energia, conjuração, alcance, área, duração), a fraqueza e a tecla. Cartas: efeito, limite somado e raridade.
  Os textos ficam em `Shared/Config/ItemInfo` e no campo `Description` de cada poder.
- **Testes:** CombatTests 51 (13 novos de troca de slot: troca, desfazer, slot vazio, slots inválidos/NaN/texto, bloqueio na conjuração,
  evolução pendente). Loot 35, Evolution 22, Card 23, Persistence 32, Match 29: todos passando. As dicas foram montadas com os dados
  reais de todos os poderes e cartas sem erro. **Não verificado:** passar o mouse de verdade, clicar nas setas e o giro do corpo visto na
  tela (a janela do Studio não desenhava: viewport 1x1, `RenderStepped` parado e prompts não aparecem).

## 2026-12-05 (correção: o poder não chegava ao jogador)
- **Bug:** com a tecla de verdade, o motor dispara `PromptButtonHoldEnded` no mesmo instante do `Triggered` e **antes** dele
  (medido no Studio). O `EndHold` fechava o canal e o `CompleteHold` rejeitava a coleta: a animação parava, o orbe ficava e o
  poder não vinha. Os testes antigos chamavam só `BeginHold` e `CompleteHold`, sem a ordem real.
- **Correção:** se o jogador já segurou o tempo, o `EndHold` mantém o canal por 0,5 s para o `Triggered` chegar (se não vier,
  fecha); soltar antes do tempo continua cancelando. Verificado com o prompt de verdade no Play (`InputHoldBegin` no cliente):
  poder equipado, orbe removido, brilho no jogador. LootTests 35 (2 novos com a ordem real); demais suítes iguais.

## 2026-12-05 (coleta de orbe com tempo)
- **Segurar F por 1,2 s** (`Config/Loot` `Orb.CollectSeconds`) para coletar um poder. O servidor mede o tempo desde o início da
  segurada (`LootService.BeginHold/EndHold/CompleteHold`) e **cancela se o jogador sofrer dano** ou morrer; quem foi cancelado
  tem de soltar e segurar F de novo (o cliente chama `InputHoldEnd` no prompt). Completar cedo demais ou sem canal é rejeitado.
- **Animação e VFX** (`Client/VFX/LootOrbVFX`, eventos `OrbChannel` e `OrbCollected`, visíveis para os jogadores por perto):
  - barra de tempo sob o nome do poder (fica vermelha por um instante se a coleta é cancelada por dano);
  - o **braço direito estica para a orbe** (R6: `Right Shoulder` C0, com leve tremor), e a orbe vai encolhendo;
  - **fluxo de energia** orbe -> mão -> corpo (dois feixes, pacotes de partículas e partículas sugadas pelo peito) na cor do poder;
  - no fim, um **brilho sutil no jogador** com a arte do poder: brasas e anel (Fogo), arcos e faíscas (Punho Elétrico), anel
    que encolhe e partículas sugadas (Singularidade); poder novo usa o estilo padrão.
- Em R15 ficam o fluxo e o brilho final, sem o braço.
- **O jogador local vira para a orbe** enquanto segura F (mesmo método do `CastFacing`: desliga o `AutoRotate`, gira o corpo e
  devolve ao fim). Cede se o Shift Lock estiver ligado ou se ele conjurar um poder no meio. Medido: de costas, olha para a orbe em 0,3 s.
- **Testes:** LootTests 33 (10 novos de coleta com tempo). Combat 38, Evolution 22, Card 23, Persistence 32, Match 29: todos passando.
  No Play também medi: braço apontando a 3° da orbe, barra enchendo, cancelamento por dano e retorno do ombro ao C0 original.

## 2026-12-05 (orbes de poder novas; sem baús e altares)
- **Removidos:** baús, altares e o evento da cápsula de suprimentos (era um baú). O loot do mapa agora é só **orbe de poder**
  (e os cristais dos eventos). Pontos de loot marcados como `Altar` ficam sem uso. Cartas e fragmentos de evolução vinham só
  dos baús e do altar: hoje não há como ganhá-los (a API `CardService.Grant` e `EvolutionService.GrantFragment` segue pronta).
- **Visual das orbes (`Client/VFX/LootOrbVFX`, feito com a skill de VFX):** o servidor cria só o ponto de coleta, invisível,
  com `Kind` e `PowerId`; o cliente desenha a arte de cada poder:
  - Projétil de Fogo: brasa viva, cinzas e fagulhas subindo, partículas puxadas para o núcleo, luz quente que tremula;
  - Punho Elétrico: núcleo azul com arcos de raio, descarga, fagulhas e dois fragmentos orbitando com rastro;
  - Singularidade: esfera preta com aro roxo, disco de acreção inclinado, anéis que encolhem e partículas sugadas.
  - Poder novo sem estilo próprio usa um estilo padrão com a cor da categoria.
- **Flutuação** suave (sobe e desce, gira devagar). O **nome do poder** aparece acima da orbe quando o jogador chega a
  26 studs (100% a 15) e some ao se afastar. Brilho curto ao ser coletada. Longe (130 studs) o VFX dorme.
- **Demonstração:** o atributo `DevDemoOrbs` (Workspace, só Studio) cria 3 orbes perto do spawn no lobby (Fogo, Punho Elétrico,
  Singularidade); somem quando a partida começa e voltam no lobby. Remover antes de publicar (o `MultiplayerScenario` espera o
  loot vazio após o reset e falha com ele ligado).
- Qualidade Baixa usa menos emissores e taxas menores. O `ProximityPrompt` não repete o nome.
- **Testes:** LootTests 23 (saíram os de baú, altar e cápsula; entrou o de orbe sem baús/altares e o de atributos da orbe).
  Combat 38, Evolution 22, Card 23, Persistence 32, Match 29: todos passando.

## 2026-12-05 (remoção dos poderes não aprovados)
- **Removidos:** Teleporte, Explosão Sísmica, Onda de Repulsão, Reflexão, Prisão de Gelo e Lança Elétrica. Ficam só
  Projétil de Fogo, Punho Elétrico e Singularidade (os 3 aprovados). O loot sorteia apenas esses 3.
- Tirados também os ícones e estilos de VFX desses poderes e o texto do `PROGRESS`. O código antigo está no git (`3770b8c`).
- **Testes:** `TestEnv.AddPower` registra poderes falsos só durante o teste (`PowerRegistry.AddTestPower/RemoveTestPower`)
  para cobrir inventário cheio, substituição e orbes pendentes; os testes de Teleporte, Lança e Prisão de Gelo saíram e
  os de cast interrompido e evolução passaram a usar Singularidade, Fogo e Punho Elétrico.
  Playtest: Combat 38, Evolution 22, Card 23, Loot 27, Persistence 32, Match 29, todos passando.
- Os motores `AreaBurst`, `Blink`, `Dash`, `Reflect` e `Shield` seguem no código, sem uso.

## 2026-12-03 (auditoria P1 a P10 e testes)
- **P1 Singularidade:** o vórtice só abre e só continua com o conjurador vivo e o combate liberado; sem isso não há
  explosão (os blocos soltos voltam pelo `release`).
- **P2 respawn tardio:** o respawn de 3 s do lobby revalida `lobbyOpen()` ao disparar; `prepareRoster` faz nascer de novo
  quem está morto no lobby.
- **P3 Save concorrente:** um Save por jogador de cada vez (`p.Saving`); o Save de saída espera o autosave e grava o
  retrato novo, então o retrato velho nunca regrava a trava.
- **P4 versão nova:** dados com `Version` maior que a do servidor não são rebaixados nem gravados: trava solta, modo temporário.
- **P5 saída no meio da partida:** `PlayerData.OnLeaving` + gancho do `MatchService` registram a partida (colocação em que
  saiu, abates, dano, recompensa) antes do Save de saída; o resultado não registra de novo (`Recorded`).
- **P6 todos saem:** `clearMatch` limpa roster, times e estado quando todos saem no Drop ou na partida.
- **P7 zona:** durante a espera (Hold) vale o dano da zona anterior; o da fase nova só começa ao fechar (Shrink).
- **P8 raio único:** `Zone.Initial` já deriva de `Loot.Area` (uma fonte só); nada a mudar.
- **P9 queda no servidor:** `FallDamageService` acompanha a altura de cada jogador e calcula a queda ao pousar; a altura
  que o cliente manda é ignorada. Isenções: Dropping, graça do servidor, água e pancada no chão (cliente avisa "Slam").
- **P10 projéteis:** teto por dono (`Projectile.MaxPerOwner` = 8). Medido: com os 150 projéteis do teto global o quadro do
  servidor ficou em 16,7 ms (60 Hz), sem custo mensurável.
- **Performance de VFX:** no máximo 4 (High) ou 2 (Low) buracos negros desenhados ao mesmo tempo, e no máximo 6 (High) ou
  3 (Low) auras do Punho Elétrico de outros jogadores (a do jogador local sempre entra). O servidor não muda.
- **Testes:** as suítes `CombatTests`, `EvolutionTests` e `CardTests` estavam desatualizadas (poderes e valores antigos, tempo
  de conjuração) e sofriam a contaminação do `DummyTreino` do mapa. Novo `Tests/TestEnv` tira os bonecos do mapa
  durante os testes; testes ajustados ao jogo atual. Resultado: Combat 42, Evolution 22, Card 23, Loot 27, Persistence 32,
  Match 29, todos passando.

## 2026-12-03 (auditoria C1 a C6)
- **C1 dano de queda:** `FallDamageService` passava `Source = "Fall"` (texto) e o `ApplyDamage` quebrava antes de tirar vida.
  Agora é `PowerId = "Fall"` sem `Source`, e o `CombatService` trata qualquer `Source` que não seja entidade como dano ambiental.
- **C2 bonecos de treino:** `EntityService.IsTraining` (boneco do mapa com `Respawn`) não rende XP, abates nem dano nas
  estatísticas da partida. Os bonecos de teste automatizado (`DevTools.SpawnDummy`) continuam contando.
- **C3 Save honesto:** `PlayerData.Save` devolve `false`, avisa e põe o perfil em somente leitura quando outro servidor
  tomou a trava de sessão (antes marcava `Dirty=false` e devolvia `true`).
- **C4 trava vazada no Load:** se o jogador sai durante o `Load`, a trava gravada é solta na hora.
- **C5 movimento:** `MovementValidator` agora também confere subida (`MaxUpSpeed`), ganho de altura no ar desde o último
  chão (`MaxAirAscent`, voo) e corpo dentro de parede fixa e sólida (`ClipProbe`), além da velocidade horizontal. Novo
  `MovementValidator.Flag` (violação + expulsão fora do Studio).
- **C6 stamina:** `StaminaService.Use` confere cadência mínima por tipo (`Stamina.MinInterval`) e stamina suficiente;
  avisos suspeitos são cobrados do mesmo jeito e, em excesso (`FlagsToViolation` em `FlagWindow` s), viram violação.
  **Vigia de rajadas (fecha o "quem nunca avisa"):** `StaminaService` lê a velocidade do corpo no servidor; velocidade
  horizontal acima de `BurstSpeed` (56) por `BurstTime` sem aviso de Dodge/AirDash, sem aviso de gancho e sem graça do
  servidor é uma esquiva escondida: o servidor cobra o custo de uma esquiva e, sem stamina, conta como aviso suspeito
  (violação). O gancho avisa o servidor (`Stamina:announce("Rope")` em `RiftLines:press`, kind "Rope", sem custo, no
  máximo 1 a cada `RopeMinInterval` s, justifica rajadas por `RopeWindow` s).
- **C5 voo parado:** novo `MaxAirTime` (30 s seguidos sem tocar o chão fora de graça/queda = violação).
- Testes novos em `PersistenceTests` (trava perdida e saída durante o Load).

## 2026-12-03
- **Mira do celular com paridade ao PC (sem mira automática):** `TouchAim` agora só pede o cast ao tocar no poder; foi
  removida a busca/seleção de inimigo, a correção de direção e a retícula branca duplicada. A direção sai do mesmo
  `CastController.getAim` do PC (raio da câmera pelo centro da tela, onde fica a retícula original do combate). O botão
  MIRA continua sendo um Shift Lock móvel. `CastFacing` cede a rotação ao Shift Lock quando ele está realmente ativo.
  Correção: `SmoothShiftLock:_retire` não zerava o atributo `ShiftLocked` no respawn (botão MIRA aceso sem trava).
- **Validação da preparação (2ª etapa):** (1) a **Bola de Fogo nasce na mão**: `Config/CastAnimations.Fireball.HandOffset`
  (posição da bola no lançamento, relativa ao HRP virado para a mira) é usada por `Behaviors/Projectile`; só muda o ponto de
  partida (direção, hitbox e dano iguais), cai na origem antiga se o corpo não está virado para a mira, se a mão ficaria a
  mais de 5 studs do peito ou se há parede entre o peito e a mão. (2) `PowerService.ResetEntity` agora cancela a preparação
  em andamento e avisa os clientes (antes o VFX tocava a liberação sem projétil ao resetar a partida).
- **Sistema de preparação, ativação e lançamento dos poderes** (Bola de Fogo 0,5 s, Singularidade 0,7 s, Punho Elétrico
  0,45 s): animação exclusiva por poder (R6, `tools/make_cast_anims.py`) com marcador de lançamento, VFX de preparação
  presos às mãos (`Client/VFX/CastVFX`, com LOD por distância, limite de efeitos completos e limpeza total), giro do
  personagem para a direção do tiro (`CastFacing`), cancelamento com devolução de energia/recarga em morte, interrupção
  ou perda da capacidade de conjurar, e o evento `CastInterrupted`. O servidor segue como autoridade.
- **Jetpack removida por completo:** item de loot, voo (move `Hover`), barra de combustível (`ThrustBar`), pose de voo
  (`ThrustPose`), montagem da mochila no servidor (`RiftPackRig`) e ícone.
- **Deitar/rastejar removido.** O `Crouching` foi reescrito só com agachar: X no PC e botão AGACHAR no celular.
  **Pular estando agachado levanta.**
- **Punho Elétrico:** o efeito das mãos fica ligado durante toda a duração (antes os emissores nasciam desligados e
  só aparecia a explosão inicial).
- **Mira no celular = o sistema do Ctrl (SmoothShiftLock):** botão MIRA liga/desliga a trava da câmera, e há uma
  retícula no centro quando travado. A mira de arrastar foi removida. (A mira automática desta versão foi removida
  depois, veja a entrada de cima.)
- **Projétil de Fogo:** explode em área de raio 6 desde o nível 1 (13,2 de dano em área). No nível 3 o raio é 9.
- **Anti-spam:** intervalo entre poderes 0,8 s (antes 0,25 s), recarga da esquiva 0,8 s (antes 0,35 s) e recarga do
  dash no ar 0,7 s.
- **Avatar:** padrão do rig R6 clássico (asset 9983142905) com cabeça clássica, encaixes de acessório refeitos e sem o
  encolhimento da cabeça feito pelo ragdoll.
- **Singularidade (R):** puxa jogadores e blocos, explode e arremessa. VFX refeito com a skill.
- **Dummy de treino** no mapa (regenera e renasce).
