# Documentação do projeto — Runan Tamers

Ordem de leitura e o que manda em caso de conflito (do mais forte para o mais fraco):

1. **MVP.md**: escopo do MVP, congelado (dono, 17/12/2026). Se conflitar com outro documento, este vale.
2. **GDD.md**: Game Design Document v1.0 (17/12/2026).
3. **GAMEPLAY_LOOP.md**: conceito, loop principal, primeira experiência, combate, domesticação, coleção, ascensão e reconexão.
4. **ARCHITECTURE.md**: padrões obrigatórios de desenvolvimento, para qualquer IA.
5. **CHECKLIST.md**: checklist de implementação e QA do MVP. As caixas só são marcadas com inspeção ou teste.
6. **POS_MVP.md**: direção do que vem depois do MVP. Nada daqui entra no MVP.
7. **TODO.md**: pendências, estado atual do jogo, diferenças para o GDD e próxima etapa.

**ARQUITETURA_ATUAL.md**: mapa do código como ele está hoje (módulos, padrões aplicados, eventos e contratos). Atualizar junto com o código.

Apoio (não manda em regra de jogo): **RESUMO.md**, resumo do jogo voltado ao jogador.

**PODERES.md**: categorias de poderes (entrega e efeito), status e o kit de 3 poderes de cada espécie.

**INIMIGOS.md**: poderes dos selvagens (A6): o kit em versão selvagem, avisos e respostas do jogador.

**ELEMENTOS.md**: ciclo dos 7 elementos, multiplicadores, elemento de cada espécie e próximas fases.

**BALANCEAMENTO.md**: lista do que ainda precisa de número. Os valores provisórios em uso ficam em `src/shared/Config`.

As regras de trabalho com IA ficam no `CLAUDE.md`, na raiz.
