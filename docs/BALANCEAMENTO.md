# Levantamento de balanceamento (proposta para aprovação)

Fotografia dos números atuais (lidos dos arquivos `Config/*` em 2026-12-15) + o que a pesquisa diz + propostas.
**Nada aqui foi implementado.** As contas de dano supõem que todo golpe acerta e ninguém bloqueia (teto teórico).

## 1. Números atuais

### Base do personagem (`Config/Balance`)
| Atributo | Valor |
|---|---|
| Vida | 100 (sem regeneração: `Cards.Regen.Enabled = false`) |
| Energia | 100, volta 2,5/s depois de 2 s sem lançar poder (cheia em ~40 s) |
| Stamina | 100, volta 8/s depois de 2 s. Esquiva 18, dash no ar 16, pulo duplo 12, levantar guarda 8, segurar 7/s, golpe defendido 14 |
| Velocidade | 16 andando, 22,4 correndo |
| Teto de golpe único | 60 |
| Teto de resistência | 20% (o dano nunca cai abaixo de 40% do original) |
| Controle (atordoar/prender) | máx. 2 s por efeito, retorno decrescente 100% → 50% → 25% em 8 s, 0,75 s de imunidade depois |

### Corpo a corpo (`Config/Melee`)
| Golpe | Dano | Observação |
|---|---|---|
| Combo leve (5 golpes) | 5 + 5 + 6 + 6 + 9 = **31** | ~2,55 s por combo completo → **~12 de dano/s** |
| Pesados | 9 a 13 (White Fang 2×6) | todos quebram a guarda; o "Cotovelada" atordoa 0,8 s |
| Bloqueio | passa 15% do dano | só corpo a corpo; **poderes não são bloqueados**; pelas costas quebra |
| Guarda quebrada | atordoa 0,9 s | |
| Dash | 62 studs/s, recarga 1,4 s | |

**Tempo para matar (100 de vida) só no soco: ~8 s** (3,2 combos seguidos).

### Poderes (`Config/Powers`)
| Poder | Dano | Recarga / energia | Dano por segundo (teto) |
|---|---|---|---|
| Projétil de Fogo | 22 em área (raio 6) | 3,5 s / 18 | 6,3/s enquanto há energia (5 tiros = 110 de dano em ~14 s); depois só ~3/s (a energia segura) |
| Punho Elétrico (7 s ativo) | +3 por soco, raio em cadeia 9 no último golpe, descarga no dash 12 (2 cargas) | 13 s / 25 | combo vira ~55 → **~22/s** (soco puro: 12/s). Morte em ~4,6 s |
| Punho Elétrico **nível 3** | raio em cadeia em **todo** golpe | — | **Correção:** o raio só acerta OUTRO inimigo perto do alvo. No 1x1 fica em ~20/s (morte em ~5 s); o nível 3 pesa em lutas de 3+ |
| Singularidade | 3 a cada 0,5 s por 2,4 s (~14) + explosão 22 = **~36**, puxa num raio de 20 | 15 s / 30 | combo de controle: segura o alvo para os socos |

**Rajada possível em ~5 s:** Singularidade (36) + Fogo (22) + combo com Punho (55) = **~113** → mata de vida cheia. A meta do próprio projeto (`Balance.Targets.MaxBurst5 = 90`) é passada.

### Cartas e evolução (efeito "bola de neve")
- Teto das cartas: +30% de vida e 20% de resistência → vida efetiva até **~162** (1,6× um jogador que acabou de pousar).
- Evolução: nível total até 7; já existe ajuda para quem está atrás (`CatchUp` +30% de XP), mas só no XP.

### Cura e recursos na partida (`Config/Loot`)
- ~20 caixas (1 por jogador), 1 a 2 itens cada (~30 sorteios). **Vida = 10%** dos sorteios → **~3 consumíveis de vida de 35 na partida inteira, para 20 pessoas.**
- Energia: ~6 consumíveis (20%) + cristais (35) do evento.
- Vampirismo (carta) é a única outra cura: até 8% do dano, máx. 6 vida/s.

