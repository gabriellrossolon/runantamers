# TODO — Runan Tamers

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
- [ ] **Balanceamento de 21/12/2026 aguardando teste do dono** (detalhes em `docs/BALANCEAMENTO.md`, "Decisões e metas"): Lendário = 2,25× o Comum na mesma estrela; dano do Domador fixo; Orvalho só 1★ e sem Colosso; letreiro de zona com nível e perigo; nível do selvagem colorido pelo perigo. Pendente: jeito de evoluir o dano do Domador → feito: **magias com estrelas** (fragmentos + essência na Lyra) e **árvore nova** com aba Elementos (afinidades + 8 passivas). Pontos de todos foram devolvidos (save v12). Aguardando teste do dono.
- [ ] **A1 Classes e sinergias (22/12/2026), aguardando teste do dono** (`docs/CLASSES.md`):
  - 5 classes com brasão (Estábulo, Bestiário, revelação, cartão da luta);
  - 8 efeitos com ícones (atlas `icons_6`), faixa de efeitos do time em cima do time e selos na placa do selvagem;
  - kits ajustados, Chime ganhou Acorde Harmônico.
  - Testado no boneco: Fortificar/Provocar (Bark), Acelerar/Inspirar na troca (Chime), Atordoar (Grumble). SelfTest 15/15.
  - Falta o dono testar: luta contra selvagem de verdade, Espinhos (Bloomback), celular.
- [ ] **A2 Estilos de combate (22/12/2026), aguardando teste do dono** (`docs/ESTILOS.md`):
  - corpo a corpo, à distância e híbrido, por espécie e por fase;
  - ritmo lento/normal/rápido com DPS igual;
  - FSM única (`Lib/FighterBrain`) e tiro do básico (`Lib/ShotFx`).
  - Testado no boneco: Chime (tiro), Grumble Adulto (bote, bote, tiro) e Bark (bote); o DPS do Bark é o mesmo de antes. SelfTest 16/16.
  - Falta o dono testar: selvagem de verdade, as outras espécies e fases, celular.
- [ ] **A3 Despertar Rúnico (22/12/2026), parte crua pronta, aguardando teste do dono** (`docs/DESPERTAR.md`):
  - Energia Rúnica por Runan: carrega só em campo, a troca guarda, o desmaio perde, o fim da luta zera;
  - 13 Despertares, um por espécie, na tecla T / ↓ do controle;
  - botão com medidor em cima dos poderes e anel dourado no retrato de cada carta.
  - Testado no boneco: Grumble encheu em ~21 s com poderes, T soltou Terremoto (3 acertos) e zerou; trocar para o Chime guardou os 19,5 do Grumble; o banco não carregou; Grande Concerto pronto. SelfTest 16/16, ConfigCheck ok.
  - Não testado: carga por dano recebido e perda no desmaio (o boneco não bate), selvagem de verdade, celular.
- [ ] **A5 Animações, VFX, SFX e feedback dos Runans (22/12/2026), aguardando teste do dono** (`docs/PROMPT_GPT_A5.md`).
  - Cliente com cinco perfis por anatomia e kits por elemento, entrega e intensidade. Básicos, poderes, entradas, aura, faixa do Despertar e reações integrados.
  - Studio com SelfTest 16/16. Amostragem das 39 combinações (35 rigs), inspeção da galeria e prévias locais dos efeitos em `prints-combate/A5/`. As prévias usam os módulos do cliente com eventos simulados.
  - No boneco, testados Q/R/F, trocas entre Grumble, Chime e Bark, aura na volta do Chime e consumo no T. Uma luta a 60 FPS em 120 quadros.
  - Validar sincronia sob latência, cancelamentos, desmaio contra selvagem, legibilidade no celular e 60 FPS com três lutas próximas. [Capturas e checklist](../prints-combate/A5/README.md).
- [ ] **HUD dos poderes do Runan refeita (22/12/2026), aguardando teste do dono:**
  - os medalhões do Lote 9 viraram o próprio botão, sem caixa nem título;
  - Q R F em fileira e o Despertar (T) maior na ponta direita;
  - tecla num selo embaixo, nome pequeno abaixo (some no celular);
  - recarga em relógio (`UI/Radial.luau`) com o número no meio;
  - Despertar: anel de energia em volta, % pequena em cima, fagulhas na ponta e ícone apagado até encher.
- [ ] **Repertório de poderes (22/12/2026), aguardando teste do dono** (`docs/PODERES.md` §4):
  - 27 poderes compartilhados (Q/R/F), e cada espécie escolhe 3; repetir é permitido;
  - nome igual em todo bicho, e a cara do tiro vem da espécie (`CombatStyles.Shot`);
  - buff/debuff só onde faz sentido (R e alguns F), o resto é dano puro;
  - o visual lê os dados do poder (Drain, Ramp, Root, Mark, Poison, Spread, Thorns, Heal), sem `if Skill == "..."`.
  - Corrigido: Bloomback/Runebark (Guardiões corpo a corpo) tinham Q de tiro; Sylvar (Duelista corpo a corpo) era todo à distância; Grumble e Loom tinham dois poderes de prender quase iguais (agora os dois usam a Prisão).
  - Testado no boneco: Leque/Prisão/Chuva (Grumble), Rajada/Acorde/Sinfonia (Chime), Investida/Casca Grossa/Fúria (Bark). SelfTest 16/16, ConfigCheck ok (inclui o slot de cada poder).
  - Ícones: os 40 (repertório + Despertares) estão no jogo desde 22/12/2026 (`docs/UI_ARTE.md`, Lote 9).
  - Falta o dono testar as outras espécies.
- [ ] **Atraso do ataque básico corrigido (22/12/2026), aguardando teste:** o cliente animava o bote num período fixo (1,35 s) e o servidor batia no período real (SPD, Acelerar, magia). A mordida e o dano escorregavam até 1–2 s. Agora o servidor publica época + período (`StrikeEpoch`/`StrikeEpochPeriod`, no boneco `DummyStrike`/`DummyStrikePeriod`) a cada bote. Medido: o contato cai a menos de 0,1 s do dano.
- [ ] **Rework dos Ovos (22/12/2026), aguardando teste do dono** (regras no `docs/MVP.md` §15; números em `Config/Eggs`, PROVISÓRIO):
  - Modelos do Meshy (10 ovos, incubadora, ninho) reduzidos e instalados (`tools/install_eggs.luau`, `Assets.Eggs`, `Assets.Props`). Prompts em `docs/prompts/MESHY_OVOS.md`.
  - **Incubatório Rúnico** novo atrás do arco do Jardim dos Ovos (`World.Hub.EggSanctum`, `tools/build_egg_garden.luau`): piso em camadas, 4 incubadoras em pedestais (tag `Incubator`, `Slot`, `SeatY`), placas I–IV, cristais flutuando, muro e lampiões. O altar antigo foi para `ServerStorage.HubBackup_EggSanctum`.
  - Servidor: `EggService` (bolsa, incubar, chocar, liberar incubadora, comprar, drops de chefe e selvagem), `NestService` (3 ninhos pessoais por vez na Floresta, 20 min de volta), save v13 com migração do ovo inicial.
  - Cliente: placa de cada incubadora (trancada / livre / contagem / PRONTO!), ovo no berço, segurar E para chocar com carga; cena com câmera, luz da raridade e Runan nascendo na frente da incubadora; curta com Pular; Bolsa de Ovos (clique no HUD), tela Chances, aba Ovos na loja da Mel, ninhos com coluna de faíscas, avisos de "pronto".
  - Testado no Play: incubar, cena completa e curta + Pular, ninho → bolsa, bolsa, Chances, loja, tutorial inteiro do ovo inicial (Ancião → Incubadora I → 10 s → Mossy). Console limpo, SelfTest 16/16. Perfil de teste resetado no fim.
  - Dev: `Commands.devGrant({ Eggs = { Forest = 2 }, EggsReady = true, Incubators = 4, Nests = true })`.
  - **Decisões pendentes do dono:** chances, tempos e preços de cada ovo; níveis/custos das incubadoras II–IV (5/1.000, 12/4.000, 20/12.000); chance de drop do chefe (30%) e dos selvagens; quantos ninhos e o tempo de volta.
