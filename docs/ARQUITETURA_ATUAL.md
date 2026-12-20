# Arquitetura atual do código (mapa de módulos)

> Atualizado em 17/12/2026, depois da Fase 1 (adequação ao `ARCHITECTURE.md`).
> Este arquivo descreve **o que existe hoje** no `src/`. As regras ficam no `ARCHITECTURE.md`.
> Se mudar um módulo, um contrato ou um evento, atualize este arquivo junto.

## Visão geral

- **Rojo:** sincroniza `src/` com o Studio (`default.project.json`). O mapa (`Workspace.World`) vive só no Studio.
- **Servidor autoritativo.** O cliente envia só intenções (via `client/Lib/Commands`). O servidor valida tudo: dono, distância, estado, recarga, saldo e taxa.
- **Inicialização:**
  - Servidor: `server/Main.server.luau` faz `require` de todos os serviços. Depois roda todos os `Init()` na ordem e, por fim, cada `Start()` em sua própria thread, protegido por `pcall`.
  - No Studio, o servidor também roda `server/Lib/SelfTest`.
  - Cliente: `client/Main.client.luau` faz o mesmo com os controllers.

### Ordem dos serviços (servidor)

1. `DataService`: perfil, migrações, trava de sessão e autosave.
2. `SyncService`: replica o perfil para o dono e envia `Fx` e `Notify`.
3. `SettingsService`
4. `FollowerService`: as criaturas do time seguem o dono.
5. `InventoryService`: concede criaturas, mantém o bestiário e trata equipar e desequipar.
6. `EconomyService`: Gold, comida, venda e compra.
7. `ForageService`: coleta de comida no mapa.
8. `SpawnService`: selvagens, reserva, vida e atordoamento.
9. `CaptureService`: domesticação com comida (minigame).
10. `TeamService`: vida do time, líder, recuperação fora de luta e parceiro inicial.
11. `SkillService` calcula o dano total e aplica cura e escudo. O `CombatService` envia `SkillCast` na carga e `SkillLaunch` ao soltar, ou `SkillFizzled` se a carga falhar. A cada contato confirmado, aplica uma parcela do dano e envia `SkillUsed`. Os campos `Travel`, `Hits` e `Interval` de `Config.Skills` definem o ritmo. A Trove da luta cancela tarefas pendentes ao terminar.

    Os botes da equipe usam `StrikeEpoch` para antecipar o movimento e `BattleHit` para confirmar o impacto. O selvagem inicia o bote com `CounterStart` e só machuca a criatura em campo em `CounterHit`. A troca de criatura durante o bote evita o golpe. A Faísca usa `SpellCast` no lançamento e `SpellConfirmed` no dano.

    A Faísca do Domador usa `BattleSpell`. Ao segurar, o cliente envia `Begin` e inicia `ArcaneCharge` localmente. Ao soltar, envia a direção atual ou `Cancel`. O servidor mede a duração, valida a mira e agenda o dano após `Flight`. A carga da conjuração é independente de `BattleState.SpellCharge`, que conta os acertos para a Superfaísca. A esquiva perfeita completa o combo. Cancelar a conjuração preserva o combo e a recarga. Os tempos e multiplicadores ficam em `Config.Combat.Spell`.
