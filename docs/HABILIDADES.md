# Relatório das habilidades (poderes)

Estado em 2026-12-03. Os valores vêm de `ReplicatedStorage.Shared.Config.Powers.<Id>`. O servidor resolve os
números por nível e escolha (`Shared.Utilities.PowerStats.Resolve`) e o comportamento fica em
`ServerScriptService.Server.Powers.Behaviors.<Archetype>`. O cliente só desenha (VFX em `Client.VFX`).

## Regras gerais

| Regra | Valor |
|---|---|
| Espaços de poder (Q / E / R) | 3 |
| Energia | 100, regenera 2,5/s (~40 s para encher), pausa 2 s depois de lançar |
| Estamina | 100, regenera 8/s, pausa 2 s depois de gastar |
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
  - **desmonta casas e prédios da cidade** num raio de 32: até 70 peças de até 30 studs, as mais próximas do núcleo, que giram em
    órbita em volta do buraco negro. Peças maiores que 30 (o bloco sólido de cada prédio, paredes e lajes de até 64 studs) são
    **quebradas em blocos** (grade de até 4 por eixo): cerca de 40 % das peças de cada uso são blocos desses, os outros blocos ficam no
    lugar e o prédio ganha um buraco (a peça original fica invisível). Quem escolhe/quebra é o módulo `Powers/MapInteraction`
    (config em `Shared/Config/MapInteraction`): só `Cidade` e `Condominios`; **nunca** chão, rua, calçada, água, ponte, túnel, relevo
    nem as paredes invisíveis do limite. No máximo 250 peças com física ao mesmo tempo e 1500 fora do lugar na partida.
- No fim, **explode**: 22 de dano num raio de 10 e **arremessa** jogadores (85 para fora + 32 para cima) e as peças para
  longe, com giro. As peças soltas **não colidem com personagens** (grupo de colisão `Debris`), não empurram nem prendem ninguém.
- **As peças NÃO voltam ao lugar.** 1,5 s depois do fim do efeito elas assentam (caem) e, quando param (ou em até 9 s), **congelam onde
  estão** e viram entulho sólido até a próxima partida. Entulho pode ser puxado de novo por outra Singularidade. Se um jogador estiver
  dentro da peça na hora de congelar, ela espera (até 10 s; depois congela atravessável) para ninguém ficar preso. Peça que cai no
  vazio volta na hora ao lugar. Tudo (inclusive os blocos criados) volta ao normal no início/fim da partida (`LootService.Cleanup` →
  `RestoreAll`).
- Para uma peça não ser solta, use a tag `NoSingularity` ou `NoDisplace`.
- Recarga 15 s, energia 30, **preparação 0,7 s** (lançamento aos 0,7 s), interrompível.
- **Nível 2:** dano ×1,2. **Nível 3:** atração, objetos e duração maiores.
- **Escolhas:** Atração maior (×1,3) / Explosão mais forte (dano ×1,3, empurrão ×1,25) / Recarga menor (×0,8).
- **Visual (`SingularityVFX`, feito com a skill de VFX):**
  - **abertura:** núcleo, disco de acreção girando, anéis encolhendo e sucção de partículas;
  - **explosão:** flash, anéis claro e escuro, onda de choque, raios, estilhaços, fumaça e tremida de câmera.

## Poderes removidos

O jogo tem **só 3 poderes aprovados**: Projétil de Fogo, Punho Elétrico e Singularidade. Em 2026-12-05 foram removidos
Teleporte, Explosão Sísmica, Onda de Repulsão, Reflexão, Prisão de Gelo e Lança Elétrica (não tinham sido aprovados). O
código deles continua no git, no commit `3770b8c` (`Config/Powers/*.luau`), se algum voltar a ser aprovado.

Os comportamentos de motor usados por eles (`AreaBurst`, `Blink`, `Dash`, `Reflect`, `Shield`, encadeamento e reflexão
de projéteis, orçamento de mobilidade) continuam no código, mas nenhum poder atual os usa. O antigo `EnergyBarrier` foi
substituído pela Singularidade.
