# GDD

> Documento do dono (versão 1.0, recebida em 17/12/2026). Substitui todo o GDD anterior. Texto original abaixo, sem alterações de conteúdo.

# Catch & Evolve! — Game Design Document

**Versão 1.0 | Plataforma Roblox | 17/12/2026**

## 1. Visão geral

Catch & Evolve! é um RPG multiplayer de aventura, combate, domesticação e coleção de criaturas, inspirado em Palworld.

O jogo apresenta um universo de fantasia medieval colorida, com estilo visual low poly e criaturas chibi.

O jogador assume o papel de um Domador, explorando mundos mágicos, enfrentando criaturas selvagens, domesticando novos companheiros e fortalecendo sua equipe através da Ascensão.

### Pilares do jogo

- Combate acessível em tempo real.
- Domesticação interativa.
- Exploração e descoberta.
- Coleção de criaturas raras.
- Progressão e fortalecimento da equipe.
- Busca por exemplares excepcionais.
- Expansão contínua de conteúdo.

### Plataformas

- Roblox para PC.
- Roblox para dispositivos móveis.

## 2. Mundo

### Cidade Central dos Domadores

A Cidade Central dos Domadores é o principal ponto de encontro e preparação dos jogadores.

A cidade possui:

- Comerciantes.
- Estábulo.
- Hospital.
- Portais mágicos.
- Áreas de convivência entre jogadores.

Os comerciantes e o estábulo são NPCs com nome: a Mercadora **Mel** (alimentos) e o Tratador **Bento** (estábulo). O Hospital também terá um NPC.

Não existem bases individuais, trabalhadores, sistemas de produção passiva ou gerenciamento de construções.

### Biomas

Os mundos inicialmente planejados são:

- Florestas Sussurrantes — MVP.
- Desertos Ardentes — Pós-MVP.
- Vulcão Adormecido — Pós-MVP.

Cada bioma possui suas próprias criaturas, características visuais e probabilidades de aparecimento.

As Florestas Sussurrantes terão seis espécies no lançamento.

O mapa inicial será compacto, com criaturas distribuídas livremente pelo bioma, sem necessidade de habitats específicos para cada espécie.

### Desbloqueio de mundos

O acesso a novos mundos depende do PWR total da equipe equipada.

Após atingir o requisito necessário, o mundo permanece desbloqueado permanentemente.

Caso o jogador acesse um mundo com poder inferior ao recomendado, receberá uma notificação temporária de aviso.

Mundos ainda não lançados aparecem na cidade com o portal marcado como "Em breve" e uma barreira visual no acesso.

O aviso não exige confirmação e não impede o acesso.

Como apenas um bioma estará disponível no MVP, a progressão entre diferentes mundos ganhará maior importância nas futuras expansões.

## 3. Início da jornada

Ao entrar no jogo pela primeira vez, o jogador recebe gratuitamente um ovo misterioso contendo sua primeira criatura.

A criatura inicial é definida aleatoriamente, podendo variar de comum até lendária.

Após receber sua criatura, o jogador inicia sua aventura na Cidade Central dos Domadores.

Um tutorial introdutório apresenta as principais mecânicas do jogo.

## 4. Sistema de equipe

Cada Domador pode possuir até três criaturas equipadas simultaneamente.

As criaturas acompanham fisicamente o jogador durante a exploração.

O jogador pode:

- Selecionar as criaturas da equipe.
- Definir uma criatura líder.
- Alterar a composição da equipe.
- Gerenciar seus companheiros pelo estábulo.

A criatura líder inicia as batalhas.

Apenas uma criatura da equipe permanece ativa em combate por vez.

## 5. Sistema de combate

O combate acontece em tempo real, com participação direta do Domador e de sua criatura ativa.

### Início da batalha

Uma batalha pode ser iniciada através de:

- Ataque direto do Domador.
- Ordem de ataque à criatura equipada.

No MVP, as batalhas são individuais.

A criatura selvagem fica reservada ao jogador que iniciou o combate, impedindo interferências de terceiros.

### Ataques e habilidades

Cada criatura possui:

- Ataques básicos automáticos.
- Duas habilidades especiais comuns.
- Uma habilidade especial mais poderosa, com cooldown maior.

As habilidades especiais são ativadas manualmente pelo jogador.

### Golpes em área do selvagem

A criatura selvagem marca uma área no chão antes de golpear, com aviso visual e sonoro.

