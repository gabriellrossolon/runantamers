# UI com imagens — guia de geração (GPT) e montagem

Decisão do dono (19/12/2026): refazer toda a UI com imagens geradas pelo GPT, no estilo dos ícones de
elemento (`assets/ui/elements/El_Sheet.png`). O dono gera; o Claude recorta, limpa, monta as folhas,
sobe para o Roblox (com autorização a cada lote) e troca a UI no código.

## Como gerar (vale para todos os lotes)

1. **Anexe sempre `assets/ui/elements/El_Sheet.png`** como referência de estilo.
2. Cole o **bloco de estilo** abaixo e depois o prompt do lote.
3. Peça **fundo transparente**. Se o GPT não fizer, fundo **branco liso** também serve (o recorte tira).
4. **Sem texto nas imagens.** Os textos ficam no código (PT/EN).
5. Itens **separados com bastante espaço** entre si. Não precisa de grade perfeita: a ferramenta acha cada item sozinha.
6. Tamanho: 1536×1024 (paisagem) ou 1024×1024. Pode gerar um lote em várias imagens.
7. Salve em `assets/ui/raw/<lote>/` com qualquer nome e me avise.

### Bloco de estilo (copiar antes de cada prompt)

```
Game UI asset sheet for a cute creature-taming Roblox game. Match EXACTLY the art style of the
attached reference image (element medallions): chunky low-poly faceted surfaces like cut gems,
thick dark navy outline around every shape, cream/ivory symbols, saturated colors, beveled rims,
a small glossy white highlight on the top-left, soft cartoon shading, clean and readable at small
sizes. NO text, NO letters, NO numbers anywhere. Transparent background. Every item isolated,
centered in its own space, with generous empty space between items. Front view, no perspective.
```

## Lotes (ordem de montagem)

Cada lote é uma etapa: ele entra no jogo inteiro e lapidado antes de partirmos para o próximo.

### Lote 1 — Moldura base (painéis, botões, barras)
Peças em "9-slice": o Roblox estica o meio e mantém os cantos. Por isso o **centro tem que ser liso**
(cor chapada ou degradê suave, sem desenho) e a **borda com a mesma grossura dos quatro lados**.

```
A set of empty UI frames, all with rounded corners, uniform border thickness on all four sides,
plain flat center with no decoration (it will be stretched):
1. A large dark navy panel background with a faceted gold rim (window frame).
2. A header plate, wide and short, deep navy with gold rim.
3. Six chunky rounded rectangle buttons, same shape, colors: green, red, gold, blue, purple, gray.
4. A small rounded pill/tag shape in dark navy with a thin light rim.
5. An empty horizontal progress bar frame (dark inside) and, separately, its fill bar in white
   (white so the game can tint it).
6. A square card frame with rounded corners, dark navy with a faceted rim, for creature cards.
7. A round icon slot (circle frame) with faceted rim, empty dark center.
```

### Lote 2 — Ícones do HUD e do sistema
```
A set of round-ish game icons, same size each:
gold coin with a star, gear (settings), close X button, check mark, plus sign, padlock (closed),
padlock (open), red heart (health), flexing arm (power/strength), up arrow (green), down arrow (red),
star (XP), backpack/stable (barn with a paw), shopping bag, trophy, scroll/book (skill tree),
lightning sigil (magic spell), dodge (swoosh), shield, crown (boss), hourglass (cooldown),
sparkle burst (new item), paw print (team).
```

### Lote 3 — Comidas (12)
Três tipos × quatro qualidades. A qualidade 4 é rara (brilho/aura).
```
Twelve food item icons in 3 rows:
Row 1 (vegetables): carrot, pumpkin, sweet potato, glowing golden star-fruit.
Row 2 (meat): drumstick, raw steak, big bone-in ham, flaming meat with a magical aura.
Row 3 (sweets): honey jar, pie, cake slice, magical candy with a sparkle aura.
```

### Lote 4 — Raridades e selos
```
Six gem badges for rarity tiers (same shape, increasing ornament): gray (common), green (uncommon),
blue (rare), purple (epic), gold with small wings (legendary), crimson-pink with a star crown (secret).
Plus: a ribbon banner shape (empty, for a "variant" label), a gold level medallion (empty center for
a number), a small red notification bubble (empty).
```

### Lote 5 — Árvore do Domador
Medalhões no mesmo formato dos elementos (aro + símbolo marfim). Três emblemas de ramo + 13 nós.
```
Three branch emblems: compass (Tamer, cyan), paw print (Team, green), sparkle star (Magic, purple).
Thirteen skill medallions: heart (vigor), leaf in the wind (second wind), coin pouch (deep pockets),
open book (study), stone shield (stone skin), crossed claws (claws), thick green hide (thick hide),
star eye (instinct), moon with Zzz (rest), target (focus), lightning bolt (sharp spark),
cracked energy orb (overload), spiral vortex (coup de grâce).
```

### Lote 6 — Poderes das criaturas (depois)
São cerca de 40 poderes; hoje são ícones em vetor que funcionam bem. Entra por último, em partes por
espécie (a lista sai de `Config/Skills` quando chegarmos lá).

## O que o Claude faz com cada lote

1. `tools/ui_slice.py` recorta a folha: tira o fundo, separa cada item, apara as bordas, padroniza o
   tamanho e gera uma prévia com tudo numerado (`assets/ui/<lote>/_preview.png`).
2. O dono confere a prévia e diz o nome de cada peça (ou eu nomeio pela ordem do prompt).
3. Montagem em folhas (atlas) para gastar poucos uploads; upload só com autorização do dono.
4. Os IDs vão para `src/shared/Config/UiArt.luau`; a UI troca frame/emoji pela imagem, com 9-slice
   nas molduras.
5. Print no Studio de cada tela antes de entregar.

## Situação (19/12/2026)
- Recebidos e no jogo: lote 1 (painéis, botões, barras), lote 2 (ícones), lote 4 (raridades e selos),
  lote 5 (árvore, versão 2).
- Lote 3 (comidas): no jogo desde 19/12/2026 (folha 4 do atlas, ícones `Food_<Id>`, campo `Art` em
  `Config.Food`). Aparece no HUD, na loja, no seletor da captura, na comida arremessada, no marcador do
  minigame e na comida favorita do Estábulo. O emoji (`Icon`) fica só no texto corrido.
- Lote 6: depois.

### Como usar no código (`src/client/UI/Art.luau`)
- `Art.icon("Coin", props)` cria um ícone das folhas; `Art.setIcon(label, "Lock")` troca.
- `Art.frame("Panel" | "Header" | "Card" | "Pill" | "Slot" | "Ribbon" | "Button<Cor>", props, escala)`:
  moldura 9-slice (escala = tamanho dos cantos; Ribbon e Slot usam Fit).
- `Art.bar(pai, cor, escala)`: barra com moldura dourada; devolve o preenchimento (mexer em `Size.X.Scale`).
  A moldura tem miolo escuro opaco, por isso o preenchimento vai na frente.
- Botões: `Build.button` já vem com a gema da cor mais próxima; `Build.iconButton(ícone, {Slot = true})`.
- Para tingir uma moldura, use `ImageColor3` (multiplica: tons claros funcionam melhor).
- Billboards no mundo não usam 9-slice (o tamanho em pixels muda com a distância); lá só ícones.