12. `CombatService` abre a luta no primeiro impacto da Faísca em um selvagem livre. `FreeAim` encontra o primeiro alvo na direção informada, respeitando alcance e obstáculos. A reserva é validada no impacto.
13. `PortalService` nunca ancora nem puxa o personagem: ele é do cliente, e a posição do servidor chega atrasada (o boneco voltava para trás). O `PortalController` congela o boneco no cliente e o faz andar até o véu (`PortalWarp.Gate`). Ele o solta e corta a animação de andar no início da revelação. O servidor só move o personagem com a tela coberta. No mesmo Place, `PortalWarp` inicia o pré-carregamento com foco de replicação no destino. O cliente cobre a tela, posiciona a câmera e verifica cenário próximo, piso, recursos e estabilidade dos quadros antes de enviar `portalCovered`. O servidor posiciona o avatar e envia `PortalArrived`. O cliente estabiliza a câmera, revela a chegada e envia `portalReady` para liberar o movimento. Falha ou tempo esgotado cancela a viagem e restaura a origem. Os eventos usam um token por viagem. Os tempos de renderização em `Config.Portal` são uma margem para as sombras, sem confirmação direta da GPU.
14. `EggService`: ovo inicial. O perfil nasce com `Starter = "Egg"` (schema v4; perfis antigos com criaturas migram para `"Hatched"`). O remote `HatchEgg` valida o ovo pendente e a distância ao altar (`Config.Eggs.AltarRange`), sorteia a espécie por peso de raridade (`Config.Eggs.Starter`, PROVISÓRIO), concede a criatura, marca `"Hatched"` e envia o Fx `EggHatch` para todos. O time e o seguidor só são atualizados depois de `Config.Eggs.Reveal` segundos, para não estragar a surpresa. No cliente, o `EggController` mostra o ovo reservado no altar (`World.Hub.Shrine.Altar`, modelo `ReplicatedStorage.Assets.StarterEgg`) e roda a cena da revelação; os outros jogadores veem só a explosão. O `TeamService.ensureStarter` só age depois de chocar.
15. `TamerService`: vida do Domador. Guarda vida, último dano e desmaio por jogador, e publica nos atributos `TamerHp`, `TamerMaxHp` e `TamerDown` do Player. API: `hp`, `isDown`, `damage(player, amount, source?)`. Em 0, desmaia: tira `Config.Tamer.DeathGoldLoss` do Gold, envia o Fx `TamerDown` e, depois de `DeathDuration`, chama `PortalService.sendHome` e envia `TamerRevived`. Recupera vida fora de luta. O `CombatService` aplica o dano do golpe em área (`WildImpact` leva `TamerDamage`), recusa luta com o Domador desmaiado e encerra a luta com o motivo `"TamerDown"`. `PortalService.sendHome` leva o jogador ao `Arrival_Hub` e bloqueia viagens durante o desmaio.
16. `DevService`: só funciona no Studio. `DevGrant` aceita `TamerHp` para testar o desmaio.

## Padrões aplicados (onde estão)

| Padrão (ARCHITECTURE.md) | Onde |
|---|---|
| FSM §3 | `shared/Util/StateMachine.luau` (genérico). O `CombatService` controla a luta (`Fighting ⇄ Stunned → Ended`). O `SpawnService` usa a tabela `TRANSITIONS` (`Available → Reserved → Available \| Captured`); toda mudança passa por `setState`. No `CaptureService`, os estados (`Choosing → Feeding`) são exclusivos por jogador e estão documentados no cabeçalho do arquivo. |
| Data-driven §5 | `shared/Config/*`, validado no boot por `server/Lib/ConfigCheck`. Os valores pendentes estão marcados PROVISÓRIO. |
| Service/Controller §7 | `server/Services/*` e `client/Controllers/*` |
| Observer §8 | `server/Lib/Events.luau`, com os sinais de fatos já confirmados (lista abaixo). `TeamService.Changed` faz o `CombatService` reenviar o `BattleState`. |
| Strategy §9 | `SkillService`: cada efeito (Damage, Heal, Shield) é uma estratégia. `Config.Skills[x].Kind` escolhe a entrega: Projectile, Area, Dash, Heal e Shield ficam no `WorldFxController`; Beam, Erupt, Hex, Rain, Zone, Summon e Regen ficam no `Lib/PowerFx`. |
| Command §11 | `client/Lib/Commands.luau`: attack, castSkill, castSpell, switchCreature, feed, feedAttempt, cancelCapture, equip, unequip, sell, buyFood, setSetting, portalCovered, portalReady, requestState e devReset. **Nenhum controller chama `FireServer` direto.** |
| Factory §12 | `server/Lib/CreatureFactory.luau` (modelo de criatura selvagem) |
| Servidor autoritativo §15 | `server/Lib/Remote.luau` (token bucket por remote) e `server/Lib/Guard.luau` (validadores) |
| `--!strict` §17 | Todos os arquivos `.luau` |
| Ciclo de vida §18 | `shared/Util/Trove.luau` cancela os ataques pendentes ao encerrar a luta. O primeiro disparo é independente e revalida jogador e alvo no contato. |
| Loops centrais §19 | Um loop de lutas (`CombatService`), um de recuperação (`TeamService`), um de reposição de selvagens (`SpawnService`) e um de vigia das sessões (`CaptureService`). |
| Fonte única §23 | Vida do time: só no `TeamService`. Estado do selvagem: só no `SpawnService`. Gold: só no `EconomyService.addGold`/`trySpend`, menos a venda, que fica dentro do `EconomyService`. |
| Testes §29 | `server/Lib/SelfTest.luau`: StateMachine, Trove, fórmulas para todas as espécies, variantes e tamanhos, Kind dos poderes e faixa do indicador. Roda só no Studio. |

## Eventos de servidor (`server/Lib/Events.luau`)

