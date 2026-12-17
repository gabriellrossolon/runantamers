# Padrões de Desenvolvimento e Arquitetura

> Documento do dono (recebido em 17/12/2026). Vale para qualquer IA ou pessoa que mexer no projeto (Claude, GPT etc.).
> Texto original abaixo, sem alterações de conteúdo.

# Catch & Evolve! — Padrões de Desenvolvimento e Arquitetura

## 1. Objetivo

Estabelecer padrões técnicos para desenvolver um RPG multiplayer de domesticação de criaturas no Roblox, utilizando Luau, com código modular, seguro, extensível e eficiente em computadores e dispositivos móveis.

Estas diretrizes não alteram o GDD, o balanceamento ou o escopo aprovado. O MVP é privado, destinado à validação com o desenvolvedor e amigos.

## 2. Diretrizes obrigatórias para a IA

- Inspecionar a estrutura e os sistemas existentes antes de implementar ou modificar funcionalidades.
- Reutilizar abstrações existentes quando adequadas. Não duplicar sistemas nem reescrever código funcional apenas para aplicar um padrão.
- Priorizar simplicidade, responsabilidades claras, baixo acoplamento e composição sobre herança.
- Não criar frameworks, dependências ou abstrações sem necessidade concreta.
- Não inventar regras de gameplay, valores de balanceamento ou funcionalidades não aprovadas.
- Manter compatibilidade com dados existentes e preservar animações e minigames já implementados.
- Identificar riscos, dependências e testes necessários em cada alteração.
- Não declarar testes executados quando não tiverem sido realizados.

## 3. FSM — Finite State Machine

Prioridade: obrigatória para comportamentos com estados mutuamente exclusivos.

Utilizar máquinas de estados para criaturas selvagens, seguidores, combate, domesticação e outros fluxos com transições explícitas.

Exemplo de estados de criatura selvagem: Idle, Wander, Combat, Defeated, AwaitTaming, Taming, Escape, Return. Adaptar aos comportamentos aprovados.

- Padronizar Enter(context), Update(context, deltaTime) quando necessário e Exit(context).
- Validar transições permitidas e impedir estados incompatíveis.
- Cancelar tarefas e conexões pertencentes ao estado ao sair dele.
- Evitar flags concorrentes como isAttacking, isFollowing e isCapturing como substituto da FSM.
- Não misturar estados independentes, como animação e vida, numa única máquina gigantesca.

## 4. HFSM — Hierarchical Finite State Machine

Prioridade: recomendada quando a FSM simples crescer.

Agrupar subestados relacionados. Combat pode conter Chase, Attack, CastSkill e Recovery; Exploration pode conter Idle, Wander e Follow, conforme a entidade. Compartilhar transições e limpeza no estado pai. Não implementar hierarquia prematuramente.

## 5. Data-Driven Design

Prioridade: obrigatória.

Utilizar ModuleScripts com configurações tipadas, identificadores estáveis e catálogos centralizados, equivalentes conceitualmente aos ScriptableObjects da Unity.

Aplicar a espécies, variantes, habilidades, alimentos, elementos, raridades, estrelas, tamanhos, potencial, biomas, spawns, ovos, itens e eventos.

- Separar definições estáticas de dados individuais e estado de execução.
- Validar referências, IDs duplicados e configurações inválidas na inicialização.
- Não espalhar números de balanceamento pelo código.
- Uma nova espécie que reutiliza comportamentos existentes deve exigir principalmente cadastro de dados e assets, não alterações nos sistemas centrais.
- Manter dados secretos ou exclusivamente autoritativos no servidor.

## 6. Component-Based Architecture

Prioridade: obrigatória como princípio de composição.

Construir entidades com responsabilidades reutilizáveis: Health, Stats, Movement, Combat, Skills, Targeting, Animation, Ownership e State, conforme necessário.

