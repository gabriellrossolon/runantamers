# Prompt para o GPT: A5, rework e padronização das animações, VFX e SFX dos Runans

> Substitui `PROMPT_GPT_VISUAL_A1_A2.md` e `PROMPT_GPT_VISUAL_A3.md`: tudo o que eles pediam está aqui.
> Copie tudo abaixo da linha.

---

Jogo Roblox **Runan Tamers**. O código fica em `src/`, sincronizado pelo Rojo. A mecânica está pronta e
testada. **Sua tarefa é só arte de jogo: animação, VFX, SFX e feedback.** Não mexa em regra, número,
servidor nem save. Vá direto ao ponto: o mapa abaixo diz onde está cada coisa, então não precisa
explorar o repositório inteiro.

## Regras (CLAUDE.md)
- Ao dar Play, tudo tem que estar lapidado, nada com cara de placeholder.
- Juice obrigatório, mas **sem poluição**: o jogador entende a luta em 1 s, no celular.
- Feedback só no cliente.
- Textos em PT-BR + EN em `src/shared/Locale/Strings.luau`.
- `--!strict`, comentários em PT-BR. Mantenha o CRLF/LF que cada arquivo já usa.
- **Não gere arte de UI (imagens).** Se precisar, escreva a prompt no formato de `docs/UI_ARTE.md` e
  entregue ao dono.
- **Sons:** só os nomes de `src/shared/Config/Sfx.luau`. Se faltar algum, liste no fim e não invente asset id.
- Reaproveite antes de criar. Criar coisa nova só quando o que existe não serve ou o ganho é grande.

## Como os Runans animam (não quebrar)
- Não há AnimationTracks. A animação é **procedural**, em `src/client/Lib/CreaturePose.luau`.
  - `Pose.sample(state, t, attack, brace, phase)`.
  - Tabela `gait` por forma (`Espécie`, `Espécie_Jovem`, `Espécie_Adulto`).
  - Flags `Flyer`/`Fx` e ossos por modelo.
- Quem chama é `src/client/Controllers/WorldFxController.luau`:
  - laço dos seguidores ("Ciclo do golpe": lunge/crouch, ramo `kind == "Shot"`, `f.Cast`, `f.Leap`);
  - handlers de fx: `SkillCast`, `SkillUsed`, `BattleHit`, `TeamBuff`, `Inspired`, `ThornsHit`,
    `AwakenReady`, `Defeated`;
  - `playSkill`.
- **Sincronia:** o servidor publica no selvagem `StrikeEpoch`/`StrikeEpochPeriod`/`StrikeEpochKind`
  (no boneco de treino: `DummyStrike*` no jogador).
  - O contato do básico acontece em `época + n × período`, que é o instante do dano.
  - Poder: o dano cai em `SkillUsed` (um por acerto; `Index`/`Hits`), depois do `Windup` do `SkillCast`.
  - Toda animação e todo impacto têm que cair nesses instantes.
- **Posição em campo:** `src/client/Lib/FighterBrain.luau` (Engage/Kite/Reposition). Pode ganhar
  ganchos visuais, mas não mude distâncias nem lógica.
- **Poderes são compartilhados** (`docs/PODERES.md` §4). O visual lê os **dados** do poder (`Kind`,
  `VfxAs`, `Drain`, `Ramp`, `Root`, `Mark`, `Poison`, `Spread`, `Thorns`, `Heal`…), nunca o id.
  - A cara vem da espécie: cor e `Config.CombatStyles.BySpecies[sp].Shot`.
  - Mantenha assim: **nada de `if Skill == "..."`**.

