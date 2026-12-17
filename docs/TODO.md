# TODO — Catch & Evolve!

> Reescrito em 17/12/2026 a partir dos documentos novos do dono (MVP, GDD v1.0, Gameplay Loop, Checklist, Arquitetura). Tudo o que era anterior foi descartado.

## Como trabalhamos (regras do dono)
- **Uma etapa pequena por vez, lapidada ao máximo**, antes de passar para a próxima. A etapa só fecha quando o dono testa e aprova em Play.
- **Ao dar Play, tudo o que aparece já está lapidado:** visual, animação, VFX, sons, textos PT/EN, PC, celular e controle, console limpo.
- **Nada enterrado nem flutuando:** medir contra o chão real e conferir com print na altura do jogador.
- No começo de cada etapa, listar de uma vez tudo o que depende do dono (assets, modelos, sons, decisões).
- Seguir `ARCHITECTURE.md` e marcar o `CHECKLIST.md` só com inspeção ou teste.
- Nada de publicar, gastar Robux ou ativar compras sem autorização.

## Pendências do dono
- [x] 6 espécies confirmadas: Mossy, Shroom, Bark, Grumble, Sylvar e Void.
- [ ] Matriz de vantagens e fraquezas dos 7 elementos (definir depois, segundo o GDD).
- [x] **Novo Void** integrado (17/12/2026): asset 89097731991969 com ossos Crown (lua), WingL e WingR; voa (paira, bate as asas) em `CreaturePose`.
- [x] Nome confirmado: **Catch & Evolve!**. Falta trocar nos textos do jogo e no nome do place (etapa própria).

## Estado atual do jogo (o que existe hoje)
Place hub "SparkTamers" 127521291022614 (universe 10787180332), salvo na versão 32. Os places Floresta, Deserto e Vulcao existem, mas **tudo roda num servidor só**, por decisão do dono: o portal teleporta dentro do mesmo place.
- **Mundo:** Cidade (hub em z=-3000) com praça, Centelha decorativa, 3 portais (Floresta aberta; Deserto e Vulcão "em breve"), Mercadora "Mel" e Tratador "Bento" (NPCs), barraca, estábulo, chafariz e lago. Floresta em volta do acampamento (z 0..300), com portal de volta.
- **Combate:** o time de 3 segue o dono. Há líder (1/2/3), 1 criatura em campo, ataque básico automático, **2 poderes** (Q/F), golpe avisado do selvagem, troca, desmaio e troca automática.
  - Magia do domador "Faísca Arcana": projétil mirado com o mouse, validado no servidor.
  - HUD novo: barra do inimigo, cartas com retrato 3D e botões redondos.
  - A luta começa por **provocação (tecla G)**.
- **Domar:** a criatura atordoada pode ser domada com comida (3 tipos × 4 qualidades, gosto por espécie) e minigame de alimentar. A comida só é gasta se der certo.
- **Economia:** Gold, Mercado (comida), venda de criatura e coleta de frutos na Floresta.
- **Dados:** perfil v2 com trava de sessão, migração e autosave.
- **Visual:** efeitos com partículas do VFX PACK (`Juice.burst`/`impact`), música APM e SFX.

## Mecânicas que existem mas mudaram nos documentos (a refazer)
Revisado em 17/12/2026 contra MVP.md, GDD.md e GAMEPLAY_LOOP.md. Formato: **hoje** → **documentos**.

### Combate
1. **Início da luta:** provocação com G (o monstro ruge, corre e ataca primeiro) → ataque direto do Domador **ou** ordem de ataque à criatura.
2. **Habilidades:** 2 por criatura (Q/F) → 3 (2 comuns + 1 forte, com recarga maior).
3. **Velocidade:** o intervalo do ataque básico e as recargas são fixos → o SPD da criatura muda movimento, frequência do básico e recargas.
4. **Vida do Domador:** o Domador não tem vida; o golpe do selvagem acerta a criatura em campo → o Domador tem vida e toma dano de ataques em área. Ao morrer: animação, volta à cidade, perde uma % de Gold e as criaturas ficam como estavam.
5. **Magia:** uma só (Faísca Arcana), fixa e ofensiva → 1 magia equipada por vez (ofensiva, defensiva ou de suporte), comprada nos comerciantes.
6. **Vitória:**
   - Hoje: com 30% de vida o monstro fica atordoado e o jogador escolhe "Domar" (sem Gold) ou "Derrotar" (Gold, o monstro some). Se ninguém escolher em 9 s, o monstro se recupera e a luta continua.
   - Documentos: vencer **sempre** dá Gold, e depois o jogador pode tentar domar ou seguir explorando.