Criaturas selvagens e domesticadas devem compartilhar lógica compatível, diferenciando-se por controladores e composição. Evitar classes gigantescas e hierarquias por espécie, raridade ou elemento. Não transformar cada função pequena em um componente separado.

## 7. Service/Controller Pattern

Prioridade: obrigatória como separação de responsabilidades.

Services no servidor concentram regras e operações autoritativas. Controllers no cliente concentram entrada, apresentação e feedback.

Exemplos de responsabilidades de servidor: CreatureService, CombatService, DamageService, SkillService, TamingService, SpawnService, InventoryService, AscensionService, EconomyService, DataService, TeamService, GachaService e WorldService. PartyService, RaidService e EventService pertencem às etapas previstas no GDD.

Exemplos no cliente: InputController, CombatController, CameraController, CreatureController, AnimationController, VFXController, SoundController, UIController e TamingController.

Os nomes e a granularidade são sugestões, não uma obrigação de criar todos esses módulos. Evitar dependências circulares. Inicializar dependências antes de iniciar sistemas; utilizar contratos explícitos.

## 8. Observer Pattern e Event-Driven Architecture

Prioridade: alta.

Utilizar eventos internos para comunicar fatos já ocorridos, como CreatureCaptured, CreatureDefeated, CreatureAscended, BattleStarted, BattleEnded, GoldChanged e WorldUnlocked.

Bestiário, interface, missões e analytics podem reagir a eventos sem acoplar suas implementações ao sistema de captura.

- Utilizar BindableEvents ou uma implementação Signal consistente para comunicação local.
- Utilizar RemoteEvents para comunicação entre servidor e cliente.
- Operações críticas devem ser coordenadas diretamente pelo serviço responsável, não por uma cadeia de eventos independentes.
- Emitir eventos de sucesso somente após confirmar a operação.

## 9. Strategy Pattern

Prioridade: alta para habilidades e comportamentos variáveis.

Separar estratégias reutilizáveis de ataque corpo a corpo, projétil, área, cura, escudo e dano contínuo quando essas mecânicas existirem no escopo. Habilidades devem selecionar ou combinar estratégias, evitando condicionais gigantes por espécie.

## 10. Command Pattern

Prioridade: recomendada.

Representar ações como comandos padronizados: Attack, CastSkill, SwitchCreature, CastSpell e Interact. Teclado, mouse, toque e controles devem acionar a mesma lógica. Validar comandos no servidor. Não criar classes de comando desnecessárias para ações triviais.

## 11. Factory Pattern

Prioridade: alta.

Centralizar a criação de criaturas e entidades. Uma fábrica pode receber speciesId, variante, tamanho, estrelas, potencial, proprietário e origem. Separar geração de dados individuais, criação do modelo visual e registro da entidade quando necessário. Utilizar as mesmas validações para spawns, ovos, recompensas e compras.

## 12. Modifier Pattern e cálculo de atributos

Prioridade: obrigatória.

Centralizar cálculo de HP, ATK, DEF, SPD e PWR. Utilizar atributos base e modificadores de variante, tamanho, estrelas, potencial, maturidade e efeitos temporários conforme o escopo.

- Definir ordem de aplicação, arredondamento e limites em um único local, conforme balanceamento aprovado.
- Não alterar permanentemente atributos base por buffs temporários.
- Identificar modificadores por origem e remover corretamente ao expirar.
- Recalcular quando dependências mudarem, evitando cálculos redundantes por frame.
- Não inventar fórmulas ou multiplicadores pendentes de aprovação.

## 13. Behavior Trees

Prioridade: opcional, principalmente para bosses futuros.

Considerar árvores de comportamento quando houver seleção complexa de alvos, habilidades condicionais, reposicionamento e prioridades. FSM simples é suficiente para muitos NPCs. Não implementar Behavior Trees apenas por antecipação.

## 14. Server-Authoritative Architecture

Prioridade: obrigatória.

O cliente solicita ações; o servidor valida, executa e replica resultados. O cliente não determina dano, Gold, recompensas, inventário, raridade, potencial, gacha, ascensão ou resultado definitivo de captura.

