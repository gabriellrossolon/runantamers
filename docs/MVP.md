# MVP

> Documento do dono (recebido em 17/12/2026). **Escopo do MVP congelado.** Texto original abaixo, sem alterações de conteúdo.

# Runan Tamers — MVP

## 1. Objetivo

Entregar uma experiência completa de combate, domesticação, coleção e ascensão de criaturas, com progressão persistente e suporte para PC e celular.

Preservar os sistemas já implementados e funcionais, realizando melhorias quando necessário.

## 2. Mundo

- Cidade Central dos Domadores.
- Florestas Sussurrantes como único bioma inicial.
- **Exceção do dono (22/12/2026): ciclo de dia e noite entra no MVP.** Horário único para todos (relógio do servidor), igual em todos os mapas. Algumas espécies só aparecem de dia ou só à noite. Números e lista de espécies em `Config/DayNight` (PROVISÓRIO). A lanterna do Domador é outra entrega.
- Portais para acesso aos mundos.
- Comerciantes.
- Estábulo.
- Hospital.

## 3. Criaturas

- Seis espécies iniciais.
- Variantes elementais selecionadas.
- Três tamanhos: Pequeno, Normal e Colosso.
- Diferentes raridades.
- Sistema de uma a cinco estrelas.
- Criaturas selvagens podem aparecer com até três estrelas.

## 4. Equipe

- Até três criaturas acompanhando o Domador.
- Seleção de uma criatura líder.
- Uma criatura ativa por batalha.
- Troca manual durante o combate.
- Substituição automática quando a criatura ativa for derrotada.

## 5. Combate

- Combate individual em tempo real.
- Ataques básicos automáticos.
- Três habilidades especiais por criatura.
- Ativação manual das habilidades.
- Fuga por afastamento.
- Recompensas em Gold após derrotar criaturas selvagens.
- Outros jogadores não podem interferir na batalha.

## 6. Domador

- Possui vida própria.
- Pode receber dano durante batalhas.
- Uma magia equipada por vez.
- Magias limitadas por cooldown, sem consumo de mana.
- **Grimório (dono, 20/12/2026): Fragmentos + Maestria entram no MVP.** Magias não se compram nem se aprendem de graça: cada vitória (derrotar ou domar) pode soltar um fragmento de runa de uma magia ainda não aprendida (o elemento do Runan vencido puxa a magia daquele elemento; o chefe sempre solta). Com todos os fragmentos (3 nas comuns, 5 na rara), a Lyra decifra a magia. O Pulso continua grátis. Cada magia sobe de Maestria 1 a 5 só de ser usada em luta: níveis 2 e 4 dão força, 3 e 5 mudam a forma. Números em `Config/Spells` (PROVISÓRIO).
- **Reações Elementais (dono, 20/12/2026): exceção no MVP.** Golpes com elemento (Runan, poder ou magia) dão cargas no selvagem; com 3 cargas ele ganha o estado do elemento (Queimando, Molhado, Enraizado, Eletrizado, Envenenado, Gélido, Rachado). Um elemento certo num alvo com estado dispara uma reação (Eletrocutar, Raiz em Chamas, Vapor, Congelar, Estilhaçar, Combustão Tóxica, Murchar) e consome o estado. Só nos selvagens/boneco; o chefe resiste a prender e congelar. Magias novas: Vinhas (Silvestre) e Faísca (Arcano), por fragmentos. Números em `Config/Reactions` (PROVISÓRIO).
- **Laboratório de Fusão (dono, 20/12/2026): exceção no MVP.** Prédio novo na cidade (leste, atrás do Mercado). Gacha de fusão: 2 Runans de Nv. 15+ entram nas cápsulas e somem; nasce 1 Runan sorteado (raridade pelas chances da raridade mais alta dos pais, mostradas na tela; espécie do mesmo elemento pesa mais). Custo: essência + 1 Núcleo Rúnico (cai do chefe e, às vezes, de Runans raros). Cutscene própria, pulável. O Bestiário marca as espécies que saíram de fusão. Antes do lançamento: mais espécies e espécies exclusivas de fusão (a decidir). Números em `Config/Lab` (PROVISÓRIO).
- Retorno à cidade ao morrer.
- **Retorno à cidade a qualquer hora (dono, 22/12/2026): exceção no MVP.** Botão/tecla H: 5 s canalizando parado (andar, dano ou luta cancela), vira essência, sobe ao céu e reaparece no círculo rúnico da praça. Números em `Config/Recall` (PROVISÓRIO).
- Perda parcial de Gold ao morrer.
- ~~Sem sistema de níveis ou XP no MVP.~~ **Exceção do dono (19/12/2026): nível, XP e árvore de habilidades do Domador entram no MVP.** O XP vem das mesmas vitórias do time. Cada nível dá 1 ponto nas constelações de Sobrevivência, Exploração e Magia. Desde 20/12/2026, todos os talentos afetam apenas o Domador. Números em `Config/Levels` e `Config/Talents` (PROVISÓRIO).