O golpe atinge tudo o que estiver dentro da área no momento do impacto: a criatura ativa, o Domador ou ambos.

A cada alguns golpes, o selvagem usa um golpe pesado, com área maior e aviso mais longo.

### Troca de criaturas

O jogador pode trocar sua criatura ativa durante a batalha.

A troca possui um cooldown curto, utilizado principalmente para evitar spam e problemas de animação.

Caso a criatura ativa seja derrotada, outra criatura da equipe entra automaticamente em combate.

A substituição automática deverá possuir feedback visual e sonoro.

### Participação do Domador

O Domador possui sua própria quantidade de vida e pode receber dano durante as batalhas.

O foco principal do combate é criatura contra criatura, mas ataques direcionados ou em área podem atingir o jogador.

No MVP, o Domador pode equipar uma magia por vez.

As magias podem ser:

- Ofensivas.
- Defensivas.
- De suporte.

As magias básicas estarão disponíveis diretamente, sem necessidade de progressão por nível, aprendizado com NPCs ou gacha de magias.

As magias utilizam cooldown, sem consumo de mana.

Magias ofensivas são mira livre: acertar o alvo causa o dano da magia; errar não causa dano. Não há crítico por precisão nem bônus de contra-ataque.

### Movimentação do Domador

O Domador pode correr.

O Domador possui uma **esquiva**: um impulso curto na direção do movimento, usado para sair das áreas de golpe.

- Em combate, a esquiva tem um cooldown curto, para evitar spam.
- Fora de combate, o cooldown é menor, para uso livre na exploração.

### Fuga

O jogador pode fugir afastando-se da batalha.

Ao ultrapassar a distância necessária:

- O combate é encerrado.
- A criatura ativa retorna ao Domador.
- A equipe volta a acompanhar o jogador.
- A criatura selvagem deixa de estar reservada.

Os danos recebidos pela equipe são preservados.

Se a batalha se arrastar sem fim (jogador parado), a criatura selvagem foge sozinha após um tempo limite, liberando a reserva.

O comportamento exato de retorno e recuperação da criatura selvagem será definido durante a implementação.

### Vitória

Ao derrotar uma criatura selvagem, o jogador recebe Gold.

A criatura derrotada fica disponível para uma tentativa de domesticação.

O jogador pode optar por não domesticá-la e continuar explorando.

Não existe ganho de XP no MVP.

### Derrota das criaturas

Criaturas derrotadas precisam ser revividas no hospital.

Caso todas as criaturas da equipe sejam derrotadas:

- O Domador permanece no local.
- Não poderá iniciar novas batalhas.
- Deverá retornar ao hospital para recuperar sua equipe.

Criaturas vivas regeneram vida passivamente.

### Morte do Domador

Quando o Domador perde toda sua vida:

- Uma animação de morte é executada.
- O jogador retorna à Cidade Central dos Domadores.
- Uma pequena parcela do Gold é perdida.
- O estado das criaturas é preservado.

A porcentagem de Gold perdido será definida no balanceamento.

## 6. Sistema de domesticação

Para domesticar uma criatura selvagem, o jogador precisa derrotá-la em batalha.

Após a vitória, poderá oferecer um alimento e iniciar o minigame de domesticação.

A dificuldade depende da raridade e do poder da criatura.

O minigame já implementado deverá ser preservado, podendo receber melhorias posteriormente.

### Alimentos

Existem três categorias principais:

- Doces.
- Carnes.
- Frutas e vegetais.

Cada espécie possui uma categoria favorita, uma categoria neutra e uma categoria que não gosta.

Oferecer o alimento favorito concede vantagem na domesticação.

Oferecer um alimento neutro não altera a dificuldade.

Oferecer um alimento que a criatura não gosta concede desvantagem.

Na interface, as reações aparecem como **Adora** (favorito), **Gosta** (neutro) e **Odeia** (não gosta). O gosto é revelado ao oferecer o alimento e fica registrado para aquela espécie.

Alimentos de maior raridade oferecem vantagens adicionais.

No MVP, os alimentos são adquiridos nos comerciantes.

### Tentativas

A quantidade de tentativas de domesticação varia conforme a dificuldade.

Caso todas as tentativas sejam utilizadas sem sucesso, a criatura foge rapidamente e desaparece.

A fuga possui uma pequena apresentação audiovisual.

### Domesticação bem-sucedida

Após uma domesticação bem-sucedida:

- Executar a animação de domesticação dentro do jogo.
- Adicionar a criatura à coleção.
- Exibir uma notificação compacta na HUD.
- Permitir que o jogador clique na notificação para abrir a ficha completa.

Não será obrigatório interromper a gameplay com uma tela de conquista.

Capturas de criaturas raras ou superiores são anunciadas para todos os jogadores do servidor, com um aviso curto e um efeito de luz no local da captura.

### Informações visíveis

Antes da domesticação, o jogador pode visualizar:

- Nome.
- Raridade.
- Estrelas.
- Elemento.
- PWR.
- Barra de vida.

Os atributos detalhados e o Potencial Natural são revelados após a captura.

## 7. Criaturas

O MVP terá seis espécies de criaturas.

Lista definitiva das seis espécies do MVP (confirmada pelo dono em 17/12/2026):

- Mossy — criatura musgosa.
- Shroom — criatura inspirada em cogumelos.
- Bark — criatura inspirada em um toco de árvore.
- Grumble — golem de pedra.
- Sylvar — cervo da floresta.
- Void — criatura cósmica voadora (lua crescente e asinhas), rara e secreta.

Cada criatura possui características que determinam sua identidade e seu desempenho:

- Espécie.
- Bioma de origem.
- Raridade.
- Afinidade elemental.
- Variante elemental.
- Tamanho.
- Estrelas.
- Potencial Natural.
- Atributos.
- Habilidades.

## 8. Atributos

Cada criatura possui quatro atributos básicos.

### Vida (HP)

Determina a quantidade de dano que a criatura suporta.

### Ataque (ATK)

Determina a potência dos ataques básicos e das habilidades.

### Defesa (DEF)

Influencia a redução do dano recebido.

### Velocidade (SPD)

Influencia:

- Velocidade de movimentação.
- Intervalo entre ataques básicos.
- Cooldowns das habilidades.

### Poder (PWR)

Representa o poder geral da criatura.

O PWR é calculado a partir de seus atributos e não representa um atributo independente.

O PWR total da equipe é utilizado como requisito para desbloquear novos mundos.

As fórmulas de cálculo serão definidas durante o balanceamento.

## 9. Afinidades elementais

Cada criatura possui uma única afinidade elemental.

Os sete elementos são:

- Silvestre.
- Ígneo.
- Abissal.
- Titânico.
- Astral.
- Vazio.
- Arcano.

No MVP, cada elemento possui:

- Uma vantagem elemental.
- Uma fraqueza elemental.
- Cinco relações neutras, incluindo o próprio elemento.

As relações deverão ser intuitivas e fáceis de compreender.

A matriz definitiva de vantagens e fraquezas, assim como os multiplicadores de dano, será definida posteriormente.

## 10. Variantes elementais

Uma mesma espécie pode possuir diferentes variantes elementais.

As variantes possuem:

- Afinidade elemental diferente.
- Identidade visual própria.
- Raridade própria.
- Probabilidade de aparecimento própria.

Uma espécie comum pode possuir variantes raras, épicas ou lendárias.

No MVP, as variantes mantêm as mesmas habilidades da espécie original.

Os modelos poderão ser reutilizados com alterações de cores, materiais e efeitos visuais.

Nem todas as espécies precisam possuir variantes de todos os elementos.

## 11. Tamanhos

As criaturas podem possuir três tamanhos.

### Pequeno

- Maior velocidade.
- Menor resistência.

### Normal

- Atributos equilibrados.
- Tamanho padrão da espécie.

### Colosso

- Maior quantidade de vida e resistência.
- Menor velocidade.

Os modificadores de atributos e probabilidades de aparecimento serão definidos durante o balanceamento.

## 12. Potencial Natural

O Potencial Natural representa pequenas diferenças individuais nos atributos de cada criatura.

Duas criaturas da mesma espécie, variante, tamanho e quantidade de estrelas podem possuir atributos ligeiramente diferentes.

### Classificações

- D.
- C.
- B.
- A.
- S.
- S+.

Cada um dos quatro atributos possui sua própria classificação.

A criatura também possui uma classificação geral, calculada a partir de seus potenciais individuais.

### Influência na progressão

O Potencial Natural possui pouca influência nas primeiras estrelas.

Conforme a criatura passa por ascensões, sua influência percentual aumenta.

Isso permite que jogadores casuais progridam normalmente, enquanto colecionadores podem buscar exemplares perfeitos.

