# Checklist de Implementação e QA

> Documento do dono (recebido em 17/12/2026). Texto original abaixo, sem alterações de conteúdo.
> As caixas só são marcadas depois de inspeção ou teste, registrando arquivos, resultado e bloqueios.

# Catch & Evolve! — Checklist de Implementação e QA

**Documento técnico sugerido | 17/12/2026**

> O projeto já está parcialmente pronto. Nenhuma caixa abaixo significa que o sistema está ausente: o status precisa ser verificado no Roblox Studio/repositório. Preservar implementações existentes, especialmente minigame e animação de domesticação. Não publicar, gastar Robux ou habilitar compras sem autorização.

## P0 — Auditoria e fundação

- [x] Inspecionar código, assets, mapa, serviços, remotes, persistência e ferramentas disponíveis.
- [x] Comparar estado atual com GDD e MVP; registrar implementado, parcial, ausente ou divergente.
- [x] Identificar fonte de verdade dos assets e código; evitar sobrescrita por sincronização.
- [ ] Centralizar configurações de catálogo, atributos, combate, spawn, captura, economia e ovos sem substituir valores existentes arbitrariamente.
- [x] Verificar remoção/desativação de dependências do antigo tycoon, se ainda presentes.

## P0 — Loop jogável

- [ ] Hub, portal da floresta, retorno à cidade, comerciantes e hospital.
- [ ] Ovo inicial gratuito e equipe de até três seguidores; líder e troca.
- [ ] Spawn de seis espécies conforme catálogo confirmado; raridade, variante, tamanho, estrelas e potencial.
- [ ] Reserva individual de combate; ataques básicos, três habilidades, magia do Domador e cooldowns.
- [ ] Vitória, Gold, fuga, derrota total, regeneração, morte e hospital.
- [ ] Integrar minigame existente, alimentos, tentativas, falha final e animação de sucesso.
- [ ] Notificação compacta clicável e ficha detalhada após captura.
- [ ] Estábulo, bestiário, venda/liberação e ascensão com preservação da principal.
- [ ] Tutorial curto com objetivos visuais.

## P0 — Dados e segurança (recomendações técnicas)

- [x] Inventariar schema atual; versionar migrações sem apagar perfis.
- [ ] Persistir IDs únicos de criaturas, atributos individuais, equipe, líder, HP/estado, Gold, alimentos, magia, bestiário, desbloqueios e recibos aplicáveis.
- [x] Usar persistência Roblox ou solução existente validada; avaliar bloqueio de sessão, autosave, retries e encerramento de servidor.
- [x] Não permitir que falha de carregamento sobrescreva perfil válido com dados vazios.
- [x] Validar propriedade, distância, estado, saldo, cooldowns, frequência e entradas no servidor; RNG e concessões autoritativos.
- [x] Validar entradas do minigame conforme sessão e tolerância de latência; não confiar em booleano de sucesso enviado pelo cliente.
- [ ] Garantir idempotência de vitória, captura, venda, ascensão, ovo e recibos; impedir consumo concorrente e duplicação.
- [ ] Encerrar sessões/reservas na saída; reconectar na cidade preservando estado persistente.

## P1 — Apresentação e conteúdo

- [ ] Confirmar lista final de seis espécies e importar/otimizar modelos faltantes.
- [ ] Variantes por materiais/cores/efeitos, tamanhos e efeitos externos de ascensão.
- [ ] HUD, habilidades, HP, PWR, coleção, ficha, bestiário, comerciantes, hospital e ovos.
- [ ] Eclosão de ovo com aura de raridade e revelação; feedback de troca, vitória, fuga e falha.
- [ ] Testar toque, teclado/mouse, telas pequenas, legibilidade e acessibilidade.

## P1 — Economia e publicação

- [ ] Revisar parâmetros existentes usando Balanceamento.md.
- [ ] Ovo universal com chances reais exibidas e acesso gratuito por drops/marcos.
- [ ] Pacotes Gold, gacha pago e starter pack fixo: conteúdo/preços sujeitos à aprovação.
- [ ] Verificar regras atuais do Roblox para itens aleatórios pagos, elegibilidade regional, probabilidades e recibos; manter vendas desativadas até aprovação.
- [ ] Testar inventário cheio, saldo insuficiente, compra repetida e falha de persistência.

## P0 — QA de lançamento

- [ ] Dois jogadores tentam iniciar batalha contra o mesmo selvagem; apenas uma reserva válida.
- [ ] Troca durante cooldown, derrota automática, equipe totalmente derrotada, fuga e morte.
- [ ] Desconexão durante batalha, captura, ascensão, venda e abertura de ovo.
- [ ] Fusão de espécies/estrelas incompatíveis é rejeitada; variantes/tamanhos distintos da mesma espécie e estrelas são aceitos.
- [ ] Principal mantém potencial, tamanho e elemento; auxiliares consumidos uma única vez.
- [ ] Selvagens nunca excedem três estrelas; ovos sempre uma; ascensão não excede cinco.
- [ ] Testar remotes inválidos, spam, IDs falsos, números não finitos, saldo negativo e duplicação.
- [ ] Testar FPS, memória, rede e servidor em PC/celular; ajustar população e limite de instância com medições.
- [ ] Instrumentar, se viável, primeira batalha, primeira captura, primeira ascensão e retorno; usar dados agregados e respeitar privacidade.
- [ ] Revisar tutorial e primeiros minutos com jogadores reais; corrigir bloqueios.
- [ ] Obter aprovação antes de publicação e monetização.

## Critério de conclusão