## 7. Domesticação

- Derrotar a criatura selvagem antes de tentar domesticá-la.
- Oferecer alimentos.
- Preferências alimentares por espécie.
- Raridade dos alimentos influencia a domesticação.
- Minigame interativo já implementado.
- Quantidade de tentativas conforme a dificuldade.
- Animação de fuga em caso de falha definitiva.
- Animação de domesticação dentro do jogo.
- Notificação compacta na HUD após a captura.
- Possibilidade de abrir a ficha completa da criatura pela notificação.

## 8. Atributos

Cada criatura possui quatro atributos básicos:

- Vida (HP).
- Ataque (ATK).
- Defesa (DEF).
- Velocidade (SPD).

A velocidade influencia a movimentação, o intervalo entre ataques básicos e os cooldowns das habilidades.

O PWR representa o poder da criatura, calculado a partir de seus atributos.

## 9. Afinidades elementais

- Silvestre.
- Ígneo.
- Abissal.
- Titânico.
- Astral.
- Vazio.
- Arcano.

Cada elemento possui uma vantagem, uma fraqueza e cinco relações neutras.

As relações e os multiplicadores serão definidos posteriormente.

## 10. Potencial Natural

- Pequena variação individual nos atributos das criaturas.
- Classificações D, C, B, A, S e S+.
- Classificação individual por atributo.
- Classificação geral da criatura.
- Influência progressiva conforme a quantidade de estrelas.
- Revelado após a domesticação.
- Preservado durante a ascensão.
- Imutável no MVP.

## 11. Ascensão

- Nome no jogo (dono, 20/12/2026): **Ascender** / Santuário da Ascensão. "Fusão" fica reservado para outra mecânica futura (o código ainda usa "fuse" internamente).
- Combinar três criaturas da mesma espécie e quantidade de estrelas.
- A criatura principal recebe uma estrela adicional.
- As outras duas criaturas são consumidas.
- A criatura principal preserva seu tamanho, variante elemental e Potencial Natural.
- Limite de cinco estrelas.
- Quatro e cinco estrelas são obtidas exclusivamente por ascensão.
- Efeitos visuais progressivos conforme as estrelas.
- Sem evolução física no MVP.
- **Exceção do dono (19/12/2026): níveis e XP das criaturas entram no MVP.** Selvagens nascem num nível da faixa do bioma/sub-bioma, a criatura domada vem nesse nível, e cada vitória (derrotar ou domar) dá XP igual a todo o time equipado. Nível maior = mais força e vida. Números em `Config/Levels` (PROVISÓRIO).

## 12. Coleção e bestiário

- Estábulo para armazenar e gerenciar criaturas.
- Capacidade fixa de armazenamento.
- Bestiário com registro das espécies domesticadas.
- Informações completas da espécie desbloqueadas após a primeira captura.
- Venda de criaturas para NPCs.
- ~~Liberação de criaturas na natureza sem recompensa.~~ **Fora do MVP (dono, 20/12/2026):** sem sentido; para se desfazer de um Runan, ele vira essência (botão **Transmutar** do Estábulo; antes chamado Vender — dono, 20/12/2026: não é venda, é transformar em essência).

## 13. Economia

- Gold como moeda principal.
- Gold obtido ao derrotar e vender criaturas.
- Comerciantes de alimentos.
- ~~Aquisição de magias básicas.~~ Magias vêm de fragmentos (seção 6), não de compra.
- Compra de recursos disponíveis no MVP.

## 14. Hospital e recuperação

- Criaturas vivas regeneram vida passivamente.
- Criaturas derrotadas precisam ser levadas ao hospital.
- Caso todas as criaturas sejam derrotadas, o Domador não poderá iniciar novas batalhas até recuperar sua equipe.

## 15. Gacha