- Validar tipos, limites, valores não finitos, propriedade, distância, alvo, estado, cooldown, permissões e contexto da ação.
- Aplicar rate limiting por jogador e ação no servidor.
- Não confiar em IDs, Instances, posições ou timestamps enviados pelo cliente sem validação.
- No minigame, controlar sessão, desafios, tentativas e condições de sucesso no servidor. Validar entradas e plausibilidade; reconhecer que validação não elimina automação de inputs.
- Considerar network ownership e validar movimentação relevante ao combate. Não confiar exclusivamente em eventos físicos gerados pelo cliente.
- Não utilizar obscuridade de nomes de remotes como segurança.

## 15. Client-Side Prediction e interpolação

Prioridade: recomendada conforme necessidade.

Permitir feedback visual imediato, animações preparatórias e interpolação de movimento sem conceder resultados autoritativos. Corrigir divergências quando o servidor responder. Não antecipar recompensas, dano definitivo ou consumo de recursos. Implementar reconciliação complexa somente quando latência medida justificar.

## 16. CollectionService e tags

Prioridade: alta.

Utilizar tags para identificar entidades e objetos com comportamentos compartilhados, como WildCreature, SpawnPoint, Merchant, Hospital, WorldPortal e Interactable.

Processar objetos existentes e entradas/saídas posteriores, inclusive com streaming no cliente. Limpar componentes quando objetos forem removidos. Tags não substituem validação de autoridade. Evitar copiar scripts idênticos em cada modelo.

## 17. Luau Strict Mode

Prioridade: obrigatória para módulos novos, com adoção gradual nos existentes.

Utilizar --!strict, tipos exportados, contratos explícitos e tipos discriminados quando úteis. Tipar dados persistentes, configurações, entidades, estados e argumentos de rede. Validar dados externos em runtime: tipagem estática não substitui validação. Evitar any e casts utilizados apenas para esconder erros.

## 18. Resource Lifecycle Management

Prioridade: obrigatória.

Toda entidade e sessão temporária deve possuir ciclo de vida claro e limpeza idempotente. Limpar conexões, threads, tarefas, tweens, animações, instâncias, referências e callbacks pendentes.

Considerar Trove, Janitor ou Maid se não existir solução equivalente. Escolher uma abordagem consistente. Limpar recursos ao destruir entidades, encerrar batalhas, trocar estados, desconectar jogadores e descarregar interfaces. Impedir callbacks atrasados de modificar entidades já encerradas.

## 19. Centralized Update Loop

Prioridade: alta.

Evitar centenas de loops independentes de IA. Utilizar schedulers por responsabilidade, atualizar apenas entidades relevantes e distribuir trabalho custoso ao longo do tempo.

- Utilizar deltaTime quando a lógica depender de tempo.
- Preferir eventos a polling desnecessário.
- Escolher eventos de RunService conforme a fase de atualização requerida.
- Não executar pathfinding, buscas globais ou cálculos de atributos em todo frame sem necessidade.
- Não substituir todos os loops por um único loop monolítico.

## 20. AI LOD — Artificial Intelligence Level of Detail

Prioridade: alta conforme densidade de entidades.

Reduzir frequência de decisões de criaturas distantes e inativas. Criaturas próximas ou em combate recebem atualizações adequadas à gameplay. Entidades sem jogadores relevantes podem ter simulação simplificada.

Não suspender regras autoritativas de batalhas, recompensas ou temporizadores críticos por distância. Definir distâncias e frequências após profiling, sem valores arbitrários.

## 21. Spatial Partitioning e consultas espaciais

Prioridade: conforme necessidade.

Utilizar consultas espaciais nativas do Workspace, como GetPartBoundsInRadius com OverlapParams, ou registros por região quando apropriado. Filtrar entidades e deduplicar resultados. Utilizar raycasts para linha de visão quando necessário. Considerar spatial hash ou grid somente se medições justificarem. Evitar comparar todas as criaturas com todos os jogadores continuamente.

