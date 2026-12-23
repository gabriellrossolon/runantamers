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

### Lote 7 — Classes e efeitos de equipe (22/12/2026)
Cinco emblemas de classe (escudo de brasão, formato igual para os cinco) + oito ícones de efeito.
**Versão aprovada (v3, 22/12/2026): os oito efeitos são triângulos** do mesmo formato, e só cor e
símbolo mudam. Formatos diferentes por efeito confundiam. A prompt abaixo é a original (medalhões); ao
refazer, peça triângulos. Arte em `assets/ui/raw/lote7/classes_effects_v3.png`, recortes em
`assets/ui/lote7d`, atlas `assets/ui/final/icons_6.png` = `rbxassetid://78430680311313`.
```
Thirteen icons in total, arranged in two rows with generous space between them.

ROW 1 — five CLASS CRESTS. All five share the exact same heraldic shield silhouette (pointed bottom,
faceted gold rim), only the color and the ivory symbol change:
1. Guardian: steel-blue crest, ivory symbol of a tower shield in front of a small castle wall.
2. Assault: crimson-red crest, ivory symbol of a crossed sword and a burst explosion star.
3. Support: emerald-green crest, ivory symbol of a heart held between two leaves.
4. Controller: violet crest, ivory symbol of a spiral vortex wrapped by a chain.
5. Duelist: amber-orange crest, ivory symbol of two crossed daggers with speed lines.

ROW 2 — eight round EFFECT MEDALLIONS (same round medallion shape as the reference element icons,
faceted rim, ivory symbol in the middle):
6. Fortify: gold medallion, ivory symbol of a shield with a thick plus-shaped bevel (damage reduction).
7. Empower: red-orange medallion, ivory symbol of an upward sword with a small up-arrow.
8. Haste: cyan medallion, ivory symbol of a winged boot / feather with wind lines.
9. Weaken: gray-purple medallion, ivory symbol of a broken downward sword with a down-arrow.
10. Stun: yellow medallion, ivory symbol of three small stars circling above a dizzy spiral.
11. Taunt: deep-blue medallion, ivory symbol of a roaring mouth / shout waves pointing to the right.
12. Thorns: dark-green medallion, ivory symbol of a shield covered with sharp thorns.
13. Inspire: pink-magenta medallion, ivory symbol of a musical note with a rising sparkle.
```

### Lote 9 — Ícones dos poderes (repertório + Despertares, 22/12/2026)
**No jogo desde 22/12/2026.** A folha v1 veio sem a Supernova, que foi pedida à parte. Arte em
`assets/ui/raw/lote9`, recortes em `assets/ui/lote9`. Folhas 7–9 do `UiArt`: `rbxassetid://122193085361775`,
`109748644749458` e `97923619662009`, montadas por `tools/ui_atlas_skills.py`. Ícone `Skill_<Id>`.
Um ícone por poder: os 27 do repertório Q/R/F (`docs/PODERES.md` §4) e os 13 Despertares (T,
`docs/DESPERTAR.md`). O ícone é do **poder**, não do bicho: a Rajada do Chime e a do Dewy usam o mesmo.
Por isso o símbolo é neutro (marfim) e não leva a cor de nenhuma espécie. A moldura diz a tecla: Q azul,
R verde, F dourada, T rúnica.