- Ovo universal.
- Acesso gratuito e pago.
- Criatura inicial gratuita.
- Animação de eclosão.
- Efeitos visuais conforme a raridade.
- Criaturas obtidas em ovos possuem uma estrela.
- Ovos gratuitos obtidos por drops raros e marcos de progressão.
- **Rework dos Ovos (dono, 22/12/2026): exceção no MVP.** Ovos viram mecânica recorrente:
  - 10 tipos: Inicial (tutorial, 10 s), universais (Floresta, Rúnico, Ancestral, Astral, Arcano) e elementais (Silvestre, Ígneo, Abissal, Titânico; espécies + variantes daquele elemento). Cada um com visual próprio (Meshy), raridade, tempo, conjunto e chances. O chefe (Runebark) fica fora de todos.
  - Incubadoras físicas no Incubatório Rúnico, atrás do Jardim dos Ovos: todos veem as mesmas 4, cada um vê só os próprios ovos. A 1ª vem liberada; as outras liberam com nível do Domador + Essência.
  - O tempo corre offline e não há prazo para chocar. Bolsa de ovos (máx. 30) no HUD.
  - Fontes grátis: loja da Mel (Essência); o chefe pode soltar (não garantido); selvagem solta raramente; ninhos na Floresta já existem ao entrar, em lugares sorteados (nunca fixos) e com tempo de volta.
  - Nasce Nv. 1, 1★, estágio 1; tamanho, variante e Potencial Natural sorteados no servidor.
  - Cena de eclosão curta com Pular; completa no 1º ovo de cada tipo, no inicial e para Épico+.
  - Tela "Chances" em todo ovo (% por raridade, chance de variante, lista do que pode nascer).
  - Robux fica para depois, com regras do Roblox (chances visíveis, PolicyService).
  - Números em `Config/Eggs` (PROVISÓRIO).

## 16. Monetização

- Gacha pago.
- Pacotes de Gold.
- Pacote inicial contendo Gold, passes de gacha e uma criatura lendária exclusiva do pacote.
- A lendária inicial deve ser vantajosa no começo, mas superável durante a progressão.
- Monetização em conformidade com as regras do Roblox.

## 17. Tutorial

- Objetivos introdutórios simples.
- Setas indicando locais e objetivos.
- Feedback visual de conclusão.
- Introdução ao combate, domesticação, gerenciamento da equipe e ascensão.
- Evitar interrupções excessivas na gameplay.
- Tutorial novo (dono, 19/12/2026):
  - um NPC novo, só do tutorial, guia o jogador: diálogo curto com retrato e botão de pular;
  - ele diz quem você é (um Domador), conta um pouco de lore e entrega o primeiro ovo;
  - o ovo vai para a bolsa de ovos; o jogador o leva à Incubadora I (atrás do Jardim dos Ovos), espera 10 s e choca (Rework dos Ovos, 22/12/2026);
  - a batalha se aprende na Floresta, contra um Runan fraco perto da entrada, com dicas na hora certa e sem pausar o jogo;
  - no fim, o jogador escolhe entre domar (gasta comida) e derrotar (ganha ouro).

## 18. Salvamento e reconexão

- Salvamento automático.
- Persistência de criaturas, equipe, vida, Gold, inventário e progressão.
- Retorno à Cidade Central dos Domadores ao reconectar.
- Encerramento de batalhas e domesticações em andamento ao desconectar.
- Proteção contra perda de progresso e duplicação de recursos.

## 19. Fora do MVP

As seguintes funcionalidades serão consideradas para futuras atualizações:

- ~~Níveis e XP das criaturas.~~ Entrou no MVP por exceção do dono (19/12/2026), ver §11.
- ~~Níveis e XP do Domador.~~ Entrou no MVP por exceção do dono (19/12/2026), ver §6.
- ~~Maturidade e evolução física.~~ Pedido do dono (19/12/2026): a evolução física entra agora. São 3 estágios (Filhote → Jovem → Adulto), e a criatura evolui sozinha no Nv. 15 e no Nv. 30. Muda só o modelo e o tamanho. O sistema fica aguardando os modelos de cada estágio. Requisito extra (Essência do elemento, drop raro) fica para o futuro. Detalhes no TODO.md item 21.
- Novos métodos de aprendizado de magias.
- Múltiplas magias equipadas.
- Expansão do estábulo.
- Jardim de alimentos.
- Boosts de XP.
- Cosméticos e skins.
- Novos biomas.
- Habilidades exclusivas de variantes elementais.
- Aprimoramento do Potencial Natural.
- Missões regulares.
- Party.
- Raid Bosses.
- Batalhas cooperativas.
- Eventos automáticos de mundo.
- Eventos iniciados pela equipe administrativa.