- [ ] **A6 Poderes dos selvagens (22/12/2026), aguardando teste do dono** (`docs/INIMIGOS.md`, números em `Config/WildTricks`, PROVISÓRIO):
  - o selvagem usa os poderes do kit da espécie (Q/R/F), sorteados, com recarga × 2,5 e um a cada 8–13 s; versão selvagem com mesmo nome e ícone;
  - só efeitos que fazem sentido num selvagem: sem Provocar, Inspirar ou mudar de alvo (revisão do dono);
  - aviso com medalhão do poder (1,1 s; F 1,5 s), nunca junto com o golpe avisado;
  - respostas: prender/atordoar/congelar no aviso cancela; trocar no aviso escapa; trocar depois limpa; escudo bloqueia;
  - fora: Orvalho (começo seguro e tutorial), chefe e boneco.
  - Verificado: sintaxe de todos os arquivos (luau-compile). **Não testado no Play** (o Studio estava num Play aberto; falta parar, sincronizar o Rojo e lutar contra selvagem de verdade).
- [ ] Tutorial do time cheio começa sozinho (sem o convite "Me mostre / Agora não"), pedido do dono em 22/12/2026. Aguardando teste.
- [x] **Void** Amethyst Moon Guardian integrado. Asset 102580872095498 com lua, mangas e cauda animadas em `CreaturePose`.
- [x] **Bloomback** (Meshy) instalado em 20/12/2026: asset 107555406614463 (`assets/creatures/rigged/Bloomback.glb`), em `Assets.RiggedCreatures.Bloomback`, Body 3,27 × 3 × 3,66, ossos Crown/Quills/patas. Antes o glb nunca tinha subido e o jogo usava o boneco procedural.
- [x] Nome confirmado: **Runan Tamers** (dono, 19/12/2026; antes Catch & Evolve!). Textos do jogo e docs trocados. Falta o nome do place/experiência no Roblox (só com autorização do dono) e o `default.project.json`.

## Estado atual do jogo (o que existe hoje)
Place hub "SparkTamers" 127521291022614 (universe 10787180332), salvo na versão 32. Os places Floresta, Deserto e Vulcao existem, mas **tudo roda num servidor só**, por decisão do dono: o portal teleporta dentro do mesmo place.
- **Mundo:** Cidade (hub em z=-3000) com praça, Jardim dos Ovos, feira, curral, arena de treino, rua do chafariz e 3 portais (Floresta aberta; Deserto e Vulcão "em breve"), Mercadora "Mel" e Tratador "Bento" (NPCs), barraca, estábulo, chafariz e lago. Floresta em volta do acampamento (z 0..300), com portal de volta.
- **Combate:** o time de 3 segue o dono. Há líder (1/2/3), 1 criatura em campo, ataque básico automático, **2 poderes** (Q/F), golpe avisado do selvagem, troca, desmaio e troca automática.
  - Magia do domador "Faísca Arcana": projétil mirado com o mouse, validado no servidor.
  - HUD novo: barra do inimigo, cartas com retrato 3D e botões redondos.
  - A Faísca pode ser conjurada durante a exploração. O primeiro acerto em um selvagem livre causa dano e abre a luta.
- **Domar:** a criatura atordoada pode ser domada com comida (3 tipos × 4 qualidades, gosto por espécie) e minigame de alimentar. A comida só é gasta se der certo.
- **Economia:** Gold, Mercado (comida), venda de criatura e coleta de frutos na Floresta.
- **Dados:** perfil v2 com trava de sessão, migração e autosave.
- **Visual:** efeitos com partículas do VFX PACK (`Juice.burst`/`impact`), música APM e SFX.

## Mecânicas que existem mas mudaram nos documentos (a refazer)
Revisado em 17/12/2026 contra MVP.md, GDD.md e GAMEPLAY_LOOP.md. Formato: **hoje** → **documentos**.

### Combate
1. **Início da luta:** ataque direto do Domador implementado. A ordem de ataque à criatura continua pendente.
2. **Habilidades:** ~~2 por criatura (Q/F) → 3~~ feito em 19/12/2026: 3 por criatura (Q/R/F), ver `docs/PODERES.md`.
3. **Velocidade:** o intervalo do ataque básico e as recargas são fixos → o SPD da criatura muda movimento, frequência do básico e recargas.
4. **Vida do Domador:** o Domador não tem vida; o golpe do selvagem acerta a criatura em campo → o Domador tem vida e toma dano de ataques em área. Ao morrer: animação, volta à cidade, perde uma % de Gold e as criaturas ficam como estavam.
5. **Magia:** uma só (Faísca Arcana), fixa e ofensiva → 1 magia equipada por vez (ofensiva, defensiva ou de suporte), comprada nos comerciantes.
6. **Vitória:**
   - Hoje, com 30% de vida, o monstro fica atordoado por 9 s. É possível oferecer comida ou acertar mais duas Faíscas para derrotá-lo e ganhar Gold. Se o tempo acabar, o monstro se recupera.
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
16. **Variantes:** mutações (Golden, Crystal, Shadow, Prismatic, Celestial) → variantes **elementais**. Feito em 19/12/2026 (ver item 15 da próxima etapa).
17. **Tamanhos:** Mini/Normal/Giant/Colossal → Pequeno/Normal/Colosso.
18. **Evolução:** o código tem um campo antigo de "fusão" (só bônus, sem tela) → **Ascensão** por estrelas, sacrificando criaturas da mesma espécie.
19. **Criatura inicial:** o Mossy, fixo → **ovo grátis** com eclosão, de comum até lendária.

### Cidade, estábulo e mundos
20. **Estábulo:** tem levar/guardar e vender → ~~soltar na natureza~~ (fora do escopo, dono 20/12/2026: só virar essência), comparar atributos e potencial, e escolher o líder ali.
   - **Feito (20/12/2026, pedido do dono):** tela nova em duas áreas: "Seu time" (3 vagas grandes; a 1ª é a líder, com coroa) e "Coleção" (ordenar por Nível/PWR/Raridade/Novos; clique abre a ficha embaixo com atributos, Levar/Guardar e Vender). **Arrastar e soltar** da coleção para uma vaga (se ocupada, troca); vaga para vaga troca de posição; vaga para a coleção guarda. **3 times salvos** (Salvar/Usar; o preset ativo fica dourado). Servidor: remotes `SetTeam` e `TeamPreset`, `data.TeamPresets`; time travado durante luta; nunca fica vazio.
   - **Domou com vaga no time → entra direto** (`InventoryService.autoEquip`, aviso depois da revelação). Time cheio: só pelo Estábulo.
   - **Tutorial opcional do time (20/12/2026):** só depois do tutorial principal. Domou com o time cheio → convite "Time cheio!" (Me mostre / Agora não; some sozinho em 20 s e volta na próxima). Aceitou: faixa ★ "Fale com o Bento" com seta e trilha; perto dele (ou no prompt) o Bento explica e abre o Estábulo com o guia: 1) seta e brilho no Runan novo, "arraste até uma vaga"; 2) ao entrar no time, destaca os times salvos + "Entendi!". Visto ou recusado fica em `Settings.TipTeam`. Dev: `Commands.devGrant({ SkipTutorial = true, Tips = false })`.
   - Falta: comparar atributos lado a lado. (Soltar na natureza saiu do escopo: dono, 20/12/2026.)
21. **Hospital:** não existe → obrigatório no MVP.
22. **Portais:**
    - Hoje: o requisito é a "força do time" e quem não tem fica bloqueado.
    - Documentos: o requisito é o PWR total da equipe, o mundo desbloqueado fica liberado para sempre, e quem estiver abaixo do recomendado recebe só um aviso, sem bloqueio.

### Salvamento e tutorial
23. **Vida das criaturas:** não é salva (volta cheia ao reentrar) → o estado de vida é preservado na reconexão.
24. **Tutorial:** capturar → equipar → coletar → melhorar → receber e equipar a criatura, explorar, iniciar batalha, usar habilidades, domesticar, gerenciar a equipe e ascender.
   - **Tutorial novo — feito em 19/12/2026, aguardando o dono testar** (decisões no MVP.md §17):
     - NPC novo **Oren, o Ancião** (`Workspace.World.Hub.NPCs.Anciao`, montado no Studio, `NpcKind = Guide`), logo à frente do spawn;
     - conversa com retrato 3D, texto em máquina de escrever e botão Pular (`DialogueController`); só começa quando o jogador aperta "Conversar" (o dono pediu, 20/12/2026: antes começava sozinha ao chegar perto);
     - o ovo vai para a bolsa do HUD ("Ovo x1"); no Jardim, o jogador põe o ovo no pedestal e choca segurando E;
     - novo estado do perfil `Starter = "Gift"` (ainda sem o ovo); o pedido `TakeEgg` só funciona perto do Ancião;
     - na luta, balões do Ancião dão as dicas: atacar e desviar; no atordoamento, domar (comida) ou finalizar (ouro);
     - no fim, uma fala sobre ouro e comida (se derrotou) ou sobre o Estábulo (se domou);
     - 3 passos no banner: 1/3 Ancião, 2/3 ovo, 3/3 primeiro Runan.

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
   - o nome Runan Tamers.
