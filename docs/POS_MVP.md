# Pós-MVP

> Documento do dono (recebido em 17/12/2026). Direção aprovada, não calendário nem especificação fechada. Texto original abaixo, sem alterações de conteúdo.

# Runan Tamers — Pós-MVP & Future Plans

**Backlog de expansão | 17/12/2026**

Funcionalidades futuras aprovadas como direção, não como calendário ou especificação fechada. Exemplos de eventos não são compromissos.

## 1. Progressão e evolução

- XP e níveis de criaturas por uso em combate; participantes recebem XP integral, reservas vivas recebem parcela reduzida (percentual pendente). Missões poderão conceder XP.
- Maturidade e evolução física independentes das estrelas. Conceito anterior: Filhote 1–19, Jovem 20–39, Adulto 40–60; faixas propostas, a validar. Três modelos por espécie, crescimento de atributos e desbloqueio de habilidades; cutscene de evolução marcante.
- Nível e XP do Domador, crescimento de HP, acesso a magias e eventual requisito combinado de nível + PWR para portais.
- Aprendizado/aquisição de magias por NPC, compras ou gacha; ampliar para dois ou três slots, sujeito a testes.
- Quarta habilidade de criatura por evolução; habilidades exclusivas de variantes.
- Especializações ofensivas, defensivas e suporte; estudar suporte a partir da reserva.
- **Segunda classe numa evolução** (dono, 22/12/2026, ideia para pensar): hoje cada espécie tem uma classe só (`docs/CLASSES.md`). Uma evolução poderia ganhar uma segunda, só quando fizer sentido. Exemplo: Shroom Adulto = Controlador + Duelista.
- Item especial para aprimorar Potencial Natural; regras ainda abertas.
- Afinidades com múltiplas vantagens/fraquezas, se o balanceamento justificar.
- **Grimórios equipáveis** (dono, 21/12/2026): item do Domador com raridade e nível que dá o dano base das magias; vem de missões e drops raros (chefes, Runans raros). Quem foca em magia caça o melhor grimório.
- **Visual das magias por estrela** (dono, 21/12/2026): a magia muda de aparência conforme sobe de estrela. O dono faz depois.

## 2. Mundo e coleção

Desertos Ardentes e Vulcão Adormecido, com intenção de seis a oito espécies por expansão. Mapas maiores, subáreas e habitats com spawns distintos. O total de espécies futuras não está fechado. Portais permanentemente desbloqueados, com aviso de poder insuficiente.

Espécies já criadas para esses biomas (Deserto: Prickle, Sandbit, Djinn, Quartz, Scarab; Vulcão: Ember, Magmo, Phantom, Oculus, Ignis) ficam desligadas até a expansão.

~~**Ciclo de dia e noite**~~ (dono, 22/12/2026): **entrou no MVP no mesmo dia** (ver MVP.md §2 e TODO item 35). Texto original: o horário vem do servidor e é o mesmo para todos e em todos os mapas (noite na cidade = noite na floresta). Algumas espécies só aparecem de dia ou só à noite, quando fizer sentido. Abertos: duração do ciclo, quanto da volta é noite, quais espécies, se a noite muda raridade. Base visual já testada: o preset "Noite mágica" do teste de visual (22/12/2026).

Expansão do estábulo por Gold; coleta de frutos no mapa (já existe no código, desligada no MVP); jardim periódico de frutas/vegetais; missões regulares; recompensas por liberar criaturas (avaliar XP, reputação, alimentos ou recursos); possíveis exigências de alimentos raros para lendárias. Ovos por bioma, evento ou categoria, e ovos como recompensa de missões. Cosméticos equipáveis, skins completas e boosts de XP após introdução de XP.

## 3. Party

Permitir convidar amigos para uma party persistente durante a sessão. Ao viajar entre mundos, manter integrantes juntos na mesma instância sempre que possível, evitando separação aleatória entre servidores. Compartilhar XP e estudar outras recompensas. A experiência deve lidar com lotação, falha de teleporte, desconexão e entrada tardia.

Pendentes: tamanho máximo, liderança, convites, regras de proximidade/participação, distribuição de XP, Gold e loot, comportamento ao sair e reconectar.

## 4. Batalhas em grupo

Expandir combate individual para cooperação, especialmente contra lendárias e chefes. Definir participação, sincronização, troca de criaturas, derrota, fuga e recompensas. Direitos de captura ainda abertos: primeira captura, maior contribuição ou tentativa individual de cada participante são alternativas, não decisões finais.

## 5. Raid Bosses

Chefes especiais com requisito mínimo de grupo para entrada. Possibilidade de fila global para reunir jogadores de diferentes servidores, além de grupos já formados. Definir mínimo/máximo, requisitos de poder, matchmaking, instâncias, duração, fases, recompensas, captura e reconexão. Não definir números sem testes.

## 6. Eventos de mundo

### Automáticos
Eventos iniciados por agenda/configuração, sem intervenção manual. Exemplo ilustrativo: diariamente às 19h, aumento de chance de spawn lendário. Horário, fuso, duração e modificadores não aprovados.

### Administrativos e sazonais
Eventos ocasionais iniciados pela staff. Exemplo ilustrativo: na Páscoa, spawn garantido de uma criatura lendária. Não implica calendário anual nem criatura específica.

Recomendações técnicas a avaliar: permissões administrativas, registro de ações, propagação entre servidores, duração, encerramento seguro, restauração de configurações e comunicação ao jogador. Definir alcance global/local e regras de recompensas posteriormente.

## 7. Ordem sugerida (não aprovada)

1. Estabilizar MVP com dados reais de uso.
2. Expandir biomas e catálogo.
3. Introduzir progressão de maturidade/XP e sistemas econômicos associados.
4. Party e combate cooperativo como fundação para raids.
5. Eventos automáticos/administrativos e expansões de coleção.

PvP, trading, guildas, montarias, reprodução, dungeons e passes não foram aprovados como entregas; avaliar separadamente se houver demanda. Não recuperar sistemas descartados de santuário, trabalhadores ou energia por padrão.