## 19b. Adições aprovadas pelo dono (17/12/2026)

Itens que já existiam no jogo e passam a fazer parte do MVP:

- Golpes em área do selvagem (atingem a criatura ativa e/ou o Domador), com golpe pesado periódico.
- Esquiva do Domador, com cooldown curto em combate e menor fora de combate.
- Corrida do Domador.
- Reações aos alimentos: Adora, Gosta e Odeia.
- Anúncio de captura rara para o servidor.
- NPCs Mel (comerciante) e Bento (estábulo).
- Portais "Em breve" com barreira para mundos não lançados.
- Fuga automática do selvagem após tempo limite (contra jogador parado).
- Menu de ajustes (idioma PT/EN, tremor, flashes, volume), trilha sonora e Gold na lista de jogadores.

Removidos: bônus de contra-ataque e crítico por precisão da magia; drop de alimento ao derrotar.

Adição de 19/12/2026: **montaria do Domador**. Um Disco Rúnico que todo Domador tem e conjura a qualquer hora fora de luta, só para se locomover mais rápido; sem vantagem em combate ou economia. Outras montarias e skins ficam para depois. Números em `Config/Mount` (PROVISÓRIO).

Adição de 19/12/2026: **níveis e XP das criaturas** (ver §11). Também em 19/12/2026: **nível, XP e árvore de habilidades do Domador** (ver §6).

## 20. Requisitos para lançamento

- Loop principal de gameplay completamente funcional.
- Seis espécies disponíveis para domesticação.
- Combate, captura e ascensão funcionais.
- Economia funcional.
- Tutorial introdutório.
- Interface adequada para PC e celular.
- Salvamento confiável.
- Proteção contra exploits e duplicação de recursos.
- Monetização testada e revisada.

## 21. Balanceamento

Valores de atributos, danos, cooldowns, probabilidades, preços, recompensas e demais parâmetros serão definidos durante o desenvolvimento e os testes.

As seis espécies do MVP foram confirmadas: Mossy, Shroom, Bark, Grumble, Sylvar e Void.

Nome do jogo (dono, 19/12/2026): **Runan Tamers** (antes Catch & Evolve!).

Nome das criaturas (dono, 19/12/2026): **Runan** (plural Runans), em PT e EN. Ex.: "domei um Runan".

Raridades revistas pelo dono em 21/12/2026 (pirâmide, substitui a de 19/12): **Comum** Mossy, Shroom, Dewy; **Incomum** Bark, Wick, Bloomback; **Raro** Grumble, Sylvar; **Épico** Chime, Loom; **Lendário** Eclipse (único selvagem) e Runebark (chefe); **Secreto** Void. Ideia: base larga, topo estreito; nem todo bicho precisa ser raro, e a variante elemental já faz de um Comum um achado especial.

O escopo de funcionalidades do MVP está congelado.

- **Decisão do dono (20/12/2026): a moeda passa a se chamar Essência** (antes "ouro"). Executar um Runan atordoado (tecla F ou o Pulso) o desfaz em essência, que voa até o Domador; o contador sobe ao vivo conforme a essência é absorvida. No código o campo continua `Gold` (save e servidor sem mudança); só nome, cor e ícone mudaram.
- **Decisão do dono (22/12/2026): Lanterna de Essência.** Todo Domador leva uma lanterna pendurada no quadril; a essência dos Runans executados voa para dentro dela (antes ia para o peito), e cada gole pulsa a lanterna. O líquido de luz dentro dela enche conforme a Essência que o jogador tem (curva raiz até `Config.Lantern.FullAt`, PROVISÓRIO). Ela ilumina em volta e balança solta enquanto o jogador se move. Só visual (cliente): `Lib/Lantern`, `LanternController`. Armação: malha do Meshy "relicário arcano" (roxo e dourado, runas ciano; 5000 tris, asset 71086834529676) em `ReplicatedStorage.Assets.Props.ArcaneLantern` (fonte em `assets/props/ArcaneLantern*.glb`); vidro, líquido e luz são peças do código encaixadas no vão.