| Evento | Argumentos | Quem dispara |
|---|---|---|
| CreatureCaptured | player, creatureId, species, mutation, size, isNewSpecies | `InventoryService.grant` |
| CreatureDefeated | player, species, rarity, goldReward | `CombatService` (derrotar) |
| CreatureSold | player, creatureId, species, gold | `EconomyService` (venda) |
| BattleStarted | player, spawnId, fighterId | `CombatService` |
| BattleEnded | player, spawnId, reason | `CombatService` (motivos: Lost, Leash, Fled, Switched, Silent) |
| GoldChanged | player, newGold, delta | `EconomyService` (addGold, compra, venda) |
| CreatureEquipped / CreatureUnequipped | player, creatureId | `InventoryService` |
| WorldEntered | player, worldId | ainda sem emissor (reservado para o `PortalService`) |

Ninguém escuta esses eventos ainda. Eles existem para bestiário, missões, estatísticas e analytics, sem acoplar esses sistemas aos serviços de origem.

## Contratos entre serviços (servidor)

- **TeamService:** `hp`, `damage`, `heal`, `firstAlive`, `active`, `setActive`, `fighter`, `setInBattle`, `snapshot`, `refresh`, `ensureStarter`, `grantXp` e o sinal `Changed`.
  - Níveis (`Config.Levels`): o registro guarda `Level`/`Xp`; `Levels.addXp` faz as subidas; `Formulas` aplica `strengthMult`/`hpMult`. `grantXp(player, n)` dá XP igual ao time equipado (chamado por `CombatService.defeat` e `CaptureService` ao domar), aumenta a vida atual na mesma medida do máximo, marca `Level` no modelo do companheiro (`FollowerService.setLevel`) e solta o Fx `TeamXp` `{UserId, Amount, Gains={Id, Level, Xp, Next, Ups}}`. O selvagem leva `Level` no registro do spawn e no atributo do modelo; o `snapshot` leva `Level`, `Xp` e `Next`.
  - `CombatService.ensureStarter` e `CombatService.refresh` continuam existindo, só repassando a chamada (o `DevService` usa).
- **TalentService** (nível do Domador e árvore; `Config.Levels.Tamer`, `Config.Talents`):
  - Dados: `data.Tamer {Level, Xp}` e `data.Talents {nó = posto}` (save v7; a migração corta postos inválidos e zera a árvore se gastou mais do que tem).
  - `bonus(player, stat)`, `level(player)`, `grantXp(player, n)` e o sinal `Changed`. Remotes `LearnTalent(nó)` e `ResetTalents()` (fora de luta).
  - Atributos do Player: `TamerLevel`, `TamerXp`, `TamerNext`, `TalentPoints`. Fx `TamerXp` (dono), `TamerLevelUp` (todos), `TalentLearned`, `TalentReset`.
  - As três constelações afetam apenas o Domador. Sobrevivência melhora vida, regeneração, defesa e a cura pessoal de Florescer. Exploração melhora a corrida a pé, a esquiva, o Gold e o XP do Domador. Magia melhora Pulso, Cometa, Torrente e a finalização.
  - `TamerService`, `TamerMagic` e `CombatService` aplicam os efeitos de combate. `TalentService` publica `TalentSprint`, `TalentDodgeRange` e `TalentDodgeRecovery` para os controles de movimento. O servidor valida a recarga da esquiva. A migração devolve os pontos de talentos removidos ou sem pré-requisito.
  - Cliente: `TalentController` (selo no HUD, painel da árvore, tecla K, faixa de nível). `Juice.column` é a coluna de luz de subir de nível (Domador e criaturas).