2. ~~Etapa 1 — limpeza~~ **feita em 17/12/2026, aguardando o dono testar:**
   - contra-ataque, precisão da magia e Carne ao derrotar removidos;
   - coleta desligada (`Config.Food.Forage.Enabled = false`);
   - Deserto e Vulcão fechados (as espécies deles não spawnam);
   - `Config/Later.luau`, fusão e apelidos de "energia" removidos;
   - 3 tamanhos (Small/Normal/Colossal) com migração de perfil v3 (Mini → Small, Giant → Colossal), coberta pelo SelfTest.
3. **Leitura do combate — feita em 17/12/2026, aguardando o dono testar** (pedido: "a gente só vê 2 bichos se batendo"):
   - poderes no servidor com carga (`SkillCast`), lançamento (`SkillLaunch`) e confirmação por contato (`SkillUsed`). A carga pode falhar (`SkillFizzled`). Os botes do selvagem substituem a perda passiva de vida da criatura;
   - na carga, a criatura recua com um pulinho, brilha pulsando, puxa partículas, acende um círculo no chão e mostra um balão com o nome do poder e uma barra de carga; tem som de grito e energia;
   - no golpe: o balão estoura, soco de FOV e hit-stop curto;
   - a HUD mostra "CARREGANDO PODER" e os botões tremem se o jogador apertar durante a carga.
4. **VFX melhores — feita em 17/12/2026, aguardando o dono testar:**
   - texturas do POLYGON Particle FX (Synty, comprado pelo dono) enviadas ao Roblox e usadas em `Juice.PFX`: impacto, onda de choque, chão rachando, círculo de carga;
   - seleção do VFX_PACK copiada para `ReplicatedStorage.Assets.VFX` (ainda não usada no código);
   - **conferir a licença da Synty** para uso em jogo Roblox antes de publicar. Os pacotes originais ficam fora do git (`temp/`).
5. **Ovo inicial — feito em 17/12/2026, aguardando o dono testar:**
   - o jogador novo tem um ovo reservado no altar do Jardim dos Ovos (só ele vê o dele), com brilho, círculo mágico e o prompt "Chocar";
   - a cena tem 10 s: faixas de cinema, HUD escondida, música abaixada, câmera orbitando, o ovo treme e racha cada vez mais, vaza luz que toma a cor da raridade, sobe, explode em cascas e revela a criatura com a aura da raridade e o cartão (nome, raridade, ★) e o botão "Bora!";
   - o tutorial ganhou o passo do ovo (1/4) antes de domar;
   - **decisões do dono:** chances do ovo (PROVISÓRIO: Comum 55, Incomum 28, Rara 12, Épica 4, Lendária 1) e se o Void (Secreta) fica fora do ovo inicial (hoje fica).
6. **Esquiva do Domador — feita em 17/12/2026, aguardando o dono testar:**
   - Ctrl esquerdo esquiva a qualquer hora, na exploração e na luta (em luta também B no controle e botão "Esquiva" no celular). Rola na direção em que o jogador anda; parado, recua. O Espaço continua sendo pulo. O cursor livre passou do Ctrl para o Alt (pedido do dono, 17/12/2026);
   - rolamento gerado com IA e recortado para ficar no lugar (o impulso é por física e respeita paredes). Animação publicada: `108721038221536`; fonte em `ServerStorage.Animations.DodgeRoll` e `assets/animations/DodgeRoll.rbxm`;
   - o servidor valida o cooldown e dá invencibilidade curta (`Config.Movement.Dodge`, PROVISÓRIO: 13 studs, 1,1 s em luta, 0,35 s de invencibilidade). Esquivar dentro do círculo no último instante mostra "Esquivou!" com brilho extra;
   - juice: fantasmas holográficos, poeira, vento, whoosh, soco de FOV e baque ao parar; botão com recarga na HUD ao lado da Faísca;
7. Tab abre o menu de ajustes; o "Resetar save" (só no Studio) pede confirmação.
8. **Vida do Domador — feita em 17/12/2026, aguardando o dono testar** (item 4 da lista acima):
   - o golpe em área do selvagem (círculo vermelho) agora acerta o Domador **e** a criatura em campo. Esquivar ou ficar fora do círculo evita os dois;
   - barra de vida do Domador embaixo, no centro (foto, nome, vida e rastro branco). Aparece em luta ou quando a vida não está cheia. Com 30% ou menos, a barra fica vermelha e a borda da tela pulsa;
   - a vida volta sozinha fora de luta, depois de alguns segundos sem tomar dano;
   - ao chegar a 0: animação de desmaio (gerada com IA, `94835687208936`), tela escurece com "Você desmaiou!" e o Gold perdido, e o Domador volta à cidade com a vida cheia. As criaturas ficam como estavam;
   - números em `Config.Tamer` (PROVISÓRIO): vida 100; dano do golpe por raridade 14/18/24/32/42/50 (×1,35 no golpe pesado, × poder do bioma); recuperação de 12% por segundo após 4 s; perde 10% do Gold; cena de 4,2 s;
   - **dono decide:** os números acima e se o Hospital cobra.
9. **Batalha e selvagens vivos — feito em 18/12/2026, aguardando o dono testar** (pedido do dono, lista de 18/12):
   - plateia: em luta, as 2 criaturas fora de campo assistem dos lados do Domador, viradas para a luta, torcendo (`Util/BattleLayout`);
   - troca de líder em luta: quem sai pula para a plateia; quem entra salta da plateia e solta o **ataque de entrada** da espécie (`Config.Skills.entranceFor`): Pancada Brotada, Esporos Surpresa, Terremoto de Raiz, Queda de Pedra, Golpe Ventania, Eclipse. Também na troca automática após desmaio. Recarga da troca: 8 s;
   - magia sem recarga (decisão do dono: o tempo de conjuração já limita; o MVP.md dizia "limitadas por cooldown");
   - golpe avisado do selvagem mira a criatura em campo em 70% das vezes (ela finca o pé no círculo; trocar a salva; dano ×0,6) e o Domador em 30%;
   - spawn: população entre 14 e 18 na Floresta, reposição em 3–6 s num ponto a 70+ studs de qualquer jogador;
   - IA dos selvagens (`WildAIService`, `Config.WildAI`): patrulha em volta de casa; **agressivos** (Bark, Grumble, Void) dão "!" e abrem a luta a 17 studs ("Emboscada!", 8 s de trégua após luta/portal); **passivos** (Mossy, Shroom, Sylvar) dão "!💦" e fogem em arrancadas;
   - **dono decide:** quem é agressivo/passivo e os números acima (todos PROVISÓRIO).
10. **Feedback de domar — feito em 19/12/2026, aguardando o dono testar** (pedido: "a captura tem que ser emocionante sem ser cansativa"):
   - no mundo, para todos: a criatura dá dois pulinhos com corações, gira encolhendo e vira uma bolinha de luz que voa até o Domador (`Lib/TameFx`; o servidor mantém o modelo por `Config.Capture.TameDuration`);
   - primeira vez da espécie (ou a primeira captura do tutorial): revelação completa (`UI/TameReveal.epic`), com fundo escuro, raios, "NOVA ESPÉCIE!", criatura 3D girando, nome, raridade/variante/tamanho, Força contando e o carimbo "Registrado no Bestiário". Fecha com um toque (depois de 1,1 s) ou sozinha em 4,6 s, e voa para o time;
   - espécie repetida: notificação compacta na lateral (`TameReveal.toast`) com retrato 3D, nome e "DOMADO!", em 2,8 s; clique abre Criaturas (a ficha ainda não existe). Rara ou com variante ganha brilho extra;
   - corrigido: a carta antiga sumia na hora (o fechamento da tela da captura desligava a tela da carta).
11. **Poderes novos — feito em 19/12/2026, aguardando o dono testar** (pedido: "toda batalha com todo monstro parece a mesma coisa"). O plano está em `docs/PODERES.md`:
   - 3 poderes por criatura, como pede o MVP: Q comum, R utilidade, F assinatura. No controle: X, RB, Y. As teclas são PROVISÓRIAS;
   - entregas novas: raio (Beam), erupção, maldição, chuva, zona, invocação e cura no tempo;
   - status no selvagem: veneno acumulável, lentidão, enraizar (interrompe o golpe avisado), vulnerável e marca (próximo poder crítico). Também dreno, cura do time e detonar o veneno;
   - os status aparecem como ícones em cima do nome do selvagem e com efeito no corpo, para todos;
   - kit próprio para Mossy, Shroom, Bark, Grumble, Sylvar, Void e Runebark. Deserto e Vulcão seguem com os poderes genéricos;
   - o golpe avisado na criatura corta o raio ("Raio cortado!");
   - faltam: selvagens usarem poderes (fase 3, decisão do dono), elementos e números finais.
   - troca de líder com impacto (pedido: "não tem impacto visual trocar o líder"):
     - faixa "VAI, NOME!";
     - saída visível de quem sai;
     - aterrissagem com peso;
     - 5 categorias de entrada (salto, meteoro, investida, brotar, fenda), cada uma com efeito do kit. Ver `docs/PODERES.md` §5.
