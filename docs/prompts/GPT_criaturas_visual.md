# Prompt para o GPT: parte visual das criaturas novas (Runan Tamers)

> Os 27 modelos já estão instalados no Studio (`ReplicatedStorage.Assets.RiggedCreatures`). O GPT pode
> trabalhar em paralelo com o Claude, que segue revisando os ossos e montando a galeria de teste.
> Copiar tudo abaixo da linha.

---

Você vai trabalhar no **Runan Tamers**, um jogo de Roblox de domar criaturas ("Runans"). O código fica em `src/` e é sincronizado pelo Rojo. O mapa fica no Studio.

**Antes de tudo, leia:** `CLAUDE.md` (regras do dono), `docs/MVP.md`, `docs/ARCHITECTURE.md` (padrões obrigatórios; use o checklist da seção 31) e `docs/TODO.md` (item 21, Evolução).

## Regras que não podem ser quebradas

- **Ao dar Play, tudo está lapidado.** Nada com cara de placeholder.
- **Efeito visual é só do cliente.** Nunca mexe em servidor, economia, dano ou save.
- **Todo texto passa por `src/shared/Locale`**, em PT-BR e EN.
- **Nada enterrado nem flutuando sem querer.** Meça a base do modelo contra o chão e confira com print na altura do jogador.
- **Performance:** os efeitos têm LOD por distância (o `CreaturePose` já usa 85/170 studs) e não criam instâncias por frame. A criatura pode estar no mundo, na luta, seguindo o jogador ou numa prévia de UI (ViewportFrame), e o efeito precisa funcionar nos quatro casos.
- **Não renomeie** modelos nem ossos, e não mude a lógica de evolução.

## Trabalho em paralelo com o Claude (evite conflito)

Outra IA (Claude) está trabalhando no projeto ao mesmo tempo. **Não edite** estes arquivos, que estão com ela:

- `tools/rig_*.py`, `tools/install_creatures.luau` e `assets/creatures/**`: pesos dos ossos e modelos;
- `src/client/Controllers/DevGalleryController.luau` (novo), a linha dele em `src/client/Main.client.luau` e as chaves `gallery.*` em `Locale/Strings.luau`.

Os modelos em `RiggedCreatures` ainda podem ser reinstalados com ossos corrigidos, mas o nome, os ossos e o formato continuam iguais, então o seu código não muda. Antes de editar um arquivo, releia a versão do disco, porque ela pode ter mudado.

## O que já está pronto (não refazer)

- Os 27 modelos estão em `ReplicatedStorage.Assets.RiggedCreatures`. Cada um é um Model com PrimaryPart `Body` (MeshPart com SurfaceAppearance), pivô na base e frente em -Z, com ossos em `Body.PoseRoot`.
  - **Evoluções:** `Bark_Jovem`, `Bark_Adulto`, `Mossy_Jovem`, `Mossy_Adulto`, `Grumble_Jovem`, `Grumble_Adulto`, `Shroom_Jovem`, `Shroom_Adulto`, `Sylvar_Jovem`, `Void_Jovem`, `Void_Adulto`.
  - **Chefe:** o modelo `Runebark` agora é o **Thorg**, Guardião das Raízes: quadrúpede de raízes com chifres de galho.
  - **Linhas novas:** `Chime`, `Dewy`, `Eclipse`, `Loom` e `Wick`, cada uma com `_Jovem` e `_Adulto`.
- **Ossos.** `Crown` é a cabeça ou o topo (folha, chapéu, coroa, copa). `FootL/R` são as pernas da frente (ou as pernas de um bípede). `RearL/R` são as patas traseiras. `ArmL/R` são os braços; no chefe, as patas dianteiras. `Tail` é a cauda, ou a ponta de baixo nos flutuantes. `SleeveL/R` são as mangas, asas ou lâminas dos flutuantes.
- **Animação procedural:** `src/client/Lib/CreaturePose.luau` (andar, idle, golpe e voo).
  - O clone do modelo tem o atributo `PoseKey`, que é o nome do modelo do estágio (ex.: `Bark_Jovem`).
  - Os ritmos de passo de cada forma estão em `gait`.
  - `flyers` lista quem flutua: Void e Eclipse em todas as formas, e o Loom só no casulo.