### Ambiente
| Fonte | Dano |
|---|---|
| Gás | 1,5 → 3 → 5 → 8 → 12 por segundo (5 fases, ~9 min de partida) |
| Meteoro | 18 em raio 9 (aviso de 2,2 s) |
| Queda | (altura − 60) × 1,5 → queda de 100 studs = 60 |

### Bots (`Config/Bots`)
- Usam **as mesmas regras e números dos jogadores** (vida, socos, poderes, energia, stamina). A dificuldade muda só a execução.
- Sorteio por partida: Fácil 40% / Normal 45% / **Difícil 15%** (com 1 jogador real e 19 bots: ~3 difíceis).

| Nível | Reação | Erro de mira | Bloqueia | Esquiva | Usa poder |
|---|---|---|---|---|---|
| Fácil | 0,55–0,95 s | 9° | 15% | 8% | 60% |
| Normal | 0,35–0,6 s | 5° | 30% | 20% | 80% |
| Difícil | 0,22–0,38 s | 2,6° | 50% | 35% | 95% |

- **Não existe outro NPC de combate** na partida (os bonecos de treino são só ferramenta de teste).
- A dificuldade **não se adapta** ao jogador (um iniciante e um veterano pegam o mesmo sorteio).

### Ferramenta quebrada (já consertada)
- O simulador antigo dava erro porque comparava combinações de 3 poderes e, com só 3 poderes, existe uma única combinação. Também ignorava o soco e o Punho. Foi refeito.