As diferenças principais de poder continuam relacionadas à espécie, variante, tamanho e estrelas.

### Alteração do potencial

No MVP, o Potencial Natural é imutável.

O potencial da criatura principal é preservado durante a ascensão.

Futuramente, poderão existir itens especiais capazes de aprimorá-lo.

## 13. Sistema de Ascensão

A Ascensão é o principal sistema de fortalecimento das criaturas no MVP.

Para realizar uma ascensão, o jogador precisa combinar três criaturas da mesma espécie e com a mesma quantidade de estrelas.

As criaturas utilizadas podem possuir tamanhos, variantes elementais e potenciais diferentes.

### Processo

- Selecionar a criatura principal.
- Selecionar duas criaturas auxiliares.
- Consumir as criaturas auxiliares.
- Aumentar em uma estrela a criatura principal.

A ascensão preserva as características individuais da criatura principal, incluindo tamanho, variante elemental e Potencial Natural.

### Progressão de estrelas

- Uma estrela: equivalente a uma criatura inicial.
- Duas estrelas: equivalente a três criaturas de uma estrela.
- Três estrelas: equivalente a nove criaturas de uma estrela.
- Quatro estrelas: equivalente a 27 criaturas de uma estrela.
- Cinco estrelas: equivalente a 81 criaturas de uma estrela.

Essas quantidades representam o equivalente em criaturas de uma estrela, considerando apenas a progressão por fusões.

Criaturas selvagens podem aparecer naturalmente com uma, duas ou três estrelas.

Criaturas de quatro e cinco estrelas são obtidas exclusivamente através de ascensões.

Criaturas provenientes de ovos sempre possuem uma estrela.

### Progressão visual

Cada ascensão aumenta os atributos da criatura e adiciona efeitos visuais progressivos.

Os efeitos podem incluir:

- Auras.
- Runas.
- Partículas.
- Brilhos.
- Efeitos elementais.

Os efeitos devem ser reutilizáveis entre diferentes espécies.

A ascensão não exige alterações na geometria dos modelos.

No MVP, criaturas não possuem níveis, XP, maturidade ou evolução física.

## 14. Estábulo e coleção

O estábulo permite armazenar e gerenciar as criaturas domesticadas.

O jogador pode:

- Visualizar sua coleção.
- Comparar atributos.
- Comparar o Potencial Natural.
- Organizar sua equipe.
- Selecionar o líder.
- Gerenciar criaturas destinadas à ascensão.
- Vender criaturas.
- Liberar criaturas na natureza.

O armazenamento possui uma capacidade fixa generosa no MVP.

A quantidade de vagas será definida posteriormente.

A expansão do armazenamento ficará para futuras atualizações.

## 15. Bestiário

O bestiário registra as espécies domesticadas pelo jogador.

As informações completas de uma espécie são desbloqueadas após sua primeira domesticação bem-sucedida.

O objetivo é incentivar a descoberta e a coleção de diferentes criaturas.

No MVP, o bestiário será simples, sem sistemas adicionais de recompensas ou progressão.

## 16. Economia

Gold é a moeda principal do jogo.

### Obtenção de Gold

- Derrotar criaturas selvagens.
- Vender criaturas para NPCs.

### Utilização de Gold

- Comprar alimentos.
- Adquirir magias básicas.
- Comprar recursos disponíveis nos comerciantes.

### Liberação de criaturas

O jogador pode liberar criaturas na natureza.

A liberação não concede Gold ou outras recompensas no MVP.

Os preços, recompensas e demais parâmetros econômicos serão definidos durante o balanceamento.

## 17. Gacha

O sistema de gacha é representado por ovos misteriosos.

No MVP, existe um único ovo universal.

O ovo possui uma lista configurável de espécies e variantes disponíveis.

Nem todas as criaturas do jogo precisam estar presentes no ovo.

### Eclosão

A abertura possui uma animação de eclosão.

Uma aura indica a raridade da criatura antes de sua revelação.

Criaturas de maior raridade possuem efeitos visuais mais marcantes.

Todas as criaturas obtidas através de ovos possuem uma estrela.

### Obtenção

Os ovos podem ser obtidos gratuitamente através de:

- Invocação inicial.
- Drops raros.
- Marcos de progressão.

Também existirão opções de obtenção paga.

As probabilidades e os custos serão definidos posteriormente.

## 18. Monetização

A monetização inicial será composta por:

- Gacha pago.
- Pacotes de Gold.
- Pacote inicial.