12. **Elementos (fase 1) — feito em 19/12/2026, aguardando o dono testar.** Ver `docs/ELEMENTOS.md`.
   - Ciclo de 7: Abissal → Ígneo → Silvestre → Titânico → Arcano → Vazio → Astral. Os três últimos são raros.
   - Forte ×1,5 e fraco ×0,67 (PROVISÓRIO), em todo dano da luta, nos dois sentidos.
   - Na tela: ícone no nome, na barra do inimigo e nas cartas; seta ▲▼ de vantagem; dano colorido; "Super efetivo!"; etiqueta em Criaturas e na revelação.
   - Variantes elementais: item 15. Dois elementos ficam para depois do MVP.
13. **Boneco de treino — feito em 19/12/2026, aguardando o dono testar** (pedido do dono, ferramenta fora do MVP.md).
   - Fica numa arena própria na clareira a sudeste da praça, centro (138, −2905) (`World.Hub.TrainingYard`, montado no Studio; o boneco em si é gerado por `Lib/DummyFactory`). A arena foi aberta em 19/12/2026 a pedido do dono ("um lugar mais aberto, uma área só pra isso"): piso de areia com 40 studs de diâmetro, alvo no centro, cerca em anel com portal e postes de luz, feno, placa e as arquibancadas no fundo. Chega-se por um caminho de pedra que sai do calçamento da Mercadora (`TrainingGrounds.ArenaPath`).
   - **Arena refeita em 22/12/2026** (pedido do dono: "feia, simples, pequena, alturas sem sentido"): centro (136, −2912), areia de 63 de diâmetro com borda de pedra e runas no chão, cerca de 5,8 de altura, portão de 15 de altura (vão de 11,7; personagem tem 6,6) com placa, estandartes e lanternas, 6 postes de luz, bandeirolas, 2 pilares rúnicos, arquibancada com toldo, alvos, rack de armas, barris, caixotes e fardos. Montada por `tools/build_training_yard.luau` (reexecutável; peças reaproveitadas em `ServerStorage.Props`). Espantalho novo do Meshy (low poly facetado, asset 81464976965084) em `ServerStorage.Props.TrainingDummy`, usado por `DummyFactory` (o boneco de peças fica como reserva).
   - Um boneco só no mapa, mas cada jogador luta com a sua cópia (`Dummy_<UserId>`): vida e elemento próprios. Os outros veem os golpes, mas os números e o medidor são só seus.
   - Configurar (E) abre a escolha do elemento: os 7 ou "sem elemento". Cada carta mostra quem vence aquele elemento, e embaixo aparece o seu time com ▲ vantagem, ▼ desvantagem ou = neutro.
   - Em luta, ele não revida, não foge, não cai e não dá recompensa. Mostra o medidor: DPS, últimos 5 s, total, tempo, golpes, maior golpe, recorde e dano por fonte (golpe básico, cada poder, entrada, Faísca, veneno). Botões: Elemento, Zerar e Encerrar.
   - É um inimigo normal (decisão do dono, 19/12/2026): placa com barra de vida, barra da luta com a vida (2000, PROVISÓRIO), mesma reação ao golpe dos selvagens. Parado, não revida, e quando a vida esvazia ela enche de novo ("Vida infinita"). O extra é o medidor de DPS. Sem relógio de luta (ele não foge).
   - O elemento escolhido vale só nesta sessão (não é salvo).
15. **Variantes elementais — feito em 19/12/2026, aguardando o dono testar.** Ver `docs/ELEMENTOS.md` §Variantes.
   - As mutações saíram (save v5: criaturas mutadas voltam ao normal). A mesma espécie aparece em outro elemento, só onde faz sentido (`Config.Variants.Elemental`): 10 variantes nas 6 espécies da Floresta, menos o Runebark (miniboss).
   - Cada variante tem raridade, chance (PROVISÓRIO), textura própria e efeitos discretos conforme a espécie. A placa identifica a variante e o primeiro encontro próximo tem aviso sonoro.
16. **Níveis e XP das criaturas — feito em 19/12/2026, aguardando o dono testar** (exceção do dono ao MVP.md, registrada lá em §11 e §19b). Números em `Config/Levels` (PROVISÓRIO).
   - Selvagens nascem num nível sorteado na faixa do sub-bioma/bioma: Orvalho 1–5, Âmbar 5–11, Lua 10–17, Runebark 20; Deserto 15–25 e Vulcão 25–35 já reservados.
   - Nível maior = mais força (+4,5% por nível) e mais vida (+5% por nível), nos selvagens e no time.
   - Domada, a criatura vem no nível em que foi encontrada (save v6: as antigas começam no Nv. 1).
   - Vitória (derrotar ou domar) dá o mesmo XP a todo o time equipado; o XP cresce com a raridade e o nível do selvagem. O boneco de treino não dá XP (nunca é derrotado).
   - Visual: "Nv. X" na placa dos selvagens e dos companheiros, na barra da luta, nas cartas do time (com barra de XP animada e "SUBIU!") e no Estábulo (selo e barra); "+XP" sobre cada companheiro; ao subir, coluna dourada, estrelas, pulinho, som e um aviso só; o nível aparece na revelação da captura.
   - Teste: `Commands.devGrant({ Xp = 60 })` dá XP ao time (só no Studio).
   - Próximo: nível e XP do Domador (feito, item 17).
17. **Nível do Domador e árvore de habilidades — feito em 19/12/2026, aguardando o dono testar** (exceção do dono ao MVP.md, registrada em §6 e §19b). Números em `Config/Levels.Tamer` e `Config/Talents` (PROVISÓRIO).
   - XP: as mesmas vitórias que dão XP ao time (derrotar ou domar) dão o mesmo valor ao Domador. Nível máximo 30; cada nível dá 1 ponto.
   - Constelações do Domador redesenhadas em 20/12/2026. Cada ramo libera a segunda fileira com 2 pontos e a terceira com 5.
     - **Sobrevivência** reúne Vigor, Fôlego, Seiva Vital, Sangue Frio e Pele de Pedra.
     - **Exploração** reúne Vento nos Pés, Bolso Fundo, Estudo, Salto Longo e Segundo Fôlego.
     - **Magia** reúne Pulso Intenso, Brasa Viva, Sobrecarga, Maré Alta e Golpe de Graça.
   - Há 36 postos e 29 pontos disponíveis no nível máximo. Redistribuir é grátis fora de luta. Os pontos dos talentos removidos voltam a ficar livres ao carregar o perfil.
   - A tecla K ou o selo do Domador abre o mapa. Os caminhos acendem quando uma fileira é liberada.
   - Teste: `Commands.devGrant({ TamerXp = 200 })` (só no Studio).
18. **UI com imagens (arte gerada no GPT, estilo dos ícones de elemento) — feita em 19/12/2026, aguardando o dono testar.** Guia e prompts em `docs/UI_ARTE.md`.
   - Arte recortada por `tools/ui_slice.py`, montada em folhas por `tools/ui_atlas.py` (`assets/ui/final`), enviada ao Roblox; IDs em `Config/UiArt`. Código: `UI/Art.luau` (`Art.icon`, `Art.frame` 9-slice, `Art.bar`).
   - HUD reorganizado: placa do Domador no canto superior esquerdo (medalha de nível, barra de XP, Gold, comidas); botões redondos no canto superior direito (Árvore K, Ajustes Tab) com a dica da tecla.
   - Com a arte nova: botões (gemas coloridas), painéis (Estábulo, Mercado, Ajustes, Árvore), avisos (plaquinha colorida com ícone), dica do tutorial (medalha com o passo), cartas do time (moldura, barra de vida), barra do inimigo (moldura avermelhada; dourada no chefe), vida do Domador, deck de poderes, captura (painel e seletor de comida), prompts de interação, placas dos NPCs, cartas do Estábulo (gema de raridade, medalha de nível, faixa de variante) e árvore (medalhões dos talentos e emblemas dos ramos).
   - Comidas (lote 3) com arte desde 19/12/2026: HUD, Mercado, captura (seletor, arremesso, marcador) e favorita no Estábulo. Lote 6 (poderes) fica para depois.
   - Falta passar: ovo/revelação, boneco de treino, telas de portal e de desmaio (ainda no visual antigo, que combina).