Como pedir: cole o "Bloco de estilo", **anexe a referência visual** e cole a prompt abaixo. Se o GPT
espremer tudo numa folha só e perder detalhe, peça em duas imagens: "itens 1–20" e "itens 21–40".
Ids no jogo (para o recorte): na ordem da lista, `Strike, Claws, PowerShot, Volley, Fan, VenomShot,
LifeSeed, BarkSkin, ThornShell, Snare, ToxicCloud, Bloom, Harmony, HunterMark, PressureJet, Curse, Quake,
Fury, Rockfall, GiantWeb, ToxicBurst, Garden, Symphony, Tide, DrainBeam, Explosion, Bombard, RootBastion,
BloomFortress, AncientHeart, Earthquake, Pestilence, SilkCocoon, SacredGrove, GrandConcert, WindDance,
SwiftTide, VoidCollapse, Supernova, Moonfall`.
```
A sheet of 40 game ability icons for a cozy-fantasy creature-taming game, matching the attached reference
style exactly. Every icon is the same round medallion shape, same size, with a faceted rim and a dark navy
inner background. The symbol in the middle is a bold, simple ivory/cream silhouette with a soft inner glow,
readable at 48 px on a phone. No text, no numbers, no letters. Plain flat background, generous even spacing,
arranged in a clean grid in the exact order below.

RIM COLOR BY GROUP:
- Items 1–7: cool blue rim (quick attacks).
- Items 8–16: emerald-green rim (utility).
- Items 17–27: warm gold rim (signature attacks).
- Items 28–40: ornate radiant gold rim engraved with tiny glowing runes (ultimate "Awakening" powers),
  slightly brighter glow than the others.

QUICK ATTACKS
1. Strike: a creature head-butting forward with speed lines behind it.
2. Claws: three parallel slash marks.
3. Power Shot: one large glowing orb flying right with a short comet tail.
4. Volley: three small orbs in a row flying right.
5. Fan Shot: three small projectiles spreading out in a fan shape.
6. Venom Shot: a dripping droplet-shaped projectile with two small bubbles.
7. Life Seed: a seed with a tiny sprout and a small plus sign.

UTILITY
8. Thick Bark: a round shield made of tree bark with a small up-arrow.
9. Thorn Shell: a closed flower bud covered with sharp thorns.
10. Snare: roots bursting from the ground and wrapping around a point.
11. Toxic Cloud: a puffy cloud with bubbles rising from it.
12. Healing Sprout: a sprout with three leaves and soft healing sparkles.
13. Chord: two musical notes joined by a small heart.
14. Hunter's Mark: a crosshair target with a small star in the center.
15. Jet: a strong straight water jet with splash droplets.
16. Curse: a cracked eye symbol with a small down-arrow.

SIGNATURE ATTACKS
17. Seismic Slam: a fist hitting the ground with shockwave rings and cracks.
18. Fury: a flurry of four slashes, the last one bigger.
19. Rockfall: several rocks falling diagonally from above.
20. Giant Web: a large spider web stretched in a circle.
21. Toxic Burst: a mushroom-shaped explosion bursting upward.
22. Garden: a small potted plant with a leaf shooting a seed.
23. Symphony: a circle of musical notes around a sound wave.
24. Tide: a curling ocean wave.
25. Drain Beam: a beam between two points with a heart being pulled along it.
26. Explosion: a round explosion with spikes and an inner core.
27. Bombard: three glowing meteors falling straight down onto a target ring.

AWAKENINGS (ornate rune rim)
28. Root Bastion: a tall wall of tangled roots with a shield crest in front.
29. Bloom Fortress: a large blooming flower with armored petals and thorns.
30. Ancient Heart: a glowing heart carved into an ancient tree trunk.
31. Earthquake: the ground splitting in three jagged waves with rocks lifting up.
32. Pestilence: a swirling plague cloud with a skull-like hollow shape made of smoke.
33. Silk Cocoon: a cocoon wrapped in glowing silk threads.
34. Sacred Grove: three sacred trees in a ring with light rising from the center.
35. Grand Concert: a big musical note bursting with rays and smaller notes.
36. Wind Dance: a spiral of wind with three leaf-shaped blades.
37. Swift Tide: a fast wave shaped like an arrow.
38. Void Collapse: a black hole with a ring pulling inward.
39. Supernova: a star swelling and exploding with long rays.
40. Moonfall: a crescent moon falling with a trail of smaller moons.
```

### Lote 10 — Retorno à cidade (22/12/2026)
Um ícone só, para o botão redondo do menu do HUD (tecla H). Até chegar, o botão usa o ícone "Sparkle".
Cole o "Bloco de estilo", anexe a referência visual e cole:

```
One single round HUD icon, same style as the reference. Symbol: a small cream-colored figure
silhouette dissolving upward into glowing teal-mint essence sparkles, standing on a teal rune circle,
with a tiny cream house roof shape floating above it (meaning "return home"). Teal and mint glow
(#78F5DC), deep navy outline, faceted gem-like rim. NO text. Transparent background. 1024x1024.
```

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