## 22. Object Pooling

Prioridade: conforme profiling.

Reutilizar efeitos visuais e projéteis de alta frequência quando criação e destruição forem gargalos comprovados. Limitar capacidade dos pools e restaurar propriedades, conexões e estado ao reutilizar objetos. Não utilizar pooling indiscriminadamente nem reutilizar IDs persistentes de criaturas.

## 23. Single Source of Truth

Prioridade: obrigatória.

Manter uma fonte autoritativa para inventário, Gold, equipe, criaturas e progressão. Interfaces, modelos e atributos replicados são representações, não cópias independentes com autoridade. Utilizar IDs únicos para criaturas individuais e IDs estáveis para espécies. Separar dados persistentes, estado de sessão e apresentação.

## 24. Idempotência e consistência de transações

Prioridade: obrigatória.

Capturas, ascensões, vendas, gacha, recompensas e compras devem resistir a chamadas repetidas, concorrência e desconexões.

- Validar e aplicar alterações relacionadas como uma operação lógica única no perfil autoritativo.
- Serializar operações conflitantes por jogador ou entidade; evitar interleaving durante mutações críticas.
- Impedir consumir a mesma criatura duas vezes ou conceder recompensa duplicada.
- Para Developer Products, utilizar MarketplaceService.ProcessReceipt com registro durável do identificador da compra e tratamento de repetição. Confirmar PurchaseGranted somente após concessão persistida com segurança.
- Não presumir atomicidade entre chaves diferentes de DataStore.

## 25. Persistência e migração de dados

Prioridade: obrigatória.

Utilizar DataStoreService no servidor, com tratamento de falhas, retries limitados com backoff, orçamento de requisições e autosave distribuído. Utilizar UpdateAsync quando apropriado para concorrência e impedir sessões conflitantes por mecanismo de session locking seguro.

- Não sobrescrever dados existentes com perfil vazio após falha de carregamento.
- Versionar o schema e criar migrações compatíveis.
- Não salvar a cada ataque ou alteração trivial.
- Salvar ao sair e utilizar BindToClose como proteção complementar, não garantia única.
- Não armazenar Instances ou estado visual transitório no perfil.
- Testar persistência em ambiente separado da produção.
- MemoryStoreService pode apoiar estado temporário entre servidores; não substitui armazenamento durável.

## 26. Replicação e organização do projeto

Prioridade: obrigatória.

ServerScriptService: lógica autoritativa e bootstrap do servidor. ServerStorage: assets e módulos exclusivamente de servidor. ReplicatedStorage: contratos, módulos compartilhados seguros, remotes e assets necessários ao cliente. StarterPlayerScripts e StarterGui: controladores e interfaces locais, conforme arquitetura existente.

- Replicar apenas informações necessárias e evitar enviar inventários completos em cada alteração.
- Usar RemoteEvents para ações assíncronas e RemoteFunctions apenas quando resposta síncrona for realmente necessária.
- UnreliableRemoteEvents podem servir para atualizações visuais descartáveis; nunca para compras, captura ou estado crítico.
- Não colocar segredos ou lógica exclusivamente autoritativa em módulos replicados.

## 27. Streaming, movimentação e física

Prioridade: alta.

Avaliar StreamingEnabled para mundos maiores e garantir que scripts clientes tolerem objetos ainda não carregados ou removidos por streaming. Não presumir que todo Workspace existe no cliente.

- Utilizar PathfindingService quando necessário, recalculando caminhos sob demanda e tratando bloqueios.
- Evitar recalcular caminhos por frame para todos os seguidores.
- Utilizar grupos de colisão para reduzir interações físicas desnecessárias.
- Manter VFX, animações e detalhes cosméticos no cliente quando não afetarem regras de gameplay.
- Escolher network ownership e método de movimentação conforme segurança e custo medidos.

