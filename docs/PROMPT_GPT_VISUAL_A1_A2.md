# Prompt para o GPT: lapidar o visual da A1 (Classes) e da A2 (Estilos de combate)

> Copie tudo abaixo da linha e cole no GPT (agente com acesso ao repositório).

---

Você vai trabalhar no jogo Roblox **Runan Tamers** (repositório local, código em `src/`, sincronizado
com o Studio pelo Rojo via `default.project.json`). A parte de regras e lógica de duas tarefas já está
pronta e testada. **Sua tarefa é só a parte visual: animações e VFX (e o som que acompanha cada um).**
Não mexa em regra, número, servidor nem save.

## Antes de começar, leia
1. `CLAUDE.md`: regras do dono. As mais importantes:
   - ao dar Play, tudo já está lapidado, nada com cara de placeholder;
   - **juice obrigatório:** partículas, tweens com easing, pops, flash/shake quando couber;
   - feedback é só no cliente;
   - textos em PT-BR + EN via `src/shared/Locale`;
   - nada enterrado nem flutuando.
2. `docs/ARCHITECTURE.md`: padrões obrigatórios. No fim, entregue o checklist da §31 preenchido.
3. `docs/CLASSES.md` (A1) e `docs/ESTILOS.md` (A2): o que cada classe, efeito e estilo é.
   O `docs/ESTILOS.md` §4 diz que golpe cada Runan precisa mostrar.
4. Os módulos listados abaixo, antes de alterar.

## Como o jogo anima hoje (importante)
- Os Runans são modelos com ossos (GLB). **Não há AnimationTracks para eles.** A animação é procedural,
  em `src/client/Lib/CreaturePose.luau`:
  - `Pose.sample(state, t, attack, brace, phase)` recebe `attack` (0..1, o bote) e `brace` (0..1, o
    agachar) e devolve hop/tilt/roll/turn;
  - o passo de cada forma está na tabela `gait` (chave = espécie ou `Espécie_Jovem`/`Espécie_Adulto`);
  - existem flags por forma (`Flyer`, `Fx`).
- Quem chama a pose na luta é `src/client/Controllers/WorldFxController.luau`, no laço dos seguidores
  (procure "Ciclo do golpe"). Ali estão:
  - `lunge`/`crouch` do bote;
  - o ramo `kind == "Shot"` (tiro);
  - a recuada da carga de poder (`f.Cast`);
  - as entradas (`f.Leap`).
- **Sincronia (não quebrar):** o servidor publica no selvagem `StrikeEpoch`, `StrikeEpochPeriod` e
  `StrikeEpochKind`; no boneco de treino vão no jogador, como `DummyStrike*`. O **contato do bote**
  acontece em `época + n × período`, que é o instante do dano (`BattleHit`). Qualquer animação nova de
  golpe tem que bater o contato nesse instante. O tiro sai antes e chega nele.
- `BattleHit` traz `Kind = "Melee" | "Shot"`.
- A posição em campo vem de `src/client/Lib/FighterBrain.luau`, uma FSM com estados Engage, Kite e
  Reposition. Pode ganhar ganchos visuais (Enter/Exit), mas **não mude a lógica nem as distâncias**:
  o servidor mira o golpe avisado com a mesma conta.

## Parte 1: A1, Classes e efeitos de equipe (lapidar o visual)
O que já existe e pode ser refeito ou melhorado:
- **Efeitos no corpo do Runan em campo:** `src/client/Lib/TeamBuffFx.luau`.
  - Fortificar: destaque dourado + hexágonos (também no Domador).
  - Fortalecer: fumaça, faíscas e luz.
  - Acelerar: vento.
  - Espinhos: lascas.
  - Inspirar: brilhos.
- **Ao ganhar o efeito:** handlers `"TeamBuff"`, `"Inspired"` e `"ThornsHit"` em
  `WorldFxController.luau`. Hoje são texto no mundo + burst + som.
- **No selvagem:** `src/client/Lib/PowerFx.luau`, `worldFx`.
  - Atordoar: 3 estrelas girando.
  - Provocar: destaque azul pulsando.
  - Enfraquecer: fumaça caindo.
  - Também em `PowerFx`: os textos `fx.pop.*` em `used()`.
- **HUD:**
  - faixa de efeitos do time em `src/client/Controllers/BattleController.luau` (`tickBuffs`);
  - selos na placa do selvagem em `src/client/UI/EnemyPlate.luau`;
  - brasões em `src/client/UI/ClassBadge.luau`.

O que o dono quer:
- Cada efeito com **identidade própria e legível em 1 segundo, de longe, no celular**. Dois efeitos
  ao mesmo tempo não podem virar uma sopa: hierarquia, cores de `Config.Classes.Effects[*].Color`.