7. **Tempo limite:** depois de 45 s de luta o selvagem foge sozinho → isso não existe nos documentos.
8. **Criatura desmaiada:** volta sozinha, regenerando fora da luta → só revive no **Hospital** (vida passiva só para as vivas).
9. **Equipe toda derrotada:** a luta acaba e, depois de alguns segundos de regeneração, o jogador já pode lutar de novo → o jogador fica no local e só volta a lutar depois de ir ao Hospital.

### Domesticação
10. **Falha definitiva:** o monstro se solta e continua no mundo → foge rápido com uma pequena animação e **desaparece**.
11. **Sucesso:** carta grande no centro da tela → animação no mundo + **notificação compacta** na HUD, que abre a **ficha** da criatura (a ficha ainda não existe).
12. **Comida:**
    - Categorias: Vegetal/Carne/Doce → Doces/Carnes/Frutas e vegetais.
    - Nível: "qualidade" de 1 a 4 → raridade.
    - Dificuldade: depende de raridade + gosto → raridade + **poder** da criatura.
13. **De onde vem a comida:** Mercado, coleta no mapa e Carne ao derrotar → no MVP, **só comerciantes**.
14. **Informação do selvagem antes de domar:** nome, raridade e barra de vida → também estrelas, elemento e PWR.

### Criaturas
15. **Atributos:** uma "força" única → HP/ATK/DEF/SPD + PWR, Potencial Natural e estrelas (selvagens com até 3).
16. **Variantes:** mutações (Golden, Crystal, Shadow, Prismatic, Celestial) → variantes **elementais**.
17. **Tamanhos:** Mini/Normal/Giant/Colossal → Pequeno/Normal/Colosso.
18. **Evolução:** o código tem um campo antigo de "fusão" (só bônus, sem tela) → **Ascensão** por estrelas, sacrificando criaturas da mesma espécie.
19. **Criatura inicial:** o Mossy, fixo → **ovo grátis** com eclosão, de comum até lendária.

### Cidade, estábulo e mundos
20. **Estábulo:** tem levar/guardar e vender → também **soltar** na natureza (sem recompensa), comparar atributos e potencial, e escolher o líder ali.
21. **Hospital:** não existe → obrigatório no MVP.
22. **Portais:**
    - Hoje: o requisito é a "força do time" e quem não tem fica bloqueado.
    - Documentos: o requisito é o PWR total da equipe, o mundo desbloqueado fica liberado para sempre, e quem estiver abaixo do recomendado recebe só um aviso, sem bloqueio.

### Salvamento e tutorial
23. **Vida das criaturas:** não é salva (volta cheia ao reentrar) → o estado de vida é preservado na reconexão.
24. **Tutorial:** capturar → equipar → coletar → melhorar → receber e equipar a criatura, explorar, iniciar batalha, usar habilidades, domesticar, gerenciar a equipe e ascender.

### O que já bate com os documentos
- Equipe de 3 que segue o Domador, líder, 1 criatura em campo, ataque básico automático.
- Troca manual com recarga e troca automática com feedback.
- Reserva individual do selvagem.
- Fuga por distância (o dano da equipe fica e o selvagem fica livre).
- Minigame de domesticação preservado.
- Preferência alimentar por espécie (favorita, neutra, não gosta).
- Gold por derrotar e por vender, comerciante de comida, salvamento automático.
- Batalha e domesticação encerradas ao sair.

## Fase 1 — Arquitetura (feita em 17/12/2026)
O código foi adequado ao `ARCHITECTURE.md` sem mudar a jogabilidade. O mapa de módulos, os padrões e os eventos estão em `ARQUITETURA_ATUAL.md`.
- **Novos módulos:** `StateMachine`, `Trove`, `Events`, `TeamService`, `SkillService`, `Commands` (cliente) e `SelfTest`.
- **CombatService:** usa as FSMs de luta e de provocação; a vida do time saiu para o `TeamService` e os efeitos dos poderes para o `SkillService`.
- **Cliente:** todos os envios ao servidor passam por `Commands`.
- **Testado no Play:** provocar → luta → poderes → magia → atordoar → domar com comida (sucesso) → derrotar (Gold) → trocar o líder → desequipar e equipar. Console limpo e `SelfTest 6/6`.
- Backup do código anterior em `.backup/src_pre_arch_20261217/` (fora do git).

## Fase 2 — Decidida pelo dono (17/12/2026), docs atualizados
- **Manter (já está no GDD/MVP):**
  - golpes em área do selvagem (pegam a criatura e/ou o jogador) e o golpe pesado;
  - gosto Adora/Gosta/Odeia;
  - anúncio de captura rara;
  - NPCs Mel e Bento;
  - portais "Em breve" com barreira;
  - fuga automática por tempo limite;
  - menu de ajustes, música e corrida;
  - Gold na lista de jogadores;
  - DevService (só no Studio).