Marcar somente após inspeção/teste, registrando arquivos, resultado e bloqueios. Não declarar implementação pronta com base apenas na documentação. Funcionalidades de Pos-MVP.md ficam fora das tarefas de lançamento.

---

## Auditoria de 17/12/2026 (Claude, por inspeção do código em `src/` e testes no Studio)

Legenda: **OK** = implementado e conferido · **PARCIAL** · **AUSENTE** · **DIVERGENTE** (existe, mas diferente do GDD v1.0).
As caixas acima só foram marcadas quando o item inteiro está OK.

### P0 — Auditoria e fundação
- Inspeção e comparação: **OK**. As diferenças estão listadas em `TODO.md`.
- Fonte de verdade: **OK**. O código fica em `src/` (Rojo, `default.project.json`); o mapa e os assets ficam no place do Studio (127521291022614); os modelos de criatura ficam em `ReplicatedStorage.Assets.Creatures`.
- Configurações centralizadas: **PARCIAL**. `src/shared/Config/*` cobre espécies, raridades, variantes, biomas, combate, poderes, comida, economia e captura; faltam atributos (HP/ATK/DEF/SPD), estrelas, potencial, elementos e ovos.
- Antigo tycoon: **OK**. Sem referências no código (cristal produtor, energia e trabalhadores removidos). Sobras do mapa estão em `ServerStorage.Archive`, inativas.

### P0 — Loop jogável
- Hub, portal da floresta, retorno e comerciantes: **OK** (`PortalService`, `NpcController`, Mercadora). Hospital: **AUSENTE** → item **PARCIAL**.
- Ovo inicial e equipe: equipe de 3, líder e troca **OK** (`CombatService`, `BattleController`); ovo inicial **AUSENTE** (o inicial é o Mossy fixo) → **PARCIAL**.
- Spawn de 6 espécies: spawn pela Floresta inteira **OK** (`SpawnService`); raridade, mutação e tamanho **DIVERGENTE** (mutações em vez de variantes elementais; tamanhos ≠ Pequeno/Normal/Colosso); estrelas e potencial **AUSENTE**.
- Combate: reserva individual, ataque básico, cooldowns e magia do Domador **OK**; **2** poderes em vez de 3 → **PARCIAL**.
- Vitória, Gold e fuga **OK**; derrota total **PARCIAL** (o selvagem foge, sem a regra do hospital); regeneração **DIVERGENTE** (todas regeneram, inclusive as derrotadas); morte do Domador e hospital **AUSENTE**.
- Minigame, alimentos e tentativas **OK** (`CaptureService`, `CaptureController`); a falha final **DIVERGENTE** (o selvagem se solta e fica no mundo); animação de sucesso **OK**.
- Notificação compacta e ficha: **DIVERGENTE**. Hoje aparece uma carta grande de recompensa; não há ficha detalhada.
- Estábulo **OK** (painel aberto pelo NPC Tratador) e venda **OK**; bestiário só registra os dados (sem tela); soltar e ascensão **AUSENTE** → **PARCIAL**.
- Tutorial: **PARCIAL**. Tem 3 passos com setas e banner; falta ovo, ascensão e hospital.

### P0 — Dados e segurança
- Schema e migração: **OK**. `DataService` com `SchemaVersion` 2, migração v1→v2 sem apagar perfis.
- Persistir IDs e dados: **PARCIAL**. IDs únicos (GUID), equipe, Gold, alimentos e bestiário **OK**; atributos individuais, potencial, HP persistente, magia equipada, mundos desbloqueados e recibos **AUSENTE** (a vida das criaturas é só da sessão).
- Trava de sessão, autosave, retries e BindToClose: **OK** (`DataService`).
- Falha de carregamento não sobrescreve: **OK**. O jogador é expulso com aviso, sem jogar com perfil vazio.
- Validações no servidor: **OK**. `Guard` (tipos e limites), `Remote` (limite de pedidos por jogador e remote), distância, estado e cooldown checados nos serviços; RNG no servidor.
- Minigame: **OK**. Sessão no servidor, indicador determinístico pelo relógio do servidor, tolerância pelo ping, sem booleano do cliente.
- Idempotência: **PARCIAL**. Captura e venda atômicas (sem yield entre ler e escrever, reserva única); ascensão, ovo e recibos ainda não existem.
- Encerrar na saída e reconectar na cidade: encerramento **OK** (`PlayerRemoving` em Combat, Capture, Portal, Follower e Forage); nasce na cidade **OK**; HP das criaturas não persiste → **PARCIAL**.

### P1 — Apresentação e conteúdo
- 6 espécies: **PARCIAL**. Lista não confirmada; existem modelos Meshy de Mossy, Shroom, Bark, Grumble e Sylvar (Void novo pendente).
- Variantes, tamanhos e efeitos de ascensão: **DIVERGENTE / AUSENTE**.
- HUD, habilidades, HP, coleção e comerciantes **OK/PARCIAL**; PWR, ficha, bestiário, hospital e ovos **AUSENTE**.
- Eclosão: **AUSENTE**. Feedback de troca, vitória, fuga e falha **OK**.
- Testes de toque, teclado e telas pequenas: **PARCIAL** (há botões de toque e escala de UI; sem teste em celular real).

### P1 — Economia e publicação
- Tudo **AUSENTE** (ovo, gacha, pacotes, starter). As vendas continuam desligadas.

### P0 — QA de lançamento
- Nada testado formalmente. A lógica de reserva única existe (`SpawnService.reserve`), mas falta teste com 2 jogadores.

