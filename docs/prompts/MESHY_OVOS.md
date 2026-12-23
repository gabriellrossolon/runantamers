# Prompts Meshy: ovos (Rework dos Ovos, 22/12/2026)

Modelos 3D dos ovos para o Meshy (Text to 3D). Estilo do jogo: fantasia medieval colorida, low poly facetado, chibi.

## Como gerar
- Cole o **prompt** do ovo; use o **negativo** comum em todos.
- Simetria ligada; alvo ~5k triângulos (eu reduzo depois no `meshy_bake`).
- Gere 2-4 opções de cada e mande as que gostar (o .glb). Nome do arquivo: `egg_<id>.glb` (ex.: `egg_igneous.glb`).
- Ovo **inteiro e fechado**: as rachaduras, a luz e a explosão da eclosão são feitas no jogo.
- Sem suporte, ninho, pedestal ou chão: o ovo fica sozinho (a incubadora e o ninho são modelos separados).

## Negativo (todos)
```
base, stand, pedestal, nest, ground, cracks, broken shell, hole, opening, creature, character, text, letters, realistic, photorealistic, smooth high poly, noisy texture, dirt, grunge
```

## 1. Ovo do Domador (tutorial) — `egg_starter`
```
A single stylized low poly fantasy egg, faceted chunky polygons, standing upright with a slightly flat bottom. Warm cream ivory shell with soft turquoise and gold rune stripes wrapping around the middle, small glowing cyan rune symbol on the front. Cute, friendly, hand-painted flat colors, clean simple shapes, cozy colorful medieval fantasy game asset, chibi style.
```

## 2. Ovo da Floresta (universal, Comum) — `egg_forest`
```
A single stylized low poly fantasy egg, faceted chunky polygons, standing upright with a slightly flat bottom. Pale green shell with darker green speckles like a bird egg, a few small moss patches and two tiny leaves on top. Simple, humble, hand-painted flat colors, clean shapes, cozy colorful medieval fantasy game asset, chibi style.
```

## 3. Ovo Rúnico (universal, Raro) — `egg_runic`
```
A single stylized low poly fantasy egg, faceted chunky polygons, standing upright with a slightly flat bottom. Deep blue shell carved with glowing cyan runes in rings around it, thin polished gold bands at top and bottom, small faceted cyan crystal set on the front. Magical, valuable, hand-painted flat colors, clean shapes, colorful medieval fantasy game asset, chibi style.
```

## 4. Ovo Ancestral (universal, Épico) — `egg_ancient`
```
A single stylized low poly fantasy egg, faceted chunky polygons, standing upright with a slightly flat bottom. Royal purple shell with ornate gold filigree cage wrapping it, glowing magenta and gold rune lines, three small faceted gemstones set in the gold, tiny gold crown-like spikes on top. Ancient, majestic, precious, hand-painted flat colors, colorful medieval fantasy game asset, chibi style.
```

## 5. Ovo Silvestre (elemental) — `egg_sylvan`
```
A single stylized low poly fantasy egg, faceted chunky polygons, standing upright with a slightly flat bottom. Fresh leaf green shell wrapped by a curling vine with small leaves, a little pink flower bud on top, faint glowing green leaf rune on the front. Nature magic, lively, hand-painted flat colors, colorful medieval fantasy game asset, chibi style.
```

## 6. Ovo Ígneo (elemental) — `egg_igneous`
```
A single stylized low poly fantasy egg, faceted chunky polygons, standing upright with a slightly flat bottom. Dark charcoal rock shell with glowing orange lava veins cracking in a pattern of lines (not broken), small flame-shaped ridges on top, warm orange-yellow glow. Fire magic, hot, hand-painted flat colors, colorful medieval fantasy game asset, chibi style.
```

## 7. Ovo Abissal (elemental) — `egg_abyssal`
```
A single stylized low poly fantasy egg, faceted chunky polygons, standing upright with a slightly flat bottom. Teal and deep ocean blue shell with wave patterns, small seashell and coral bumps on the side, pearly highlights, faint glowing aqua water rune on the front. Water magic, calm, hand-painted flat colors, colorful medieval fantasy game asset, chibi style.
```

## 8. Ovo Titânico (elemental) — `egg_titanic`
```
A single stylized low poly fantasy egg, faceted chunky polygons, standing upright with a slightly flat bottom. Heavy brown and grey stone shell made of chunky faceted rock plates, a few amber crystals poking out, carved earth rune on the front. Strong, sturdy earth magic, hand-painted flat colors, colorful medieval fantasy game asset, chibi style.
```

## 9. Ovo Arcano (elemental) — `egg_arcane`
```
A single stylized low poly fantasy egg, faceted chunky polygons, standing upright with a slightly flat bottom. Violet shell with floating-look cyan arcane circles and geometric rune lines, small faceted amethyst crystals on top, magical sparkle highlights. Arcane magic, mysterious, hand-painted flat colors, colorful medieval fantasy game asset, chibi style.
```

## 10. Ovo Astral (elemental) — `egg_astral`
```
A single stylized low poly fantasy egg, faceted chunky polygons, standing upright with a slightly flat bottom. Midnight navy shell covered in tiny gold stars and constellation lines, a golden crescent moon emblem on the front, soft pale gold glow, thin gold band around the middle. Celestial magic, dreamy, rare, hand-painted flat colors, colorful medieval fantasy game asset, chibi style.
```

## 11. Incubadora Rúnica — `incubator`
Fica no Jardim dos Ovos, várias lado a lado. O ovo entra pelo código no berço do meio, então o berço tem que vir **vazio e aberto**, à vista de todos os lados. Vidro, luz do ovo, contador e o estado "trancada" também são feitos no jogo. Escala: mais ou menos da altura do jogador; o berço fica na altura do peito.

```
A stylized low poly fantasy incubator machine, faceted chunky polygons, single standalone prop. Round carved stone base with three short steps, a sturdy pedestal rising to chest height holding an EMPTY open cradle bowl lined with soft moss, the bowl clearly empty and visible from all sides. Four curved gold and bronze arms rise from the base and arc over the empty cradle like an open cage, meeting at the top in a ring with a faceted cyan crystal. Glowing cyan runes carved around the base and pedestal. Warm cozy magical, hand-painted flat colors, cream stone, gold, teal and cyan, colorful medieval fantasy game asset, chibi style.
```
Negativo:
```
egg, creature, glass dome, closed lid, filled bowl, ground, floor, grass, wall, building, text, letters, realistic, photorealistic, smooth high poly, noisy texture, grunge
```

## 12. Ninho da Floresta — `nest`
Fica escondido no chão da Floresta, num ponto sorteado. O ovo entra pelo código no meio, então o ninho tem que vir **vazio**. Escala: um pouco mais largo que um ovo, baixo (tipo um ninho grande no chão). A cor/brilho por zona é feita no jogo.

```
A stylized low poly fantasy ground nest, faceted chunky polygons, single standalone prop. Wide shallow round nest woven from twigs and small branches, with soft moss lining, a few fallen leaves, two small mushrooms and a tiny glowing cyan crystal on the rim. The center hollow is EMPTY. Low and flat, sits on the ground. Cozy forest, hand-painted flat colors, browns, greens and a touch of cyan, colorful medieval fantasy game asset, chibi style.
```
Negativo:
```
egg, eggs, bird, creature, tree, ground plane, floor, grass field, text, letters, realistic, photorealistic, smooth high poly, noisy texture, grunge
```

Nome dos arquivos: `incubator.glb` e `nest.glb`. Mesmo esquema: 2-4 opções, mande as que gostar.