- **Atributos de cada criatura no mundo:** `Species`, `Stage` (1 a 3), `Variant`, `Element`, `Rarity`, `Size` e `PoseKey`.
- **Já existem:** a cutscene de evolução (`EvolutionController`), os efeitos de variante (`Lib/VariantFx`) e as partículas de combate e de elemento (`Lib/ElementFx`, `Lib/CombatParticles`). Use as cores de elemento de `Config/Elements`.

## Sua tarefa

### 1. Assinatura visual de cada forma

Crie um efeito ambiente leve, que fica o tempo todo no bicho, preso aos ossos com `Attachment` em `Bone`. Ele deve crescer de Filhote para Jovem e de Jovem para Adulto. Faça um módulo novo no cliente, por exemplo `src/client/Lib/FormFx.luau`, aplicado onde o `VariantFx` já é aplicado, e com uma tabela por `PoseKey`:

- **Wick** (Ígneo): a chama vital no topo e no peito pulsa (luz quente com flicker e brasas subindo). No Adulto, o núcleo do peito brilha forte e os anéis de chama em volta do corpo soltam faíscas.
- **Eclipse** (Astral): a lua no topo tem brilho suave e motes de luz orbitando. No Jovem, o anel crescente reluz. No Adulto, o sol ou halo nas costas gira devagar e alterna entre luz e sombra (sol e lua).
- **Chime** (Arcano): a cavidade de som emite anéis de onda (ripples) em ritmo de batida, mais visíveis quando ele "canta" no idle. Os cristais do topo cintilam.
- **Dewy** (Abissal): gotinhas de orvalho caem da folha, com um brilho molhado. No Jovem e no Adulto, as nadadeiras e os babados respiram com bolhas ocasionais.
- **Loom** (Arcano): fios de seda brilhantes e partículas de tear. O casulo pulsa como se respirasse. No Adulto, o manto deixa um rastro de seda ao andar.
- **Void** (Jovem/Adulto): fumaça estelar escura nas pontas e estrelinhas no halo.
- **Thorg** (chefe): runas e raízes com brilho verde que pulsa mais rápido na fase de fúria. A fase vem de `Config.Runebark.Phase`; o `WorldFxController` já calcula isso.
- **Evoluções da Floresta** (Bark, Mossy, Grumble, Shroom e Sylvar Jovem/Adulto): só toques sutis, como folhas caindo da copa do Bark Adulto e do Mossy Adulto, esporos do Shroom Adulto e pólen brilhante no Sylvar Jovem.

### 2. Afinar as poses

No Play, veja cada forma andando, parada, atacando e se protegendo. Ajuste em `CreaturePose.luau`:

- os números de `gait` (alcance da passada, altura do pé, cadência);
- os ramos especiais, se uma forma nova pedir um idle próprio. Exemplos: o Chime balança a cabeça no ritmo; o Dewy dá pulinhos de sapo; o Loom casulo gira devagar.

O que precisa sumir: pé deslizando, perna atravessando o corpo e flutuante tocando o chão.

**Revisão leve dos ossos.** Ao assistir cada forma, procure:

- peça que mexe junto com outra sem dever (ex.: chifre balançando com a árvore das costas);
- malha esticando ou "derretendo" entre duas partes;
- ponta de garra ou de pé que fica para trás quando o membro mexe.

Não mude os pesos (`tools/rig_auto.py`): anote o bicho, a peça e o movimento para o Claude corrigir.

**Peças rígidas de propósito** (não são bug): o manto do Loom Adulto, a copa nas costas do Mossy Jovem e Adulto, o anel crescente do Eclipse Jovem e o halo/sol das costas do Eclipse Adulto. Ficam presos ao corpo porque o `Tail` abana rápido demais para eles. Se quiser movimento nelas, faça como efeito (brilho, partícula, ondulação de luz), não com osso.

**Galeria de teste (no Studio):** quando o Claude terminar, haverá um portal de teste na cidade que leva a um mundo com todos os bichos andando, parados e atacando em ciclo, cada um com o nome em cima. Use para conferir poses e efeitos.

### 3. A cutscene de evolução trata a forma nova

Confira se a cutscene funciona quando a forma muda de tipo: quadrúpede que vira bípede (Bark) e casulo que vira bicho (Loom). Se o efeito novo do passo 1 aparecer no clarão final, melhor ainda.

## Como entregar

- Prints na altura do jogador de cada forma parada, com o efeito, e de uma luta com uma forma nova.
- A lista do que mudou, por arquivo.
- O que não deu para fazer e por quê.