- **SkillService:**
  - `skillFor(species, slot)`
  - `cast(ctx, skill)` devolve `{Damage, Crit, Healed, Shield}`. O `ctx` traz `GrantShield` e `ForceCrit` (alvo marcado), que vêm do `CombatService`.
  - Efeitos por contato ficam no `CombatService`, porque dependem da luta:
    - status do selvagem em `Battle.Status`, refletidos nos atributos `StPoison`, `StSlow`, `StRoot`, `StVuln` e `StMark` do modelo;
    - dreno, cura do time (`TeamHeal`), detonar e o raio interrompível (`Battle.Beam`).
  - Fx novos: `SkillInterrupted` (raio cortado), `StatusTick` (veneno) e `ChargeCancelled.Interrupted` (raiz cortou o golpe avisado).
  - Visual no cliente: `Lib/PowerFx` (entregas novas e ícones de status).
  - Kits e categorias: `docs/PODERES.md`.
  - Boneco de treino (`Config.Dummy`):
    - `SpawnService.dummyFor(player)` cria a cópia virtual `Dummy_<UserId>`, que aponta para o modelo único (`SpawnId` "Dummy"). A cópia nunca escreve atributos no modelo.
    - O `CombatService` trata `spawn.Dummy`: não atordoa, não revida e não tem prazo; ao esvaziar, a vida enche de novo. A vida de cada jogador vai nos atributos `DummyHP`/`DummyMaxHP` do jogador, e o `TrainingController` a copia para `HP`/`MaxHP` do modelo só no cliente dele. O elemento vem do atributo do jogador `DummyElement`, e o relógio dos botes vai em `DummyStrike`. A Faísca usa uma vida de referência.
    - Remotes `DummyElement` e `DummyStop`.
    - Cliente:
      - `WorldFxController` liga `Dummy_*` ao mesmo registro (metatable em `wildBySpawn`), usa a placa normal e a reação normal (empurrão + pulinho);
      - `TrainingController` cuida do prompt, do painel, do atributo local `Element` no modelo e do medidor (soma os Fx `BattleHit`, `SkillUsed`, `StatusTick` e `SpellConfirmed` da minha luta).
    - `FreeAim` ignora os próprios alvos na checagem de parede.
  - Variantes elementais (`Config.Variants`, ver `docs/ELEMENTOS.md`):
    - o registro da criatura guarda `Element` (nil = elemento da espécie); `Formulas.rarityOf` e `Variants.multiplier` dão raridade e multiplicador;
    - `CreatureVisual.applyVariants` troca a skin (`Shared/VariantSkins/<Espécie>_<Elemento>`, SurfaceAppearance via Rojo) e marca `Variant`/`Element`/`Rarity` no modelo;
    - `Lib/VariantFx` (cliente): contorno, luz, aura de partículas, aviso de "variante por perto" e brilho atrás dos retratos de UI;
    - as texturas saem de `tools/variant_skins.py` (`assets/creatures/variants/`).
  - Elementos (`Config.Elements`, ver `docs/ELEMENTOS.md`):
    - todo dano é multiplicado por `Elements.multiplier`;
    - o selvagem informa o elemento pelo atributo `Element` do modelo, que `CreatureVisual.applyVariants` define;
    - o time usa `Formulas.elementOf(rec)`;
    - os fx `BattleHit`, `CounterHit`, `WildImpact`, `StatusTick` e de poder levam `Element` ("Strong"/"Weak"/"Neutral");
    - o cliente pinta o dano e mostra o aviso; o ícone fica em `UI/ElementBadge`.
- **SpawnService:**
  - Reserva e estado: `reserve`, `release`, `markCaptured`.
  - Vida e prompts: `setHp`, `setStunned`.
  - Movimento: `moveTo`, `groundAt`.
  - O prompt Domar envia `TameRequested`. Durante o atordoamento, a barra `BattleState.FinishLeft` indica quantas Faíscas ainda são necessárias. O último acerto retira o alvo da tabela de spawns, desabilita o prompt e mantém o modelo por tempo suficiente para `DefeatFx` animar a queda e a desintegração.
- **CaptureService:** `choose(player, spawnId)` (o `CombatService` chama ao Domar) e `isCapturing(player)`.
- **EconomyService:** `addGold`, `trySpend`, `grantFood`, `takeFood`, `foodCount`.

## Cliente

- **Controllers:** um por responsabilidade (Battle, Capture, Inventory, Shop, Hud, Portal, WorldFx e outros).
- **Domador:** `DodgeController` (esquiva com Espaço/B em luta; impulso por `LinearVelocity`, o servidor valida em `CombatService` pelo remote `Dodge` e dá invencibilidade até `DodgeUntil`) e `TamerController` (barra de vida, vinheta de vida baixa e cena do desmaio). O atributo local `Cinema` esconde HUDs e bloqueia a esquiva durante cenas.
- **Libs:** `Commands` (intenções), `Audio`, `Juice` (feedback), `CombatFeedback`, `CompanionMotion` e `CreaturePose` (animação dos ossos do GLB).
- **UI:** `Build`, `Panel`, `Theme`, `CombatDeck`, `SkillGlyph`, `Art` (imagens da UI: ícones das folhas e molduras 9-slice; IDs em `Config/UiArt`, guia em `docs/UI_ARTE.md`).
- **Dívida conhecida:** o `WorldFxController` tem cerca de 1.700 linhas (efeitos de mundo, luta, poderes e captura). Dividir por assunto quando ele for mexido de novo; não vale reescrever só por tamanho (ARCHITECTURE.md).

## Como testar depois de mexer

1. Rojo conectado e Play no Studio. Conferir no Output:
   - `[SelfTest] 6/6 ok`;
   - nenhum erro vermelho.
2. Testar o loop completo:
   - carregar a Faísca, errar sem abrir luta, acertar um selvagem e testar Q e F,
   - atordoar → Domar → comida → minigame → sucesso;
   - atordoar → acertar duas Faíscas → queda, desintegração e uma recompensa em Gold,
   - trocar o líder; desequipar e equipar.