19. **Montaria: Disco Rúnico — feito em 19/12/2026, aguardando o dono testar** (pedido do dono; registrado no MVP.md §19b). Números em `Config/Mount` (PROVISÓRIO).
   - Todo Domador tem e conjura a qualquer hora fora de luta: tecla Z, ↓ no direcional do controle ou o botão redondo no menu do HUD (canto direito). Apertar de novo dispensa.
   - Em cima do disco: velocidade 40 (andar = 20); Shift/L1 dá turbo de 52, com FOV e whoosh. A esquiva fica desligada no disco.
   - O servidor (`MountService`) decide quem está montado (atributo `Mounted`) e desmonta ao entrar em luta, desmaiar, viajar por portal ou trocar de personagem. Cenas (ovo, portal) também desmontam.
   - Visual (cliente, visto por todos): placa de vidro escuro, aro neon violeta, runas girando em cima e embaixo, halo, 3 cristais em órbita com rastro, coração de luz, faíscas caindo, rastro de vento nas bordas e selo rúnico no chão. Inclina nas curvas e levanta a frente com a velocidade. Conjurar: selo no chão que se abre, coluna de luz, o disco sobe e cresce com mola; dispensar: encolhe e estoura em faíscas. Zumbido que acompanha a velocidade.
   - O Domador surfa no disco. O corpo acompanha aceleração, curvas e saltos. O turbo alonga os rastros e acelera os cristais. A freada e o pouso geram ondas de energia. Conferir em multiplayer e no celular.
   - Depois (dono decide): outras montarias ou skins do disco.
20. **Colisões do mapa — feito em 19/12/2026, aguardando o dono testar** (pedido: "muita coisa sem colisão ou só parcial, tipo as árvores").
   - Causa: os construtores do mapa desligam a colisão das malhas e põem só um bloco fino no tronco; as raízes e o tronco largo eram atravessáveis, e nas Wildlands pedras, tocos, troncos caídos e penhascos não tinham colisão.
   - `tools/fit_colliders.luau` (rodar em Edit; pode repetir): mede o tronco de cada árvore com raios e cria um cilindro invisível (`RootHit`) com o raio real até a altura do corpo e 10 studs de altura (não dá para subir nem pular em cima). 712 das 995 árvores ganharam colisor; as outras já tinham um bom. Ex.: carvalho da cidade, raio 2,1 → 6,6.
   - Ligou a colisão de 480 objetos sólidos: pedras, tocos, troncos caídos, penhascos, postes, cercas, cristais e as rochas da rua dos portais (atributo `AutoSolid`).
   - Continuam atravessáveis: grama, arbustos, flores, plantas, taboas, musgo e as copas (a câmera não esbarra nas folhas).
   - Fica no place: **o dono precisa salvar**. Depois de reconstruir a Floresta, rodar o script de novo.
21. **PRÓXIMA TAREFA (pedido do dono, 19/12/2026): fusões e evoluções.** Decisões do dono (19/12/2026):
   - **Fusão = Ascensão do MVP.md §11:** 3 criaturas da mesma espécie e com as mesmas estrelas → a principal ganha +1 estrela (até 5★), as outras 2 são consumidas; a principal guarda tamanho, variante e Potencial. Dá para fazer já.
   - **Evolução:** 3 estágios por espécie (Filhote → Jovem → Adulto).
     - Evolui **sozinha** ao chegar no **Nv. 15** (Jovem) e no **Nv. 30** (Adulto).
     - O que muda: **modelo e tamanho**, com cena de evolução marcante. Atributos, habilidades e nome continuam iguais por enquanto.
     - O sistema fica pronto, mas **aguardando os modelos** de cada estágio que o dono vai subir: espécie sem modelo do próximo estágio não evolui (guarda o progresso e evolui quando o modelo chegar).
     - **Evolução FEITA (20/12/2026), aguardando teste do dono:** `Config/Evolution` (níveis 15/30, tamanho ×1,12/×1,25 PROVISÓRIO), save v11 (`Stage`), `TeamService.evolve` (ao subir de nível e ao entrar no jogo, se o modelo chegou), `EvolutionController` (cutscene sempre, pulável: câmera, tarjas, silhueta piscando entre as formas, clarão, faixa "EVOLUIU!"; espera a luta acabar; os outros veem brilho no mundo).
     - **Lote de modelos do dono (21/12/2026): INSTALADOS** (upload + `tools/install_creatures.luau`, place salvo v53), aguardando teste do dono. Ids no próprio instalador; alturas PROVISÓRIAS lá. 27 modelos em `assets/creatures/rigged/`: Bark/Mossy/Grumble/Shroom/Void `_Jovem` e `_Adulto`, `Sylvar_Jovem`, **Thorg** (novo modelo do chefe; instala como `Runebark`, Id da espécie não muda) e as 5 linhas novas completas: **Chime** (Arcano), **Dewy** (Abissal), **Eclipse** (Astral), **Loom** (Arcano), **Wick** (Ígneo), cada uma com Filhote/Jovem/Adulto. Os `Mossy_Jovem`/`Mossy_Adulto` antigos (assets 120291169707225 / 90171126827858) são substituídos e vão para `ServerStorage.CreatureBackup`.
     - **Revisão de ossos (21/12/2026, dono viu peças mexendo juntas):** 15 modelos refeitos e reinstalados (ids novos no instalador). Feitos: Mossy Jovem/Adulto (chifres iam com a árvore das costas), Grumble Jovem/Adulto, Shroom Adulto, Void Adulto, Eclipse (3 formas), Chime Jovem, Loom Adulto, Bark Adulto (garra soldada na raiz: `cut=` apaga os triângulos-ponte), Wick Jovem (pontas das garras presas ao corpo), Sylvar Jovem (casco cortado na divisão frente/trás), Dewy Jovem. Peças rígidas de propósito: manto do Loom Adulto, copa do Mossy Jovem/Adulto, anel do Eclipse Jovem, halo do Eclipse Adulto. **Teste automático:** `python tools/rig_check.py [Nome]` simula a pose (ângulos reais do `CreaturePose`) e lista as arestas que esticam; ponte entre dois ossos (ex.: `ArmL / FootL`) = bug. Esticar 10–25% no encontro osso/corpo é dobra normal.
     - **Galeria dos Runans (só Studio):** `Controllers/DevGalleryController`. Portal na praça da cidade (-31, -3000) leva a uma plataforma no céu com todos os `RiggedCreatures` por linha evolutiva, no ciclo anda/parado/golpe/defesa (o Thorg usa Crush e Quake). Nada disso existe no jogo publicado.
     - **5 linhas novas no jogo (dono, 21/12/2026: "fodase o MVP, se já temos os bichos, adicione-os"):** Dewy (Comum, Abissal), Wick (Ígneo), Chime (Épico, Arcano), Loom (Arcano) e Eclipse (Lendário, Astral), com elemento e comida das fichas. **Raridades revistas pelo dono em 21/12/2026** (ver MVP.md §21): Wick e Bloomback Incomuns, Sylvar Raro, Loom Épico (fica só nas zonas perigosas), Eclipse único Lendário selvagem (peso de Lendário nas zonas cortado à metade). Nascem na Floresta (temas em `ForestZones.Themes`; Lendário com peso baixo só em Desfiladeiro, Ruínas, Oco e Picos), têm kit Q/R/F + entrada (`Config/Skills`, só mecânicas que já existem), perfil de atributos, temperamento, textos do Bestiário e ícones (aliases em `UI/SkillGlyph`). Tudo PROVISÓRIO. Fora do ovo inicial.
     - **Qualidade de textura (teste no Bark, 21/12/2026):** `tools/meshy_bake.py` substitui o `meshy_decimate.py`: assa normal map (relevo do original) e rugosidade, normais sem costura, cor com supersampling, 12k/15k/18k tris. Os mapas sobem como Image e o `install_creatures.luau` liga no SurfaceAppearance (`MAPS`). Antigos em `ServerStorage.CreatureBackup.*_preBake`. Se o dono aprovar: refazer todos.
     - Formas mudam por estágio (ex.: Bark quadrúpede → bípede; Loom casulo flutuante → quadrúpede). `CreatureVisual` grava `PoseKey` (nome do modelo do estágio) e `Lib/CreaturePose` escolhe passo e voo por ele (`gait`/`flyers`). Voam: Void (todas), Eclipse (todas), Loom (só o casulo).
     - Fluxo de um modelo novo: GLB cru em `assets/creatures/<bicho>_e<N>.glb` → tabela em `tools/creature_batch.ps1` (e1 = espécie, e2 = `_Jovem`, e3 = `_Adulto`; alvo de triângulos 6k/7k/9k, chefe 10k) → `powershell -File tools/creature_batch.ps1 <arquivo>` → `python tools/rig_auto.py grid <Nome>` (prévia com grade em `temp/rig_preview`) → pivôs e regras em `SPECS` de `tools/rig_auto.py` → `python tools/rig_auto.py rig <Nome>` (gera o GLB rigado + prévia colorida por osso; conferir) → upload (Open Cloud, Model) → id e altura em `tools/install_creatures.luau` → rodar no Studio. Prévia rápida de GLB cru: `python tools/creature_preview.py <saida.png> <arquivos>`. Os modelos antigos (filhotes) seguem em `tools/rig_creatures.py`.
     - **Para liberar uma espécie:** pôr o modelo em `ReplicatedStorage.Assets.RiggedCreatures` com o nome `<Espécie>_Jovem` e `<Espécie>_Adulto` (ex.: `Mossy_Jovem`), com PrimaryPart. Skin de variante do estágio: `Shared/VariantSkins/<Espécie>_<Estágio>_<Elemento>` (opcional; sem ela, tinge).
   - **Fusão FEITA (19/12/2026), aguardando teste do dono:**
     - **Estrelas** (`Config/Stars`, schema v9): toda criatura tem 1–5★. Selvagens nascem 1–3★ (82/15/3%, PROVISÓRIO); cada ★ multiplica força e vida (×1 / 1,45 / 2,1 / 3,05 / 4,4), recompensa do selvagem e preço de venda. Selvagens e seguidores mostram ★ na plaquinha e uma aura que cresce com as estrelas (`Lib/StarFx`); inventário e luta também mostram.
     - **Santuário da Ascensão** (mapa, `Workspace.World.Hub.FusionSanctum`, perto do Jardim dos Ovos, montado por `tools/build_fusion_sanctum.luau`): círculo rúnico, altar, 2 pedestais, 6 obeliscos com cristais roxos flutuando, portal com placa e caminho com lampiões até o Jardim. **O dono precisa salvar o place.**
     - **Como funciona:** E no altar abre o "Altar da Ascensão". Você escolhe a principal e as 2 oferendas iguais se preenchem sozinhas (fora do time e de menor nível primeiro; dá para trocar). A inicial nunca vira oferenda. O painel mostra ★ antes → depois e a força nova. O servidor valida tudo (`FusionService`: perto do altar, fora de luta/captura, mesma espécie e ★, cooldown).
     - **Ritual em cena** (`FusionController`): as 3 aparecem no altar e nos pedestais, os canais acendem, raios ligam as oferendas à principal, elas sobem e se fundem nela, flash + coluna de luz + fanfarra, banner "ASCENSÃO!" com a estrela nova acendendo. Quem está perto vê o ritual no mundo, sem a cena.
     - Studio: `Commands.devGrant({ Creature = { Species = "Mossy", Stars = 2 } })` dá criaturas com estrelas para testar.