## 28. ECS — Entity Component System

Prioridade: opcional.

Arquitetura orientada a dados com entidades identificadas, componentes de dados e sistemas que processam conjuntos de entidades. Considerar somente se quantidade de entidades, padrões de acesso e profiling demonstrarem benefício. Component-Based Architecture convencional não exige ECS. Não migrar todo o projeto para ECS preventivamente.

## 29. Testes, profiling e observabilidade

Prioridade: obrigatória.

- Testar fórmulas puras, transições de FSM, validação de configurações e regras econômicas.
- Testar captura repetida, ascensão concorrente, desconexão durante batalha, falhas de salvamento, remotes inválidos e compras repetidas.
- Utilizar testes multiplayer do Studio com servidor e múltiplos clientes.
- Utilizar MicroProfiler, Script Profiler, Developer Console e métricas de memória e rede para identificar gargalos.
- Testar em dispositivos móveis reais e condições de rede desfavoráveis quando possível.
- Registrar erros com contexto suficiente, sem dados sensíveis nem spam de logs.
- Medir antes e depois de otimizações; não inventar metas de desempenho sem requisitos e medições.

## 30. Fluxo de desenvolvimento e manutenção

- Manter controle de versão e mudanças pequenas e revisáveis.
- Documentar contratos, decisões arquiteturais e invariantes importantes.
- Separar configurações de desenvolvimento e produção.
- Utilizar ferramentas como Rojo, Wally, StyLua ou TestEZ somente se compatíveis com o fluxo existente e após verificar manutenção e necessidade.
- Preservar a capacidade de testar o MVP privado sem antecipar toda a arquitetura das funcionalidades futuras.

## 31. Checklist para cada implementação

- [ ] Sistema existente inspecionado e reaproveitado quando adequado.
- [ ] Escopo e regras do GDD respeitados.
- [ ] Responsabilidades e dependências claras.
- [ ] Dados e balanceamento centralizados.
- [ ] Autoridade do servidor e validações de rede garantidas.
- [ ] Operações críticas protegidas contra duplicação e concorrência.
- [ ] Recursos e tarefas temporárias possuem limpeza.
- [ ] Persistência e compatibilidade avaliadas.
- [ ] Impacto em desempenho, streaming e dispositivos móveis avaliado.
- [ ] Testes relevantes executados ou explicitamente indicados como pendentes.

## 32. Referências técnicas

Documentação oficial e referências para consulta durante a implementação:

- Roblox Creator Hub — Segurança cliente-servidor: https://create.roblox.com/docs/scripting/security/client-server-boundary
- Roblox Creator Hub — Remote events e callbacks: https://create.roblox.com/docs/scripting/events/remote
- Roblox Creator Hub — Performance: https://create.roblox.com/docs/performance-optimization
- Roblox Creator Hub — MicroProfiler: https://create.roblox.com/docs/performance-optimization/microprofiler
- Roblox Creator Hub — CollectionService: https://create.roblox.com/docs/reference/engine/classes/CollectionService
- Roblox Creator Hub — Data stores: https://create.roblox.com/docs/cloud-services/data-stores
- Roblox Creator Hub — Instance streaming: https://create.roblox.com/docs/workspace/streaming
- Roblox Creator Hub — Pathfinding: https://create.roblox.com/docs/characters/pathfinding
- Roblox Creator Hub — Network ownership: https://create.roblox.com/docs/physics/network-ownership
- Roblox Creator Hub — Developer products: https://create.roblox.com/docs/production/monetization/developer-products
- Luau — Type checking: https://luau.org/typecheck
- Game Programming Patterns — State, Component, Observer, Command, Object Pool, Spatial Partition: https://gameprogrammingpatterns.com/
- Roblox DevForum — discussões técnicas: https://devforum.roblox.com/

Consultar documentação atual antes de adotar APIs ou dependências. Este documento define diretrizes arquiteturais, não certifica a implementação existente nem substitui testes.