### Pacote inicial

O pacote inicial poderá conter:

- Gold.
- Passes de gacha.
- Uma criatura lendária fixa.

A criatura lendária deverá possuir uma aparência visualmente marcante e ser vantajosa durante o início da jornada.

Entretanto, deverá ser equilibrada e superável por criaturas obtidas através da progressão normal.

O conteúdo definitivo e os preços serão definidos posteriormente.

Boosts de XP, cosméticos equipáveis e skins não fazem parte do MVP.

A monetização deverá respeitar as regras vigentes do Roblox, incluindo as exigências aplicáveis a sorteios pagos, probabilidades e restrições regionais.

## 19. Tutorial

O tutorial será restrito aos primeiros momentos da experiência.

Seu objetivo é ensinar:

- Como receber e equipar uma criatura.
- Como explorar.
- Como iniciar uma batalha.
- Como utilizar habilidades.
- Como domesticar criaturas.
- Como gerenciar a equipe.
- Como realizar ascensões.

O tutorial utiliza objetivos curtos, setas indicativas e feedback visual.

Deve evitar interrupções constantes durante a gameplay.

## 20. Interface

A interface deverá ser acessível para jogadores de PC e dispositivos móveis.

Os principais elementos são:

- HUD do jogador.
- Barra de vida.
- Quantidade de Gold.
- Criaturas equipadas.
- Habilidades e cooldowns.
- Interface de combate.
- Minigame de domesticação.
- Notificações.
- Ficha de criatura.
- Estábulo.
- Interface de ascensão.
- Comerciantes.
- Hospital.
- Interface de abertura de ovos.
- Bestiário.

Avisos e notificações não devem interromper desnecessariamente a gameplay.

Também fazem parte da interface:

- Menu de ajustes: idioma (português e inglês), tremor de tela, flashes e volume dos efeitos sonoros.
- Trilha sonora de exploração e música própria de combate.
- Gold exibido na lista de jogadores do Roblox.

## 21. Salvamento e reconexão

O jogo possui salvamento automático.

Devem ser preservados:

- Gold.
- Inventário.
- Coleção de criaturas.
- Equipe equipada.
- Estado de vida.
- Progresso.
- Mundos desbloqueados.

Ao reconectar, o jogador retorna à Cidade Central dos Domadores.

Batalhas e domesticações em andamento são encerradas ao desconectar.

O sistema deverá possuir proteção contra perda de progresso, duplicação de criaturas, moedas e recompensas.

## 22. Pós-MVP

As seguintes funcionalidades estão previstas ou serão avaliadas para futuras expansões:

- Novos biomas e espécies.
- Níveis e XP das criaturas.
- Maturidade e evolução física.
- Níveis e XP do Domador.
- Novas habilidades.
- Aprendizado de magias com NPCs.
- Gacha de magias.
- Múltiplas magias equipadas.
- Especializações de criaturas.
- Habilidades exclusivas de variantes.
- Expansão do estábulo.
- Jardim de alimentos.
- Aprimoramento do Potencial Natural.
- Boosts de XP.
- Cosméticos e skins.
- Novos tipos de ovos.
- Missões regulares.
- Party com amigos.
- Batalhas cooperativas.
- Raid Bosses com formação de grupos e possibilidade de fila global.
- Eventos automáticos de mundo.
- Eventos especiais iniciados pela equipe administrativa.

Os detalhes dessas funcionalidades serão definidos em suas respectivas etapas de desenvolvimento.

## 23. Documentação complementar

- MVP — Escopo definitivo do lançamento.
- Pós-MVP — Planejamento de expansões futuras.
- Gameplay Core & Loop — Fluxo de gameplay e progressão.
- Gameplay Resume — Apresentação resumida da experiência.
- Balanceamento — Parâmetros e valores pendentes.
- Checklist de Implementação — Organização das tarefas de desenvolvimento e testes.

## 24. Considerações finais

O escopo de funcionalidades do MVP está aprovado e congelado.

Valores de atributos, multiplicadores, probabilidades, preços, recompensas e demais parâmetros numéricos serão definidos durante o desenvolvimento e o balanceamento.

Os sistemas existentes deverão ser analisados antes de qualquer alteração, preservando funcionalidades já implementadas e funcionais.

O desenvolvimento deve priorizar a conclusão, estabilidade e qualidade do ciclo principal de combate, domesticação, coleção e ascensão.