22. **Atributos e Potencial Natural — feito em 19/12/2026, aguardando o dono testar** (MVP §8 e §10; números PROVISÓRIOS em `Config/Attributes`):
   - HP/ATK/DEF/SPD saem da vida e da força de antes × perfil da espécie (ex.: Bark tanque e lento, Sylvar rápido e frágil) × Potencial.
   - ATK → dano do básico e dos poderes; HP → vida; DEF → divide o dano recebido; SPD → intervalo do básico, recarga dos poderes e passo do seguidor (limitado entre 0,6 e 1,5).
   - PWR = ATK × SPD × 3 + HP × DEF × 0,3 (PROVISÓRIO).
   - Potencial: sorteio por atributo ao entrar na coleção (save v10; as antigas ganham um agora), imutável e preservado na fusão. Notas D/C/B/A/S/S+; o efeito cresce com as estrelas (±6% no 1★ até ±16% no 5★).
   - Estábulo: "PWR n" + nota geral; fileira HP/ATK/DEF/SPD com o valor na cor da nota daquele atributo. A prévia da fusão mostra PWR antes → depois.
   - Falta: ficha completa da criatura (item próprio), PWR do selvagem antes de domar e portais por PWR.
23. **Spawns por sub-bioma — feito em 20/12/2026, não testado (dono pediu sem teste)** (pedido: "a maioria dos locais a gente não acha bicho, nem os normais e muito menos variantes"):
   - Causa: só havia 72 pontos (24 por zona interna: Orvalho, Âmbar, Lua) perto da entrada; as 8 regiões externas (Cachoeiras, Pântano, Jardim, Cogumelos, Desfiladeiro, Ruínas, Oco, Picos) não tinham habitat nem pontos; população 14–18 no mapa todo.
   - Agora as 8 regiões externas são habitats (`Config/ForestZones`), com níveis próprios (`Config/Levels`, 6–20) e o servidor gera até 170 pontos nelas ao abrir (`Config.Biomes.Forest.Area`, `OuterOnly`: os 72 do mapa continuam nas zonas internas), cada um com até 2 pontos satélite. População 70–80 (~6 por região externa).
   - Grupos (`Config.Biomes.Forest.Pack`): 45% de chance de o Runan nascer com 1–2 da mesma espécie nos pontos vizinhos (até 26 studs).
   - Conferir desempenho do servidor com 80 selvagens (IA) no Play.
   - Tema por sub-bioma (`ForestZones.Themes`): `Favors` puxa espécies (ex.: Cogumelos = Shroom, Desfiladeiro/Picos = Grumble, Jardim = Sylvar, Cachoeiras/Pântano = Mossy) e `Elements` puxa variantes (Cachoeiras = Abissal, Desfiladeiro = Ígneo/Titânico, Oco = Vazio, Picos = Astral...).
   - Variantes mais comuns longe da entrada (`VariantBoost`: 1 no Orvalho até 2,6 no Oco e nos Picos). Todos os números PROVISÓRIOS.
   - Conferir no Play: Runans espalhados pelas regiões externas, nenhum dentro de água, de pedra ou de casa.
   - **Para o futuro (anotado a pedido do dono, ainda não entra):** um requisito ou ritual a mais para evoluir. Ideia já escolhida para o item: **Essência do elemento** (uma por elemento, a criatura usa a do próprio elemento), obtida como **drop raro de selvagens**. Também foi cogitado evoluir por botão na ficha/Estábulo ou num altar na cidade.
