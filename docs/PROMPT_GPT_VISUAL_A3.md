# Prompt para o GPT: lapidar o visual da A3 (Despertar Rúnico)

> Copie tudo abaixo da linha e cole no GPT (agente com acesso ao repositório). A arte de HUD (imagens)
> fica no fim, separada: essa parte o dono gera à mão.

---

Você vai trabalhar no jogo Roblox **Runan Tamers** (repositório local, código em `src/`, sincronizado
com o Studio pelo Rojo via `default.project.json`). A regra do **Despertar Rúnico** (4º poder de cada
Runan, carregado pela Energia Rúnica) já está pronta e testada. **Sua tarefa é só o visual:
animações, VFX, juice da HUD e o som que acompanha.** Não mexa em regra, número, servidor nem save.

## Antes de começar, leia
1. `CLAUDE.md`: regras do dono.
   - Ao dar Play, tudo já está lapidado.
   - Juice obrigatório.
   - Feedback só no cliente.
   - Textos PT-BR + EN em `src/shared/Locale`.
   - Nada enterrado nem flutuando.
2. `docs/ARCHITECTURE.md`. No fim, entregue o checklist da §31 preenchido.
3. `docs/DESPERTAR.md`: a regra e a tabela dos 13 Despertares.
4. `docs/PROMPT_GPT_VISUAL_A1_A2.md`, seção "Como o jogo anima hoje": como os Runans animam
   (procedural, sem AnimationTracks) e a sincronia do golpe, que não pode quebrar.

## O que já existe (cru)
- **Botão do Despertar:** `Skill4` em `src/client/UI/CombatDeck.luau`, centralizado em cima do painel
  "Poderes de …".
  - A sombra (`Shade` + UIGradient) é o medidor: desce conforme a energia enche.
  - O número mostra a %.
  - A 100%: pop, flash dourado, som `Sparkle` e o anel do botão pulsa.
  - Lógica em `tickAwaken` de `src/client/Controllers/BattleController.luau`.
- **Anel no retrato de cada carta:** `EnergyRing`, criado em `makeCard` e atualizado no laço das cartas
  em `tick()`. É um UIStroke dourado que enche de baixo para cima e pulsa quando cheio.
- **Pronto (no mundo):** handler `"AwakenReady"` em `src/client/Controllers/WorldFxController.luau`.
  Mostra texto "Despertar pronto!" (só para o dono), estrelas e brilho dourado no Runan.
- **Ativação:** em `playSkill` do mesmo arquivo, bloco `payload.Slot == Config.Skills.AwakeningSlot`.
  Mostra o nome dourado no mundo, estrelas, brilho e FOV punch.
  - Depois disso, o golpe usa o VFX do tipo dele (`Kind`/`VfxAs`: Shield, Nova, Zone, Hex, Regen, Rush,
    Barrage, Erupt, Rain), que é o mesmo de um poder comum.
  - Os ganchos por poder ficam em `src/client/Lib/PowerFx.luau` (`LAUNCH`, `contact`).

## O que o dono quer
1. **Encher a energia tem que ser gostoso de ver.**
   - Partícula/fagulha subindo no anel da carta e no botão a cada ganho (`Energy` vem no `BattleState`;
     compare com o valor anterior).
   - Brilho crescente perto de 100%.
2. **A 100% o jogador não pode deixar passar.**
   - O botão ganha um contorno animado: anel girando e respiração.
   - A tecla **T** pisca.
   - O Runan em campo ganha uma aura rúnica contínua (runas girando no chão, brilho suave) enquanto
     estiver pronto.
   - Some ao usar, trocar ou desmaiar.
3. **Ativação = momento épico, curto e legível** (no máximo ~1 s antes do golpe; o windup do
   servidor é `SkillWindup[Kind] + HeavySkillExtra`):
   - o Runan se ergue e brilha, com runas em volta e um anel de choque no chão;
   - micro slow-mo visual só para o dono (sem mudar tempo de jogo);
   - faixa com o nome do Despertar, no estilo do `src/client/UI/SwapBanner.luau`;
   - som próprio.
4. **VFX próprio para cada um dos 13 Despertares** (tabela em `docs/DESPERTAR.md`), com a cor e a
   identidade da espécie. Exemplos:
   - Muralha de Raízes: raízes erguendo um muro de casca em volta do Domador e do Runan.
   - Terremoto: o chão racha em 3 ondas, com pedras subindo.
   - Nuvem Pestilenta: nuvem verde-roxa pulsando no alvo.
   - Grande Concerto: notas gigantes em círculo e ondas sonoras.
   - Dança do Vento: rastros de vento cruzando o alvo a cada investida, cada vez mais rápido.
   - Colapso do Vazio: o alvo é puxado para um buraco negro que implode.
   - Supernova: estrela que incha e explode.
   - Queda Lunar: luas caindo do céu.

   Registre no `SKILL_VFX`/`PowerFx` pelo id do Despertar (`payload.Skill`). Os acertos têm que cair no
   instante do dano (`SkillUsed` por acerto).
5. **Outros jogadores** veem a ativação e o golpe, mas mais leves: sem faixa, sem slow-mo, menos
   partículas (`payload.UserId ~= localPlayer.UserId`).

## Restrições
- **Só cliente.** Não altere `src/server`, `Config/Combat.Awakening`, a tabela `Awakenings` de
  `Config/Skills` nem o save.
- **Desempenho:** até 3 jogadores lutando perto.
  - Reaproveite Juice/Particles de `src/client/Lib`.
  - Limpe tudo (Trove/Debris).
  - Nada criado por frame.
- **Sons:** nomes de `src/shared/Config/Sfx.luau`. Se faltar algum, liste e pergunte ao dono, não
  invente asset id.
- **Arte de HUD (imagens): não gere.** Use o que existe; a arte nova vem do dono (pedido abaixo).
- **Arquivos:** CRLF/LF como já está. `--!strict`, comentários em PT-BR.

## Como testar e entregar
- Play no Studio: `[SelfTest] 16/16 ok` e nenhum erro novo. Os avisos de ContentId de mesh
  (`203785492` e outros) já existem.
- Boneco de treino na Hub: lance a magia nele, use os poderes (Q/R/F) até encher e aperte **T**.
  Troque de Runan (1/2/3) para ver cada Despertar.
- Entregue:
  - lista do que mudou por arquivo;
  - prints na altura do jogador (pronto, ativação, golpe);
  - o que depende do dono;
  - o checklist da §31;
  - atualize `docs/TODO.md` (A3: visual lapidado, aguardando teste do dono).

---

## Arte de HUD para o dono gerar (formato do `docs/UI_ARTE.md`, Lote 8)

> Cole o "Bloco de estilo" do `docs/UI_ARTE.md` antes desta prompt, como nos outros lotes.

```
Lote 8 — Runic Awakening HUD pieces, on a plain flat background, generous spacing between items.

1. AWAKENING BUTTON FRAME: a wide rounded-rectangle button frame (about 3:1), same faceted dark-navy
   panel and gold rim style as the reference skill buttons, but the rim is richer: ornate gold with
   small glowing rune marks at the four corners. Empty center (icon and text are added in-game).
2. ENERGY RING: a thin circular ring (empty center, transparent inside) made of gold with tiny
   engraved runes along it, glowing softly. Meant to wrap around a round creature portrait.
3. READY BURST: a radiant golden rune-circle emblem (circle of runes with light rays), used as a flash
   behind the button when the Awakening is ready.
4. AWAKENING CREST: a small hexagonal gold badge with an ivory eye-shaped rune in the middle, used as
   the "Awakening" symbol next to the energy percentage.
```