- **Momento de ganhar o efeito com impacto:** onda no chão, ícone que sobe do Runan, som.
- **Atordoar:** o selvagem cambaleia (pose), não só as estrelas.
- **Provocar:** o selvagem vira e encara o Runan com um "grito" visual.
- **Espinhos:** o revide aparece saindo do Runan até o selvagem.
- **Inspirar:** a troca de Runan brilha (a faixa "VAI, NOME!" fica em `src/client/UI/SwapBanner.luau`)
  e as recargas encurtando aparecem na HUD.
- **Ícones/arte de UI:** não gere imagens. Se precisar de arte nova, escreva a prompt no formato de
  `docs/UI_ARTE.md` e entregue ao dono.

## Parte 2: A2, Estilos de combate (animações e VFX do ataque básico)
Leia a tabela de `docs/ESTILOS.md` §2 (espécie × fase × golpe × tiro). Hoje:
- **O bote** é o mesmo para todos: agacha, avança, contato, volta, com variação só pela pose.
- **O tiro** é `src/client/Lib/ShotFx.luau`: uma peça com rastro, cor e arco por tipo (`Rock`, `Thorn`,
  `Spore`, `Seed`, `Note`, `Wind`, `Water`, `Shadow`, `Fire`, `Moon`, `Silk`).
- **O reposicionamento** (à distância) e **a recuada para o tiro** (híbrido) só deslizam o Runan.

O que fazer:
1. **Golpe de cada linha da tabela** (cada espécie e cada fase que tem modelo), procedural em
   `CreaturePose`. Exemplos:
   - cabeçada pesada do Bark;
   - soco de gorila do Grumble Adulto;
   - chute de pernas longas do Shroom Jovem e Adulto;
   - chifrada do Sylvar;
   - rasante do Void Adulto.

   O contato tem que cair no instante do dano (ver "Sincronia"). Ritmo lento (Bark, Bloomback,
   Grumble) = golpe com mais peso e antecipação. Ritmo rápido (Sylvar, Dewy, Void) = golpe seco e curto.
   O ritmo está em `Config.CombatStyles.BySpecies[*].Rhythm`.
2. **Disparo do tiro:** pose de disparo por espécie (cuspe, arremesso, nota, jato), com sopro na boca e
   tranco. Cada tipo de tiro com visual próprio:
   - pedra que gira e solta poeira;
   - esporo que solta nuvem;
   - nota musical com pulso;
   - jato d'água com respingo;
   - brasa com fagulhas;
   - seda como fio que estica;
   - raio lunar;
   - sombra.

   Cada um com impacto próprio no alvo (o impacto genérico continua no handler `"BattleHit"`).
3. **Movimento:** passo de lado no Reposition, passo para trás ao recuar para o tiro, avanço ao voltar
   para o bote. Com poeira, sem deslizar.
4. **Peso do golpe:** hit-stop e shake proporcionais ao ritmo e só para o dono da luta
   (`ownerPlayer == localPlayer`).

## Restrições
- **Só cliente.** Não altere `src/server`, `Config/CombatStyles` (estilos, ritmos, distâncias),
  `Config/Classes` (números) nem o save.
- **Desempenho:** até 3 jogadores lutando perto. Reaproveite peças e partículas (Juice/Particles já
  existentes em `src/client/Lib`), limpe tudo (Trove/Debris) e evite criar instâncias por frame.
- **Sons:** use os nomes de `src/shared/Config/Sfx.luau`. Se faltar um som, liste o que precisa e
  pergunte ao dono, não invente asset id.
- **Arquivos:** alguns usam CRLF, outros LF. Mantenha o que já está.
- `--!strict` em todo módulo, comentários em PT-BR, nomes de API em inglês.

## Como testar e entregar
- Play no Studio: o Output deve mostrar `[SelfTest] 16/16 ok` e nenhum erro novo. O aviso do asset
  `203785492` já existe e é conhecido.
- Boneco de treino na Hub (cerca de areia):
  - lance a magia nele para começar a luta;
  - teste cada estilo trocando de Runan (1/2/3).
- Galeria dos Runans (portal na praça, só no Studio): mostra todas as fases lado a lado com o ciclo de
  golpe. Use para conferir cada forma.
- Entregue:
  - lista do que mudou por arquivo;
  - prints na altura do jogador;
  - o que depende do dono (sons, arte);
  - o checklist da §31 do `docs/ARCHITECTURE.md`;
  - atualize `docs/TODO.md` (A1/A2: visual lapidado, aguardando teste do dono).