24. **Execução vira Essência (20/12/2026), aguardando teste do dono:** `Lib/EssenceFx` (clarão, o Runan flutua, treme e se desfaz em bolinhas de luz na cor do elemento, que voam até quem venceu); o contador do HUD sobe a cada bolinha absorvida. Moeda renomeada para Essência (textos PT/EN, cor `Theme.Essence`, ícone `UiArt.Icons.Essence`, desenhado por `tools/essence_icon.py`). Campo interno segue `Gold`.
25. **Vida no cenário (começado pelo GPT, terminado em 20/12/2026):** `AmbienceController` (borboletas, vagalumes e pétalas perto do jogador, por região), ilhas flutuantes e balão no horizonte (`ReplicatedStorage.Assets.RunanSky`, gerados no Studio), nuvens do terreno e vento global. Falta marcar canteiros com a tag `RunanFlowers` para as borboletas pousarem neles.
26. **Bestiário com Formas (20/12/2026), aguardando teste do dono:** cada espécie tem a fileira "Formas" (Normal, variantes elementais de `Config.Variants` e estágios Jovem/Adulto). Descoberta em cor; não descoberta em silhueta "?"; estágio sem modelo aparece trancado "Em breve" e fora da contagem. Clicar numa forma troca o modelo grande. Contador "x/y descobertas", estrela na lista quando a espécie está completa, aviso "Nova forma registrada". Estágios vistos ficam em `Bestiary[esp].Stages` (marcados ao evoluir e preenchidos ao carregar).
27. **Favoritos (20/12/2026), aguardando teste do dono:** estrela em cada carta do Estábulo e na ficha; filtro "★ Favoritos"; favoritos aparecem primeiro. Favorito não vende nem vira oferenda de fusão (`rec.Favorite`, remote `Favorite`).
28. **Ajuda de mira (20/12/2026), aguardando teste do dono:** "trapacinha" leve para crianças. Mira perto do bicho (silhueta + margem em pixels) → a magia entorta até a beirada do corpo, não o centro; longe, nada muda. Celular com zona maior. Só cliente (o servidor já confere a linha). Números em `Config.Combat.Spell.AimAssist` (PROVISÓRIO).
29. **NPCs com personalidade (20/12/2026):** Mel joga maçã; Bento com Mossy dormindo ("z", acorda num pulo); Lyra levita sobre círculo mágico com runas orbitando; Oren com runa-cristal "bichinho" (parte `RuneCrystal` com atributo `Familiar`). Todos piscam, sorriem, falam em balão com a boca mexendo. **Voz 8-bit** nas falas (som próprio `tools/voice_blip.py`, asset 103160271338187), com tom por NPC (`DialogueController` VOICES). Modelos novos gerados pelo gerador de avatar do Roblox.
30. **Foco na luta (21/12/2026), aguardando teste do dono** (pedido: "ainda é confuso, não dá pra entender o que tá acontecendo"):
   - reservas (`Lib/BenchOrbs`) encolhem com flash e espiral até virar orbes na cor do elemento, com rastro, partículas próprias e brilho reduzido perto da câmera. Desmaiados ficam cinza e sem pulso. Na troca e no pouso, o corpo cresce com impulso sobre o anel. Recolher usa `DodgeWhoosh` e liberar usa `Sparkle`, com variação de tom. O cliente corrige o pivô dos seguidores procedurais e ignora a cerca do treino ao medir o piso.
   - placa do selvagem comum e do boneco (`UI/EnemyPlate`) com arte Panel e BarFrame, nome, nível, vida, relógio e tempo da luta. O trecho perdido pisca antes do rastro recuar. A marca segue o limite de domar e a borda dourada pulsa enquanto o servidor indica `Stunned`. Etiquetas entram e saem animadas, com barra de duração pelo relógio do servidor ou contagem de veneno. `PowerFx` mantém os efeitos no corpo sem sobrepor os ícones à placa. Chefe continua com a barra no topo.
   - conferido no Studio com Ember, Mossy e Quartz, trocas 2/3, dano no boneco, Mossy selvagem em ponto de domar, simulador de iPhone 11 e pouso medido no piso. Prints em `prints-combate/`. Sem mudanças de regra ou servidor. Ainda há avisos de carregamento de assets no Studio (`203785492` e `82489493605764`).
   - as cargas de reação (antes do estado) não aparecem: o servidor não as replica.
35. **Visual anime + dia e noite (22/12/2026), aguardando teste do dono:**
   - **visual anime** (`Controllers/VisualStyleController`): cores vivas, sombra recortada, materiais foscos, desfoque só no fundo distante. Sem contorno (testado e recusado). O Lighting salvo no place não muda; os valores originais estão em `ORIGINAL` no controller.
   - **mouse:** padrão do Roblox (cursor solto, botão direito gira). "Câmera segue o mouse" no Tab liga o jeito antigo. Chave salva `MouseLock` (a antiga `MouseLook` é apagada ao carregar).
   - **relógio** (`Shared/Util/WorldClock`): hora calculada de `workspace:GetServerTimeNow()`, igual para todos os servidores e mapas, sem rede. Noite das 19h às 5h. A noite dura menos que o dia (dono): 14 min de dia + 6 min de noite, com o relógio correndo mais rápido à noite (`Config/DayNight`, PROVISÓRIO).
   - **visual do horário** (`Controllers/DayNightController`): camada por cima do anime, com pontos-chave de amanhecer, dia, fim de tarde dourado, crepúsculo e noite. Os lampiões do mapa (`Lamp`, `ArenaLamp`, `Lamp1L`…) acendem um por um às 18h e apagam às 6h20. Faixa "A noite caiu" / "Amanheceu" na virada, com som.
   - **spawn** (`SpawnService`): espécie fora do horário não nasce, e a raridade sem candidata cai para a de baixo. Selvagem livre fora do horário vai embora quando não tem jogador a 70 studs (estado novo `Left`). Em luta, fica até acabar. Aprovado pelo dono (22/12/2026): noite = Wick, Loom, Eclipse; dia = Bloomback, Sylvar; o resto a qualquer hora (Void também). De dia não há Lendário selvagem.
   - **teste no Studio:** Tab → "Hora do mundo (Studio)" pula para amanhecer, dia, pôr do sol e noite (`DevGrant { Clock = h }`).
   - **pendente do dono:** testar e aprovar a duração (14 + 6 min).
36. **Floresta mais habitada (22/12/2026), aguardando teste do dono** (pedido: "tem áreas com alguns bichos e áreas completamente vazias"):
   - Medido no Play: 86 Runans para ~1,75 milhão de studs² de habitat (1 a cada ~20 mil studs², ~140 studs entre um e outro). Pontos desiguais: Picos 20, Desfiladeiro 28, Pântano 65 (o sorteio era no mapa todo e morro/água descartavam).
   - Agora ~200 Runans (`Config.Biomes.Forest.Population` 190–198). `ForestZones.Share` = quantos vivem em cada região, proporcional à área: Orvalho 18, Âmbar 10, Lua 10, Cachoeiras/Pântano/Jardim 21, Cogumelos 22, Desfiladeiro/Oco/Picos 20, Ruínas 15. PROVISÓRIO.
   - Pontos gerados **por região** (3 por Runan da cota, `Area.PointsPerRunan`), inclusive Orvalho/Âmbar/Lua, somados aos 72 do mapa. Ponto com peça sólida no lugar (casa, pedra, cerca) é descartado. Região sem chão plano suficiente avisa no Output.
   - LOD no cliente (`WorldFxController`): a pose do selvagem roda todo frame até 110 studs da câmera, 10×/s até 260 e 4×/s além disso. Em luta, sempre todo frame.
37. **Entrada da Floresta no canto, perigo pela distância (22/12/2026), aguardando teste do dono** (pedido: "o jogador spawna no meio de tudo e não dá pra saber que direção tem que ir"; "semi-linear: tudo em volta do spawn é fraco e vai ficando difícil se afastando, pra qualquer direção"):
   - Portal movido para a borda sul (X 0, Z −484), de costas para o paredão. Clareira aplainada, lampiões, trilha nova até o anel. O acampamento antigo está em `ServerStorage.Archive.CampBeforeSouth`.
   - As paisagens ficaram onde estavam; níveis, perigo, raridade, estrelas e variantes foram refeitos em degraus pela distância do portal (tabela em `docs/FLORESTA.md`). Começo seguro agora é o Bosque das Cerejeiras (`WildTricks.OffZones`).
   - Placas de direção (`RegionSignController` + `Decor.Signs`) e coluna de luz no Coração das Raízes, visível do portal (`Decor.CrownBeacon`).
   - Tutorial: na Floresta, aponta logo o Runan mais perto.
   - Selvagem não para mais dentro de tronco/pedra na patrulha (`WildAIService.walkable` confere espaço para o corpo); pontos do mapa ocupados por peça sólida são descartados ao abrir.
   - Conferido no Play: 193 Runans nas cotas, níveis em degrau, nenhum na água nem dentro de peça; letreiro, placas (PT) e coluna de luz na altura do jogador.
   - Placas: texto entalhado na madeira (sulco escuro + borda clara, fonte Fondamento, reage à luz), ponta da seta pintada na cor do perigo.
   - **Pendente do dono:** testar e **salvar o place** no Studio (o mapa mudou no Studio).
38. **Sombras demorando ~10 s ao chegar na Floresta (22/12/2026), aguardando teste do dono:**
   - Causa provável: o relógio do dia mudava o sol a cada 0,1 s e o mapa de sombras do Roblox, que se refaz aos poucos, nunca terminava depois do salto do portal. Agora o sol anda em degraus de 0,1 h (`DayNightController`, `SUN_STEP`); o resto da luz continua suave.
   - Também: `StreamingMinRadius` 64 → 160 (no place) e o portal espera a cena até 150 studs (`Config.Portal.CoreRadius/AssetRadius`), incluindo `Wildlands` na varredura.
   - Conferido no Play ao meio-dia: sombras já presentes na chegada do portal (2 viagens Hub → Floresta). No fim de tarde o chão fica todo na sombra por causa do sol baixo, não por carregamento.
