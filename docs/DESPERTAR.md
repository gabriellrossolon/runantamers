# Despertar Rúnico (A3)

> Pedido do dono em 22/12/2026 (Prioridade Crítica, depois da A1/A2 e antes do rework das animações).
> Números PROVISÓRIOS em `Config.Combat.Awakening` e `Config.Skills` (tabela `Awakenings`).

## 1. Regra
- Cada Runan do time tem a sua **Energia Rúnica** (0–100).
- **Só o Runan em campo carrega.** O banco não carrega.
- Com 100%, o jogador usa o **Despertar** quando quiser. Tecla **T** e, no controle, **↓ do D-pad**.
  Na luta, o ↓ do controle é só do Despertar; fora dela continua montando.
- Usar zera a energia. Não há recarga: o custo é a energia.
- **Trocar de Runan guarda a energia** de quem saiu.
- **Desmaiou: perde a energia.** Fim da luta ou fuga: todos zeram (a energia vive só na luta).
- Atordoado não usa (o botão fica bloqueado, como os outros poderes).
- Efeitos de equipe do Despertar (Fortificar, Acelerar etc.) continuam depois da troca, como os da A1.

## 2. Como carrega (`Config.Combat.Awakening`)
| Fonte | Ganho | Observação |
|---|---|---|
| Golpe básico que acerta | 2,5 × ritmo | O ritmo vem de `Config.CombatStyles`: lento 1,3, rápido 0,75. Assim a energia por segundo é igual em todo estilo. |
| Poder 1/2/3 que acerta (ou cura/escudo/efeito de equipe) | 7 | Uma vez por uso, mesmo em poderes de vários acertos. Por isso multi-hit e DoT não carregam mais. |
| Dano recebido | 0,5 por 1% da vida máxima | Teto de 15 por golpe, para o tanque carregar sem estourar com um golpe só. |

Medido no boneco usando poderes: ~20 s de luta até encher.

## 3. Um Despertar por espécie (versão turbinada da classe)
| Classe | Espécie | Despertar | O que faz (valores provisórios) |
|---|---|---|---|
| Guardião | Bark | Muralha de Raízes | Escudo 8 s, cura 15%, Fortificar 10 s, Provocar 10 s |
| Guardião | Bloomback | Fortaleza Florida | Escudo 6 s, cura 20%, Espinhos 12 s |
| Guardião | Runebark | Coração Ancestral | Escudo 8 s, cura 15%, Fortificar 10 s, Provocar 8 s |
| Controlador | Grumble | Terremoto | Área, 3 acertos, Atordoar 1,5 s, Lentidão 6 s |
| Controlador | Shroom | Nuvem Pestilenta | Zona, 6 acertos, Veneno, Enfraquecer 8 s |
| Controlador | Loom | Casulo de Seda | Maldição, Enraizar 4 s, Enfraquecer 8 s |
| Suporte | Mossy | Bosque Sagrado | Cura do time no tempo (7 × 5%), Fortalecer 10 s |
| Suporte | Chime | Grande Concerto | Zona, 4 acertos, Inspirar, Acelerar e Fortalecer 10 s |
| Duelista | Sylvar | Dança do Vento | 8 investidas que crescem (+60%), Acelerar 10 s |
| Duelista | Dewy | Maré Veloz | 6 jatos rápidos, Acelerar 8 s |
| Assaltante | Void | Colapso do Vazio | Erupção, 4 acertos, Vulnerável 8 s, roubo de vida 50% |
| Assaltante | Wick | Supernova | Explosão única de dano alto |
| Assaltante | Eclipse | Queda Lunar | Chuva de 6 acertos, Marca 6 s |

**Equilíbrio:** o dano total de cada Despertar fica na mesma faixa. Quem tem vários acertos, DoT ou área
tem dano por acerto menor. Os de suporte e guardião trocam dano por efeito de equipe.

## 4. Onde está no código
- Regras: `src/shared/Config/Combat.luau` (`Awakening`) e `src/shared/Config/Skills.luau` (`Awakenings`,
  `AwakeningBySpecies`, `awakeningFor`, `AwakeningSlot = 4`).
- Servidor: `src/server/Services/CombatService.luau` (`charge`, `Energy` na luta, slot 4 em `useSkill`;
  avisa com o fx `AwakenReady`).
- Validação: `src/server/Lib/ConfigCheck.luau` (toda espécie tem Despertar no slot 4, sem recarga).
- HUD:
  - botão `Skill4` em `src/client/UI/CombatDeck.luau` (em cima dos poderes);
  - medidor e anel dourado no retrato de cada carta em `src/client/Controllers/BattleController.luau`
    (`tickAwaken`, `EnergyRing`).
- Mundo: `src/client/Controllers/WorldFxController.luau`, handler `AwakenReady` e o bloco do Slot 4 em
  `playSkill`. O VFX do golpe usa o do tipo (`Kind`/`VfxAs`). A versão lapidada é do GPT
  (`docs/PROMPT_GPT_VISUAL_A3.md`).
