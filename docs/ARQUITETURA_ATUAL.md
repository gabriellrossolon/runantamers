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
11. `SkillService`: efeitos dos poderes (Strategy). O `CombatService.useSkill` roda em duas fases: envia o Fx `SkillCast` (carga, `Windup` no payload), espera `Config.Combat.SkillWindup` (com um `Trove:delay` da luta) e então aplica o efeito (`SkillUsed`) ou cancela (`SkillFizzled`). `BattleState.Casting` bloqueia outro poder durante a carga.
12. `CombatService`: sessões de provocação e de luta.
13. `PortalService`
14. `EggService`: ovo inicial. O perfil nasce com `Starter = "Egg"` (schema v4; perfis antigos com criaturas migram para `"Hatched"`). O remote `HatchEgg` valida o ovo pendente e a distância ao altar (`Config.Eggs.AltarRange`), sorteia a espécie por peso de raridade (`Config.Eggs.Starter`, PROVISÓRIO), concede a criatura, marca `"Hatched"` e envia o Fx `EggHatch` para todos. O time e o seguidor só são atualizados depois de `Config.Eggs.Reveal` segundos, para não estragar a surpresa. No cliente, o `EggController` mostra o ovo reservado no altar (`World.Hub.Shrine.Altar`, modelo `ReplicatedStorage.Assets.StarterEgg`) e roda a cena da revelação; os outros jogadores veem só a explosão. O `TeamService.ensureStarter` só age depois de chocar.
14. `DevService`: só funciona no Studio.

## Padrões aplicados (onde estão)

| Padrão (ARCHITECTURE.md) | Onde |
|---|---|
| FSM §3 | `shared/Util/StateMachine.luau` (genérico). Usado no `CombatService`, nas duas sessões: **Luta** (`Fighting ⇄ Stunned → Ended`) e **Provocação** (`Idle → Windup → Charging → Done \| Aborted`). O `SpawnService` usa a tabela `TRANSITIONS` (`Available → Reserved → Available \| Captured`); toda mudança passa por `setState`. No `CaptureService`, os estados (`Choosing → Feeding`) são exclusivos por jogador e estão documentados no cabeçalho do arquivo. |
| Data-driven §5 | `shared/Config/*`, validado no boot por `server/Lib/ConfigCheck`. Os valores pendentes estão marcados PROVISÓRIO. |
| Service/Controller §7 | `server/Services/*` e `client/Controllers/*` |
| Observer §8 | `server/Lib/Events.luau`, com os sinais de fatos já confirmados (lista abaixo). `TeamService.Changed` faz o `CombatService` reenviar o `BattleState`. |
| Strategy §9 | `SkillService`: cada efeito (Damage, Heal, Shield) é uma estratégia. `Config.Skills[x].Kind` (Projectile, Area, Dash, Heal, Shield) escolhe o efeito visual de fallback no `WorldFxController`. |
| Command §11 | `client/Lib/Commands.luau`: attack, castSkill, castSpell, switchCreature, feed, feedAttempt, cancelCapture, equip, unequip, sell, buyFood, setSetting, portalCovered, requestState e devReset. **Nenhum controller chama `FireServer` direto.** |
| Factory §12 | `server/Lib/CreatureFactory.luau` (modelo de criatura selvagem) |
| Servidor autoritativo §15 | `server/Lib/Remote.luau` (token bucket por remote) e `server/Lib/Guard.luau` (validadores) |
| `--!strict` §17 | Todos os arquivos `.luau` |
| Ciclo de vida §18 | `shared/Util/Trove.luau`. Cada luta tem uma Trove (projéteis da magia) e cada estado da FSM tem a sua (os atrasos da provocação são cancelados ao sair). |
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

- **TeamService:** `hp`, `damage`, `heal`, `firstAlive`, `active`, `setActive`, `fighter`, `setInBattle`, `snapshot`, `refresh`, `ensureStarter` e o sinal `Changed`.
  - `CombatService.ensureStarter` e `CombatService.refresh` continuam existindo, só repassando a chamada (o `DevService` usa).
- **SkillService:**
  - `skillFor(species, slot)`
  - `cast(ctx, skill)` devolve `{Damage, Crit, Healed, Shield}`. O `ctx` traz `HitWild` e `GrantShield`, que vêm do `CombatService`.
- **SpawnService:**
  - Reserva e estado: `reserve`, `release`, `markCaptured`.
  - Vida e prompts: `setHp`, `setStunned`.
  - Movimento: `moveTo`, `groundAt`.
  - Sinais `BattleRequested`, `TameRequested` e `DefeatRequested`, disparados pelos prompts.
- **CaptureService:** `choose(player, spawnId)` (o `CombatService` chama ao Domar) e `isCapturing(player)`.
- **EconomyService:** `addGold`, `trySpend`, `grantFood`, `takeFood`, `foodCount`.

## Cliente

- **Controllers:** um por responsabilidade (Battle, Capture, Taunt, Inventory, Shop, Hud, Portal, WorldFx e outros).
- **Libs:** `Commands` (intenções), `Audio`, `Juice` (feedback), `CombatFeedback`, `CompanionMotion` e `CreaturePose` (animação dos ossos do GLB).
- **UI:** `Build`, `Panel`, `Theme`, `CombatDeck`, `SkillGlyph`.
- **Dívida conhecida:** o `WorldFxController` tem cerca de 1.700 linhas (efeitos de mundo, luta, poderes e captura). Dividir por assunto quando ele for mexido de novo; não vale reescrever só por tamanho (ARCHITECTURE.md).

## Como testar depois de mexer

1. Rojo conectado e Play no Studio. Conferir no Output:
   - `[SelfTest] 6/6 ok`;
   - nenhum erro vermelho.
2. Testar o loop completo:
   - provocar (G) → luta → poderes (1 e 2) → magia;
   - atordoar → Domar → comida → minigame → sucesso;
   - atordoar → Derrotar → Gold;
   - trocar o líder; desequipar e equipar.