## 2. O que a pesquisa diz
- **Tempo para matar (TTK):** não há consenso. TTK curto põe sorte e deixa o iniciante ganhar às vezes; TTK longo dá tempo de reagir e fugir. Mortes repentinas sem aviso são a pior frustração. O Fortnite, com TTK relativamente alto, é citado como o motivo de os novatos ficarem. ([Super People, a327ex](https://a327ex.com/posts/super_people_test_session), [Medium](https://medium.com/@sams_antics/the-perfect-battle-royale-game-a94458e69414), [TechRadar](https://www.techradar.com/features/5-reasons-fortnite-still-vanquishes-all-the-online-pretenders), [gamedesignskills](https://gamedesignskills.com/game-design/battle-royale/))
- **Referência de Roblox (The Strongest Battlegrounds):** o combo de 4 socos tira **14%** da vida; a fuga do combo vem de uma esquiva especial com recarga e quebra de ragdoll. No nosso jogo um combo tira **31%**. ([wiki TSB](https://the-strongest-battlegrounds-rblx.fandom.com/wiki/Basic_Combat), [rblxguide](https://rblxguide.com/games/the-strongest-battlegrounds/updates/ragdoll-cancel-and-evasive))
- **Atordoamento:** no DevForum, travar o alvo num combo de 5 golpes "funciona mas não parece desafiador"; a sugestão é renovar o atordoamento por golpe em vez de somar. ([DevForum](https://devforum.roblox.com/t/what-makes-good-combat/1999076), [DevForum hitstun](https://devforum.roblox.com/t/hitstun-for-combat-game/984510))
- **Cura e "terceira parte":** quem ganha uma luta fica com pouca vida e morre para quem chega depois; a resposta do Fortnite foi curar por eliminação (Siphon, 75 de vida em 5 s em alguns modos). ([Fortnite v34.10](https://se7en.ws/fortnite-v34-10-patch-notes-introducing-pump-dump-return-of-the-getaway-ltm/?lang=en), [Steam Apex](https://steamcommunity.com/app/1172470/discussions/0/5401527630812855351))
- **Bots:** Fortnite e PUBG põem **mais bots e mais fáceis** para quem é novo ou está perdendo, e tiram conforme o jogador melhora. O objetivo declarado é não deixar o novato ser atropelado nas primeiras partidas. ([TechRadar v10.40](https://www.techradar.com/news/fortnite-v1040-update-brings-new-bots-to-make-you-a-better-player), [Naavik](https://naavik.co/digest/guide-to-matchmaking/), [games.gg](https://games.gg/fortnite/guides/sbmm-fortnite-explained/))

## 3. Problemas encontrados (por gravidade)
1. **Quase não há cura.** ~3 curas de 35 para 20 pessoas e nenhuma regeneração: quem leva dano no começo chega ao fim com pouca vida, e quem vence uma luta morre para o próximo.
2. **Punho Elétrico nível 3** solta raio (com atordoamento curto) em quem estiver perto do alvo a cada golpe: forte em lutas de 3 ou mais.
3. **Rajada com os três poderes passa de 100** em ~5 s (meta do projeto: 90).
4. **Bots não protegem o iniciante.** ~3 bots difíceis por partida, com reação de 0,2–0,4 s e bloqueio em 50%, para qualquer jogador.
5. **Bola de neve:** quem pega cartas chega a 1,6× a vida efetiva de quem acabou de pousar.
6. **Poderes não são bloqueáveis** e o Projétil é mais difícil no celular (mira com o dedo).
7. **O simulador de balanceamento está quebrado**, então nenhuma mudança é medida.

## 4. Propostas (para aprovar uma a uma)
| # | Proposta | Mudança sugerida |
|---|---|---|
| A | **Cura por eliminação** | Eliminar alguém cura **+30 de vida em 3 s** e dá +20 de energia (vale para bots também) |
| B | **Mais cura nas caixas** | Peso de Vida 10 → **25** (tirando de Carta 50 → 40 e Fragmento 20 → 15) → ~7–8 curas por partida |
| C | **Regeneração lenta fora de combate** | Ligar `Regen` com teto: 1 de vida/s depois de 6 s sem dano, **só até 50%** da vida |
| D | **Nerf do Punho nível 3** | Raio em todo golpe com **50%** do dano (9 → 4,5), ou raio no máximo a cada 0,6 s |
| E | **Rajada** | Explosão da Singularidade 22 → **18**; alvo puxado pela Singularidade não sofre atordoamento extra dos socos (só dano) |
| F | **Bots que ajudam o novato** | Nas 5 primeiras partidas do jogador: sem bots Difíceis e 70% Fáceis. Depois, o sorteio acompanha o resultado das últimas partidas (perdeu muito → bots mais fáceis) |
| G | **Bola de neve** | Teto de vida das cartas 30% → **20%** (vida efetiva máx. ~150 em vez de ~162) |
| H | **Medir antes de mexer mais** | Consertar o `BalanceSim` para os 3 poderes atuais; registrar no `MatchLog` o tempo de cada luta, a causa da morte (soco, poder, gás, queda, bot/jogador) e a vida de quem venceu |

O soco (31 por combo, ~8 s para matar) e o Projétil de Fogo parecem razoáveis para começar: TTK mais longo dá tempo de reagir, que é o que a pesquisa aponta como mais amigável para quem chega. A proposta é **não mexer neles** até ter os números do item H.

## 5. Aplicado em 2026-12-20
Aprovado e aplicado: B, C (versão bem sutil: 0,5/s, 10 s fora de combate, até 40%), D, E, F, G, H. **A (cura por abate) recusado**: pode virar carta no futuro.

Simulador novo (teto teórico 1x1, tudo acerta), depois das mudanças:

| Nível | Só soco | Soco + Fogo | Soco + Punho | Soco + Singularidade | Os 3 |
|---|---|---|---|---|---|
| 1 | 5 s: 62, mata em 8,8 s | 91, 5,8 s | 95, 5,1 s | 87, 6,4 s | **126, 3,3 s** |
| 3 (pior escolha) | 62, 8,8 s | 103, 4,8 s | 115, 4,6 s | 102, 4,8 s | **152, 3,5 s** |

A meta do projeto (`Balance.Targets`: máx. 90 em 5 s, mín. 4 s para matar) foi escrita para os poderes sozinhos; com o soco junto quase tudo passa dela.
Falta decidir se a meta muda (contando o soco) ou se o dano baixa. Os dados reais de luta (MatchLog: tempo de luta e vida de quem matou) vão ajudar a decidir.