39. **Floresta com mais vida e coerente com o chão (22/12/2026), aguardando teste do dono** (pedido: "pouca variedade... pedras pequenas, normais, grandes, gigantes"; "tudo tem que fazer sentido: árvore em cima de pedra não"):
   - `tools/fit_ground.luau`: árvore em pedra com chão suave ganhou bolsão de solo (só o material do terreno muda, copiando o chão vizinho: 112); árvore em penhasco/água (81), planta (216) e toco (16) em pedra saíram para `ServerStorage.Archive.GroundFit`.
   - `tools/dress_variety.luau` (refaz `Decor.Variety` do zero): ~12,5 mil peças da biblioteca em escalas diferentes — seixos, pedras pequenas/médias/grandes/gigantes, cogumelos (pequenos, médios, gigantes no Jardim dos Cogumelos), flores, arbustos, troncos caídos, tocos, capim seco, folhas. Mistura por região (PROVISÓRIO) e por chão: pedra só recebe pedras; flor/arbusto só em grama; cogumelo/toco em solo. Longe das trilhas, da praça do portal e da arena.
   - Nada flutuando (conferido peça a peça: 0); pedra grande colide, o resto não; sombra só em peças ≥ 4 studs.
   - O "hat" da biblioteca é um chapéu de palha: não usar como cogumelo.
40. **Retorno à cidade (22/12/2026), aguardando teste do dono** (pedido: "como o retorno do LoL: uns 5 s canalizando, vira essência aos poucos, vai pro céu, tela preta e reaparece no centro da cidade"):
   - Botão no menu do HUD (tecla **H**, **L3** no controle; some na cidade). `RecallService` (servidor) + `RecallController` (visual de todos) + `Config.Recall` (tempos PROVISÓRIOS).
   - 5 s parado: círculo rúnico gira no chão, fiapos sobem, o corpo vira essência dos pés para cima, barra "Voltando para a cidade". Andar, tomar dano, entrar em luta/captura ou montar cancela ("Retorno interrompido").
   - Depois: clarão, esfera de essência sobe ao céu, a tela escurece devagar (viagem do `PortalService.recall`, sem véu) e a essência desce no círculo rúnico da praça (`World.Hub.Plaza.RecallPoint`, criado no Studio), com o corpo se refazendo.
   - Conferido no Play: viagem completa Floresta → praça, cancelamento por deslocamento, corpo/câmera/luzes restaurados, sem sobras.
   - Viagem (portal e retorno) não devolve mais a câmera presa em Scriptable.
   - **Pendente do dono:** testar, **salvar o place** (marcador `RecallPoint`) e gerar o ícone do botão (prompt em `docs/UI_ARTE.md`, lote 10; hoje usa o ícone "Sparkle").
14. Depois, uma etapa por vez, nas mecânicas que mudaram (lista acima): Hospital (itens 8, 9 e 21), depois início por ataque e o resto.

## Notas técnicas para a próxima sessão
- Rojo: `~/.rokit/bin/rojo.exe serve default.project.json` (porta 34872). Ao abrir outro place no Studio, o dono precisa clicar em Connect de novo.
- MCP do Studio: `list_roblox_studios` para pegar o id. `close_place`/`open_place` trocam de place. Captura de tela só funciona com o Studio visível.
- Chat desligado (TextChatService). `Terrain.Decoration` desligado.
- Teleporte entre places só funciona publicado: `Config.Worlds` já tem os PlaceIds, mas hoje os destinos são locais.

34. **Laboratório de Fusão (gacha) (20/12/2026), aguardando teste do dono:**
   - Prédio `Workspace.World.Hub.Lab` (centro 155,-3000; frente para oeste), com câmara, cápsulas A/B e console (tag `FusionLab`). Caminho de pedra do largo até a porta. Árvores e plantas retiradas em `ServerStorage.HubBackup_20Dec.LabSite`.
   - `LabService` (remote `LabFuse`) + `Config/Lab` (odds, custos, pool, PROVISÓRIO). Perfil novo: `Materials.Core` (Núcleo Rúnico) e `Fusions` (espécie → vezes que saiu de fusão). Teste: `Commands.devGrant({Cores = 3})`.
   - `LabController`: painel (cápsulas, lista, chances, custo, confirmação) e cutscene pulável.
   - **ANTES DO LANÇAMENTO (dono):** mais espécies; decidir quais saem de fusão; espécies exclusivas de fusão (`Lab.FusionOnly`). Se o Núcleo for vendido por Robux: PolicyService + odds visíveis.
33. **HUD: PWR do Time + estrelas (20/12/2026), aguardando teste do dono:**
   - Selo "PWR do Time" sobre as cartas do time (`BattleController`), com contagem animada, verde quando sobe e vermelho quando cai. Selo de estrelas (ícone `XpStar` + número) em cada carta, com pop quando sobe.
   - PWR do time = soma do PWR de cada Runan (`Formulas.teamPower`), o mesmo número do Estábulo. Agora é o requisito dos portais (`PortalService`). `Config/Worlds.Required`: Deserto 1500, Vulcão 4500 (PROVISÓRIO; eram 30/90 na escala antiga de força). `TeamService.snapshot` manda `Stars` e `Pwr`.
32. **Reações Elementais (20/12/2026), mecânica pronta; visual com o GPT, aguardando teste do dono:**
   - `Config/Reactions` (estados por elemento, cargas, reações, PROVISÓRIO). Lógica em `CombatService` (`react`, `hold`): golpe básico (0,34 carga), poder do Runan (1 por poder) e magias (`Defs.Charges`). Queima nova com tick; Molhado, Eletrizado (+10% dano) e Congelado novos; Raiz, Veneno, Lento e Vulnerável reaproveitados.
   - Fx: `Reaction {SpawnId, UserId, Id, Element, Damage?, Resisted?, Stacks?}`, `ElementState {SpawnId, UserId, State, Element}`, `StatusTick Kind="Burn"`. Atributos no modelo: `StBurn`, `StWet`, `StShock`, `StFrozen`.
   - Magias novas: Vinhas (Silvestre, enraíza na hora) e Faísca (Arcano, barata). Entram por fragmentos.
31. **Grimório: Fragmentos + Maestria (20/12/2026), mecânica pronta; visual com o GPT, aguardando teste do dono:**
   - Fragmentos: `SpellBookService.rollShard` na vitória (`CombatService.defeat`) e na domação (`CaptureService`). Fx `ShardFound {Id, Have, Need, Position}`. Lyra só decifra com os fragmentos completos (`TamerMagic`, remote `Grimoire` slot 0).
   - Maestria: +1 uso por magia lançada em luta, Pulso +0,25 por acerto (`SpellBookService.addXp`). Fx `MasteryUp {Id, Level, Form}`. Força (níveis 2/4) e formas (3/5) aplicadas em `TamerMagic` e no dano do Pulso. O fx `TamerMagic` leva `Mastery` (nível) para o visual mudar de forma.
   - Números em `Config/Spells` (`Shards`, `Mastery`, PROVISÓRIO). Grimório mostra fragmentos, dica de onde caem, maestria e próxima forma.
30. **Hospital + vida salva (20/12/2026), aguardando teste do dono (itens 8, 9, 21 e 23):**
   - Vida salva no perfil (`rec.Hp`, fração; nil = cheia). Desmaiada (0) não regenera; só as vivas regeneram. Time todo desmaiado: não começa luta (`n.teamDown`), cartão "Time desmaiado!" + trilha e marcador até o Hospital (`HospitalController`).
   - Hospital no fim da avenida norte (atrás da fonte): prédio próprio, 3 cápsulas (tag `HealPod`, sem NPC). Usar cura TODAS as criaturas (desmaiadas e com pouca vida). Servidor: `HospitalService` + remote `Heal` (tag, distância, luta, recarga). Config `Config/Hospital` (grátis, PROVISÓRIO). Teste: `Commands.devGrant({TeamHp = 0})`.
   - Estradas da cidade refeitas: pintura de terreno sem mudar a altura (Pavimento nas avenidas, Tijolo no mercado, Pedra na vila, Terra com pedregulhos nas trilhas). Peças antigas e árvores retiradas em `ServerStorage.HubBackup_20Dec`.
   - NPCs: Mel, Bento, Lyra e Oren com avatares novos gerados por IA (antigos em `ServerStorage.HubBackup_20Dec.OldNPCs`). Lyra manteve pedestais/livros/runas; Oren ficou com o `RuneCrystal` flutuante (`Familiar`), sem o cajado.
   - Corrigido: som de "pronto" tocando todo frame no slot de magia vazio (`UI/SpecialDeck`), era o "chiado".
   - "Vender" do Estábulo virou **"Transmutar"** (vira essência).

## ⚠️ Antes de lançar

- Desligar `DevResetLive` em `src/shared/Config/Data.luau` (põe `false`). Hoje ele libera o botão "Zerar progresso" nas Configurações do jogo publicado, só para o dono do place.
- Junto com isso, apagar `ResetController.luau` (Cristal do Recomeço, na praça) e tirá-lo do `Main.client.luau`.