## Mapa dos arquivos visuais
| O quê | Onde |
|---|---|
| Pose/anatomia | `Lib/CreaturePose.luau`, `Lib/CreatureVisual.luau`, `Lib/CompanionMotion.luau`, `Lib/FormFx.luau` |
| Tiro do básico e dos poderes de tiro | `Lib/ShotFx.luau` (um tipo por espécie: Rock, Thorn, Spore, Seed, Note, Wind, Water, Shadow, Fire, Moon, Silk) |
| Poderes por entrega | `Lib/PowerFx.luau` (`LAUNCH` e `contact` por `Kind`), mais o fallback em `playSkill` (`SKILL_VFX`/`KIND_VFX`) |
| Entradas (troca de Runan) | `Lib/EntranceFx.luau`, `Lib/SlamFx.luau`, `UI/SwapBanner.luau` |
| Efeitos de equipe/status | `Lib/TeamBuffFx.luau`, `PowerFx.worldFx`, `UI/EnemyPlate.luau` |
| Dano, crítico, elemento | `damageText` e `BattleHit` em `WorldFxController`, `Lib/CombatFeedback.luau`, `Lib/ElementFx.luau`, `Lib/ReactionFx.luau` |
| Derrota | `Lib/DefeatFx.luau` e handler `Defeated` |
| Despertar | handler `AwakenReady` e bloco `Slot == Config.Skills.AwakeningSlot` em `playSkill`; HUD em `Controllers/BattleController.luau` (`tickAwaken`, `EnergyRing`) |
| Base de juice | `Lib/Juice.luau`, `Lib/CombatParticles.luau`, `Lib/Audio.luau` |

Referências de regra: `docs/CLASSES.md`, `docs/ESTILOS.md`, `docs/PODERES.md`, `docs/DESPERTAR.md`.

## O que entregar, por prioridade
1. **Biblioteca reutilizável** (primeiro, porque o resto usa):
   - **Anatomia:** perfis de pose em `CreaturePose` para quadrúpede, bípede, flutuante, voador e
     redondo, cada um com idle, andar/correr, bote, disparo, lançar poder, levar dano e derrota. Cada
     forma da tabela `gait` aponta para um perfil e só ajusta números.
   - **VFX/SFX:** kits por elemento (cor, partícula, som) × entrega × intensidade (leve, médio, pesado).
     Exemplos: Q = leve, F = pesado, Despertar = épico.
2. **Golpe básico** por estilo (`docs/ESTILOS.md` §2):
   - bote corpo a corpo com peso pelo ritmo (lento = antecipação e impacto pesado; rápido = seco);
   - pose de disparo e tiro com cara própria por tipo;
   - passo de lado no Reposition, sem deslizar.
3. **Os 27 poderes do repertório e as 13 entradas:**
   - preparação, execução e impacto no instante do dano;
   - projéteis e áreas legíveis;
   - peso proporcional (Q < R < F).
4. **Despertar** (`docs/DESPERTAR.md`):
   - medidor que enche com fagulhas;
   - aura rúnica no Runan enquanto está pronto (some ao usar, trocar ou desmaiar);
   - ativação curta e épica (faixa com o nome, só para o dono);
   - um VFX próprio para cada um dos 13 Despertares.
5. **Feedbacks da luta:**
   - levar dano (reação na pose);
   - crítico;
   - vantagem e desvantagem elemental;
   - cura, escudo e status (hierarquia de cor: `Config.Classes.Effects[*].Color`);
   - troca de Runan;
   - derrota.
   - Outros jogadores veem uma versão mais leve (`payload.UserId ~= localPlayer.UserId`).

## Teste (cada espécie em cada fase)
- 13 espécies × 3 fases: Bark, Bloomback, Runebark, Grumble, Shroom, Loom, Mossy, Chime, Sylvar, Dewy,
  Void, Wick, Eclipse.
- Veja em cada forma:
  - deformação/rig;
  - membros fora do lugar;
  - nada enterrado nem flutuando errado;
  - fluidez das transições;
  - sincronia;
  - legibilidade.
- **Galeria dos Runans:** portal na praça, só no Studio (`Controllers/DevGalleryController.luau`).
  Mostra todas as fases lado a lado.
- **Boneco de treino na Hub:** lance a magia nele para começar a luta.
  - Q/R/F nos poderes, T no Despertar, 1/2/3 para trocar.
  - O medidor de DPS mostra cada fonte.
- Output limpo: `[SelfTest] 16/16 ok`. O aviso do asset `203785492` já existe.
- **Desempenho:** até 3 lutas perto, 60 FPS. Nada criado por frame; limpe com Trove/Debris; use os
  pools de `Juice`.

## Entrega (curta)
- O que mudou, por arquivo.
- Prints na altura do jogador: um básico de cada estilo, um poder de cada entrega, um Despertar.
- Sons e arte que faltam para o dono.
- Checklist da §31 de `docs/ARCHITECTURE.md`.
- Atualizar `docs/TODO.md` (A5: aguardando teste do dono).