- **Novo:** esquiva do Domador, com cooldown curto em combate e menor fora dele.
- **Adaptar:**
  - a provocação com G vira ataque direto ou ordem à criatura, mantendo o rugido e a corrida do monstro;
  - mutações viram variantes elementais, reaproveitando o visual;
  - tamanhos passam a ser 3 (Pequeno, Normal, Colosso).
- **Depois do MVP (desligar no código):** coleta de frutos; espécies do Deserto e do Vulcão.
- **Tirar do código:**
  - contra-ataque e crítico por precisão da magia;
  - Carne ao derrotar;
  - restos do jogo antigo (Later.luau, energia, cristal, fusão).

## Próxima etapa
1. O dono confirma:
   - as 6 espécies (proposta: Mossy, Shroom, Bark, Grumble, Sylvar e o Void novo);
   - o nome Catch & Evolve!.
2. ~~Etapa 1 — limpeza~~ **feita em 17/12/2026, aguardando o dono testar:**
   - contra-ataque, precisão da magia e Carne ao derrotar removidos;
   - coleta desligada (`Config.Food.Forage.Enabled = false`);
   - Deserto e Vulcão fechados (as espécies deles não spawnam);
   - `Config/Later.luau`, fusão e apelidos de "energia" removidos;
   - 3 tamanhos (Small/Normal/Colossal) com migração de perfil v3 (Mini → Small, Giant → Colossal), coberta pelo SelfTest.
3. **Leitura do combate — feita em 17/12/2026, aguardando o dono testar** (pedido: "a gente só vê 2 bichos se batendo"):
   - poder em duas fases no servidor: `SkillCast` (carga) → espera (`Config.Combat.SkillWindup` por tipo, +`HeavySkillExtra` no poder F) → `SkillUsed` (golpe) ou `SkillFizzled` (a criatura saiu ou desmaiou);
   - na carga, a criatura recua com um pulinho, brilha pulsando, puxa partículas, acende um círculo no chão e mostra um balão com o nome do poder e uma barra de carga; tem som de grito e energia;
   - no golpe: o balão estoura, soco de FOV e hit-stop curto;
   - a HUD mostra "CARREGANDO PODER" e os botões tremem se o jogador apertar durante a carga.
4. **VFX melhores — feita em 17/12/2026, aguardando o dono testar:**
   - texturas do POLYGON Particle FX (Synty, comprado pelo dono) enviadas ao Roblox e usadas em `Juice.PFX`: impacto, onda de choque, chão rachando, círculo de carga;
   - seleção do VFX_PACK copiada para `ReplicatedStorage.Assets.VFX` (ainda não usada no código);
   - **conferir a licença da Synty** para uso em jogo Roblox antes de publicar. Os pacotes originais ficam fora do git (`temp/`).
5. **Ovo inicial — feito em 17/12/2026, aguardando o dono testar:**
   - o jogador novo tem um ovo reservado no altar do centro da praça (só ele vê o dele), com brilho, círculo mágico e o prompt "Chocar";
   - a cena tem 10 s: faixas de cinema, HUD escondida, música abaixada, câmera orbitando, o ovo treme e racha cada vez mais, vaza luz que toma a cor da raridade, sobe, explode em cascas e revela a criatura com a aura da raridade e o cartão (nome, raridade, ★) e o botão "Bora!";
   - o tutorial ganhou o passo do ovo (1/4) antes de domar;
   - **decisões do dono:** chances do ovo (PROVISÓRIO: Comum 55, Incomum 28, Rara 12, Épica 4, Lendária 1) e se o Void (Secreta) fica fora do ovo inicial (hoje fica).
6. Depois, uma etapa por vez, nas mecânicas que mudaram (lista acima), começando pelo combate: início por ataque, esquiva, golpe em área no Domador, vida do Domador e Hospital.

## Notas técnicas para a próxima sessão
- Rojo: `~/.rokit/bin/rojo.exe serve default.project.json` (porta 34872). Ao abrir outro place no Studio, o dono precisa clicar em Connect de novo.
- MCP do Studio: `list_roblox_studios` para pegar o id. `close_place`/`open_place` trocam de place. Captura de tela só funciona com o Studio visível.
- Chat desligado (TextChatService). `Terrain.Decoration` desligado.
- Teleporte entre places só funciona publicado: `Config.Worlds` já tem os PlaceIds, mas hoje os destinos são locais.
