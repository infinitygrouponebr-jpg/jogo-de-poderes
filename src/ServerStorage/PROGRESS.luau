--[[
PROGRESSO - Power Battle Royale (apos Etapas 1-10)

IMPLEMENTADO (testado em playtest, 43/43 testes de servidor passando)
- Etapa 2 Infra: Balance central, Remotes (7), RateLimiter, MatchService (Waiting>Countdown>Drop>InMatch>Result>reset),
  EntityService (jogadores + NPCs CombatDummy), escala R15 travada.
- Etapa 3 Combate: CombatService (dano unico, escudo, resistencia com teto, dano max/golpe, credito de kill),
  StatusService (Root/Stun com DR + imunidade + teto 2s, Slow, Stagger), ProjectileService (loop unico Heartbeat, Spherecast).
- Etapa 4 Poderes: 3 slots, 3 poderes aprovados (Projetil de Fogo, Punho Eletrico, Singularidade); os outros 6 poderes foram removidos em 2026-12-05 (nao eram aprovados; codigo no git, commit 3770b8c),
  3 niveis + escolhas de nivel 2 (Chain/Explode/EndBurst funcionais), energia, recarga, conjuracao interrompivel.
- Cliente: input Q/E/R + botoes (toque), HUD minimo, VFXManager com pooling e overrides por poder.

- Etapa 5 Evolucao: Config/Evolution, EvolutionService (XP por dano/kill/fragmento/evento, tetos por acao e por vitima,
  soma maxima de niveis 7, intervalo 20s entre evolucoes, catch-up 0.8x-1.3x). Nv2 exige escolha (painel), Nv3 e automatico.
  Testes: EvolutionTests (22/22) + CombatTests (43/43). Fluxo cliente->servidor da escolha validado.
- Etapa 6 Cartas: Config/Cards (7 cartas, 3 raridades, 8 por partida, tetos globais), CardService (Grant/Discard/Roll),
  atributos sempre recalculados da lista (nao excedem o teto). Vitalidade, Resistencia, Agilidade, Energia, Recuperacao
  (limitada, atraso 4s apos dano), Precisao (so Ataque/Controle), Vampirismo (limite 6 HP/s). Regen gratuita do Roblox removida
  (script Health vazio). UI lateral de cartas. Testes: CardTests 23/23, EvolutionTests 22/22, CombatTests 43/43, BalanceLint limpo.
- Etapa 7 Loot e mapa: Config/Loot, LootService (so orbes de poder e cristais; baus e altares removidos em 2026-12-05; orbe visual no cliente: Client/VFX/LootOrbVFX), pickup pendente
  quando o inventario esta cheio (substituir/cancelar/expira em 15s), poder sem espaco vira orbe no chao, poderes de quem morre
  viram orbes, eventos (chuva de meteoros, cristais de energia; a capsula de suprimentos saiu com os baus) com anuncios e telegrafo. Distribuicao
  aleatoria por partida (chance por tier, limites por tipo, tipos permitidos por ponto). Mapa placeholder: 60 pontos + 30 coberturas.
  Testes: LootTests 27/27 + Combat 43 + Evolution 22 + Cards 23.
- Etapa 8 Battle Royale: Config/Zone + Config/Match, ZoneMath (compartilhado), ZoneService (fases Hold/Shrink, novo circulo sempre dentro
  do anterior, dano verdadeiro 1 Hz, estado em ReplicatedStorage.ZoneState), DropService (queda de 250 studs com planeio no cliente,
  limite de tempo, poderes bloqueados), MatchService v2 (times Solo/Duplas/Esquadroes via MatchRules, ordem de eliminacao, colocacao,
  recompensas, resultado completo), UI: zona visual + indicador + aviso fora da zona, planeio, espectador, tela de resultado.
  Partida completa validada: Waiting>Countdown>Drop>InMatch>Result>reset (loot/zona limpos, personagem recarregado).
  Testes: MatchTests 29/29 + Loot 27 + Combat 43 + Evolution 22 + Cards 23 = 144; BalanceLint limpo.
- Etapa 9 Interface e efeitos: InventoryPanel (poderes com stats reais/XP/fraqueza, cartas com descarte, configuracoes de efeitos e som, tecla B
  + botao), CombatFeedbackUI (marcador de acerto, direcao do dano, status, barra de conjuracao, vinheta de vida baixa, confirmacao de kill),
  AudioManager + SoundBank (sons temporarios do proprio Roblox, 10 vozes reutilizadas, atenuacao por distancia, troca de ids em um lugar),
  VFX orientado a dados (PowerStyles, trilha so em qualidade alta, orcamento 60/25 incluindo numeros de dano), CastDenied no cliente.
  Servidor: HitConfirm, DamageTaken (com origem), posicao na eliminacao. Auditoria de layout (UI/LayoutAudit) em iPhone 17 Pro
  paisagem/retrato, Galaxy A06, iPad Pro M5 e Xbox: sem sobreposicao; 3 problemas achados e corrigidos (feed x botao, feed x banner, orcamento de VFX).
  Testes servidor: Match 29 + Loot 27 + Combat 43 + Evolution 22 + Cards 23 = 144; lint limpo.
- Etapa 10 Testes, seguranca e desempenho:
  * PlayerData (ProfileStore real/memoria): estatisticas/moedas/historico permanentes, UpdateAsync com trava de sessao (JobId+hora),
    retentativas com backoff, modo temporario somente leitura, autosave escalonado, BindToClose, esquema versionado. No Studio sem
    publicar cai para memoria. PersistenceTests 20/20.
  * Anti-exploit: MovementValidator (2 Hz; teletransporte e speedhack corrigidos; dash/blink/queda dao "graca"), fuzz de todos os remotes
    (NaN, inf, tipos errados, strings gigantes, flood) sem erro no servidor, rate limit confirmado.
  * Desempenho: Feedback com filtro de relevancia (raio 300; projeteis guardam destinatarios), 150 projeteis simultaneos sem queda de frame
    (media 16.95 ms vs 16.67 ms base), 25 ciclos de loot sem vazar instancias/handlers.
  * Balanceamento: BalanceSim avalia 84 combinacoes x todas as escolhas (dano, burst 5s, controle, defesa, absorcao, TTK). Ajuste feito:
    fadiga defensiva = max(1.5 s, duracao x 1.5) -> defesa maxima 50% do tempo, nenhuma combinacao fora das metas.
  * Multiplayer REAL (StudioTestService, 3 clientes simulados): partida Solo completa (queda, combate, eliminacoes, resultado, recompensas,
    persistencia, reset) + Duplas com desconexao: 29/29. Script: ServerScriptService.MultiplayerScenario (rodar com
    StudioTestService:ExecuteMultiplayerTestAsync(3, "mp:3")).
  * Atributos Dev* so valem no Studio (devAttr ignora fora dele).
  * Interface reformulada com o Free Icon Pack (33 icones enviados; Shared/Config/Icons): HUD, inventario, cartas, evolucao, loot, resultado,
    zona e itens do mundo.

PENDENTE
- 7 Loot, 8 Zona/Queda real,
  9 UI/inventario completo, 10 testes multiplayer/mobile, DataStore (estatisticas permanentes).

DECISOES
- Personagem R6 (mudado pelo usuario em 2026-12-03). Hitbox por Spherecast no servidor (independente do rig).
- Animacoes de combate/movimento em Shared.Config.Melee.AnimationSets (R6 = originais do Kryfall, R15 = convertidas); escolhidas pelo RigType.
- Sem lag compensation por ora (projeteis lentos); gancho: ProjectileService.
- Dash/knockback de jogadores aplicado pelo cliente dono (limites validados no cliente), orcamento de mobilidade no servidor.

RISCOS CONHECIDOS
- Movimento do jogador e autoridade do cliente (padrao Roblox): sem anti-speedhack/teleport ainda.
- Feedback usa FireAllClients (sem filtro de relevancia): filtrar por distancia na Etapa 10.
- Pontos de loot em Workspace.LootPoints (atributos Tier, AllowedTypes). Pontos com LootType=Altar ficaram sem uso. Mapa final: substituir/ajustar os pontos.
- Observacao de testes: ao dar require em modulos pelo execute_luau, o Studio cria uma segunda copia do modulo (e das GUIs do cliente); para UI real, dirija pelo servidor/teclado e leia a GUI.
- DevNoMovementCheck esta LIGADO no Workspace (necessario para os testes que teletransportam); fora do Studio e ignorado.
- Icones: licenca do pack proibe revender/redistribuir os arquivos; os 33 assets estao na conta do criador (privados).
- Atributos Dev* extras: DevCountdown, DevResultTime, DevDropSeconds, DevMode, DevTeamSize (remover antes de publicar).
- Espectador e planeio sao minimos: sem camera de morte elaborada; recompensas apenas exibidas (persistencia na Etapa 10).
- Atributos Workspace DevCombatAlways / DevAutoLoadout / DevMinPlayers: REMOVER antes de publicar.
- Game Settings > Avatar: forcar R6.

TESTES: require(ServerScriptService.Server.Tests.CombatTests).RunAll() (playtest, datamodel Server);
        require(ServerScriptService.Server.Tests.BalanceLint).Run() / .Report() (edicao).
PROXIMA: playtest humano em celular real, publicar o place (DataStore real), mapa final, VFX/sons definitivos, loja/cosmeticos.
API para loot (Etapa 7): EvolutionService.GrantFragment(entity) / GrantEventReward(entity); entity.PendingPickup + remote EquipSwap.
]]
return {}


--[[ Ajuste de HUD mobile/configurações
- HUD móvel: poderes redondos em arco ao lado do botão de pulo; vida/energia ao centro; mochila abaixo; engrenagem fixa no canto superior direito.
- UI/LayoutManager: elementos do HUD móveis (inclusive o botão de pulo do Roblox); só a engrenagem é fixa. Posições valem só na sessão.
- UI/SettingsPanel: abas Áudio, Gráficos, Controles. Tecla B via ContextActionService.
- Música: definir Settings.MusicTrackId. Lista de jogadores do Roblox desativada.
]]
