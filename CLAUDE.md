# Runan Tamers — regras do projeto

> Nome decidido pelo dono em 19/12/2026: **Runan Tamers** (criaturas = Runans). Nomes anteriores: Catch & Evolve!, SparkTamers / Domadores de Faíscas (ainda aparecem no nome do place e no `default.project.json`).

- Documentação em `docs/` (veja `docs/README.md`). Leia `docs/MVP.md`, `docs/GDD.md`, `docs/TODO.md` e `docs/ARCHITECTURE.md` antes de mudar o jogo.
- **`docs/MVP.md` = escopo do MVP, congelado** (dono, 17/12/2026). Se algo no GDD/TODO conflitar, o MVP.md manda; o que está fora dele não entra no MVP. O que vem depois fica em `docs/POS_MVP.md`.
- **`docs/ARCHITECTURE.md` = padrões obrigatórios de desenvolvimento** (decisão do dono, 17/12/2026), para qualquer IA (Claude, GPT etc.). Use o checklist da seção 31 em cada implementação.
- **REGRA do dono: ao dar Play, tudo que aparece já está lapidado:** HUD, menus, inventário, loja, notificações, prompts, efeitos e sons. Nada com cara de placeholder ou de "depois arruma". Se algo da etapa atual aparece na tela, ele entra no padrão de qualidade dela.
- **Uma etapa por vez, lapidada ao máximo** (ver `docs/TODO.md`, "Como trabalhamos"). Não abrir a próxima antes de o dono testar e aprovar. No começo de cada etapa, listar tudo que depende do dono (assets, modelos, sons, decisões).
- **REGRA do dono: nada enterrado nem flutuando** (NPCs, construções, props, criaturas, portais). Depois de mexer no mapa ou em posições:
  - medir a base de cada modelo contra o chão real (terreno pelos voxels, ou a peça de piso embaixo);
  - conferir com print na altura do jogador antes de entregar.
  - O capim alto do terreno (`Terrain.Decoration`) fica desligado, porque esconde a base das coisas.
- Código em `src/` sincronizado pelo Rojo (`default.project.json`). Mapa (`Workspace.World`) vive no Studio.
- **Juice obrigatório, inclusive no MVP:** toda ação do jogador com feedback rico — SFX, partículas, tweens com easing, pops de UI, flash/shake quando couber. Feedback é só cliente; nunca altera economia/servidor. Skills: `game-feel`, `audio-design`.
- Servidor autoritativo: cliente envia só intenção; valores pendentes do GDD ficam em `src/shared/Config` marcados PROVISÓRIO.
- Textos em PT-BR + EN via `src/shared/Locale`.
