# Elementos

Decidido pelo dono em 19/12/2026. Fase 1 feita; números PROVISÓRIOS em `src/shared/Config/Elements.luau`.

## Ciclo

Cada elemento é forte contra o próximo e fraco contra o anterior:

**Abissal → Ígneo → Silvestre → Titânico → Arcano → Vazio → Astral → (volta para Abissal)**

| Elemento | Vence | Perde para | Raro |
|---|---|---|---|
| Abissal (Abyssal) | Ígneo | Astral | |
| Ígneo (Igneous) | Silvestre | Abissal | |
| Silvestre (Sylvan) | Titânico | Ígneo | |
| Titânico (Titanic) | Arcano | Silvestre | |
| Arcano (Arcane) | Vazio (o selo arcano prende o vazio) | Titânico | ✦ |
| Vazio (Void) | Astral (o buraco negro engole as estrelas) | Arcano | ✦ |
| Astral (Astral) | Abissal | Vazio | ✦ |

Arcano, Vazio e Astral são raros: só aparecem em criaturas Épicas ou acima (o SelfTest confere).

## Multiplicadores (PROVISÓRIO)

- Forte: ×1,5
- Neutro: ×1
- Fraco: ×0,67

Valem para todo dano da luta, nos dois sentidos:
- poderes e golpe básico do time contra o selvagem;
- contra-ataque e golpe avisado do selvagem contra o time;
- tique de veneno (usa a relação de quem aplicou).

## Espécies

| Espécie | Elemento |
|---|---|
| Mossy, Shroom, Bark, Sylvar, Runebark, Prickle | Silvestre |
| Grumble, Sandbit | Titânico |
| Djinn, Ember, Magmo, Ignis | Ígneo |
| Phantom | Abissal |
| Quartz, Oculus | Arcano |
| Void | Vazio |
| Scarab | Astral |

O elemento vem da espécie (`Config/Species`), ou da variante (campo `Element` do registro, `Formulas.elementOf`).

## Variantes elementais

Decidido pelo dono em 19/12/2026: substituem as mutações. A mesma espécie em outro elemento, só onde faz sentido. Chances e multiplicadores são PROVISÓRIOS (`Config/Variants.luau`).

| Espécie | Variante | Ideia | Raridade | Chance |
|---|---|---|---|---|
| Mossy | Abissal | musgo de pântano, azul | Rara | 5,5% |
| Mossy | Ígneo | musgo em brasa | Rara | 4% |
| Shroom | Abissal | cogumelo bioluminescente | Rara | 4,5% |
| Shroom | Arcano | cogumelo encantado, roxo | Épica | 1,5% |
| Bark | Ígneo | madeira carbonizada, folhas em chama | Épica | 3% |
| Bark | Titânico | tronco petrificado | Épica | 3% |
| Grumble | Ígneo | golem de magma | Lendária | 2% |
| Grumble | Silvestre | golem tomado pelo musgo | Épica | 3% |
| Sylvar | Astral | espírito dourado das estrelas | Lendária | 2% |
| Sylvar | Vazio | espírito corrompido, roxo | Secreta | 0,6% |

- O Runebark não tem variante: é o miniboss único.
- A raridade da variante vale para a placa, a domesticação e o Gold. O golpe do selvagem usa a raridade da espécie.
- Força, Gold e venda: Rara ×2, Épica ×3, Lendária ×5, Secreta ×8.
- Mesmas habilidades da espécie (GDD §10; habilidades exclusivas são pós-MVP no `MVP.md`). Os poderes da variante saem com a cor do elemento e um floreio próprio ao conjurar e ao acertar (`VariantFx.cast`/`impact`): brasas, respingo e bolhas, folhas, pedras, círculo de runas, implosão do Vazio, estrelas.
- Visual:
  - skin recolorida (textura nova, olhos e bochechas preservados), gerada por `tools/variant_skins.py` e enviada ao Roblox;
  - a segunda etapa local, `tools/bake_variants.ps1`, projeta o atlas `assets/creatures/variants/_materials.png` na geometria dos GLBs, grava as dez texturas em `baked/` e renderiza `_lineup.png`. Os mapas ativos no Roblox são os IDs de `src/shared/VariantSkins`;
  - as texturas identificam o elemento. Em repouso, usar só detalhes ocasionais coerentes com a criatura, como uma bolha do Mossy Abissal. Bark Titânico fica sem partículas. A constelação do Sylvar Astral aparece só ao conjurar;
  - contorno discreto e luz fraca apenas nas variantes ígneas, no Shroom Abissal e no Sylvar Astral;
  - nome na cor do elemento com brilho correndo, "Variante • Raridade" na placa;
  - primeira vez que uma aparece perto: sininhos e o nome subindo;
  - no Estábulo: retrato recolorido, fundo da carta na cor do elemento, borda com brilho correndo e faixa "VARIANTE";
  - nas cartas do time (HUD) e no título dos poderes: retrato recolorido e nome da variante; a seta de vantagem usa o elemento da variante;
  - na revelação de captura: brilho e faíscas atrás do retrato.
- Teste no Studio: `Commands.devGrant({ Creature = { Species = "Mossy", Variant = "Abyssal" } })` dá uma variante (só Studio).
- Save v5: as mutações antigas somem (a criatura fica normal).

## Na tela

- Ícone do elemento no nome do selvagem, na barra do inimigo e no retrato de cada carta do time. Raro tem aro dourado e uma faísca piscando.
- Seta ▲ verde ou ▼ vermelha na carta do time, mostrando vantagem ou desvantagem contra o selvagem da luta.
- Número de dano laranja e maior quando é forte, cinza e menor quando é fraco. Aparece também "Super efetivo!" ou "Pouco efetivo…".
- Etiqueta do elemento nas cartas de Criaturas e na revelação de captura.

## Ícones

- Arte aprovada pelo dono em 19/12/2026, gerada no GPT: emblemas low poly facetados; os raros têm aro dourado com gemas.
- Arquivos em `assets/ui/elements/`:
  - `El_<Elemento>.png`: um por elemento, 256 px;
  - `El_Sheet.png`: a folha usada no jogo, 4x2 células de 256 px, na ordem de `Config.Elements.Icons.Order`;
  - `El_Sheet_original.png`: o original do GPT.
- Folha no Roblox: `rbxassetid://86935243230945`, em `Config.Elements.Icons.Sheet`. Sem ela, `UI/ElementBadge` desenha os ícones por código.
- O 8º emblema (cinza, sem símbolo) é a reserva neutra.

## Próximas fases

1. Cor dos poderes puxando para a cor do elemento. Na Floresta quase tudo é Silvestre, então o efeito ficaria todo verde. Só vale quando houver variedade.
2. Dois elementos por criatura: pós-MVP. O GDD §9 diz "uma única afinidade".
   - Se entrar, a defesa multiplica os dois valores (até ×2,25 ou ×0,45). O ataque usa o elemento de cada poder.
   - Exige rebalancear.
