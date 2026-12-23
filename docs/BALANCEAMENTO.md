# Balanceamento

> Documento do dono (recebido em 17/12/2026). Texto original abaixo, sem alterações de conteúdo. Os valores provisórios em uso ficam em `src/shared/Config` (marcados PROVISÓRIO).

# Runan Tamers — Balanceamento

O balanceamento será definido posteriormente, considerando os sistemas e valores já implementados no jogo.

## 1. Criaturas

- Definir as seis espécies iniciais.
- Definir atributos base de cada espécie.
- Definir habilidades, danos e cooldowns.
- Definir raridades e variantes elementais.

## 2. Afinidades elementais

- Cada elemento possui uma vantagem e uma fraqueza.
- Definir as relações entre os sete elementos.
- Definir os multiplicadores de vantagem e desvantagem.

## 3. Combate

- Fórmula de cálculo do dano.
- Redução de dano pela defesa.
- Influência da velocidade na movimentação, ataques básicos e cooldowns.
- Fórmula de cálculo do PWR.
- Cooldown de troca de criaturas.
- Distância necessária para fugir de uma batalha.
- Dano, área, aviso e frequência dos golpes em área do selvagem (normal e pesado); dano na criatura e no Domador.
- Tempo limite da batalha até o selvagem fugir sozinho.

## 4. Domador

- Quantidade de vida.
- Dano e cooldown das magias.
- Porcentagem de Gold perdido ao morrer.
- Esquiva: distância, cooldown em combate e cooldown fora de combate.
- Velocidade de corrida.

## 5. Recuperação

- Velocidade de regeneração das criaturas vivas.
- Possível custo para reviver criaturas no hospital.

## 6. Tamanhos

- Modificadores de atributos dos tamanhos Pequeno, Normal e Colosso.
- Probabilidade de aparecimento de cada tamanho.

## 7. Potencial Natural

- Probabilidades das classificações D, C, B, A, S e S+.
- Variação de atributos por classificação.
- Cálculo da classificação geral.
- Aumento da influência do potencial conforme as estrelas.

## 8. Ascensão

- Multiplicadores de atributos por estrela.
- Possível custo em Gold para realizar ascensões.

## 9. Spawn de criaturas

- Probabilidade de aparecimento por espécie.
- Probabilidade de variantes elementais.
- Probabilidade de criaturas selvagens com uma, duas ou três estrelas.
- Tempo de respawn.
- Quantidade de criaturas simultâneas por mundo.

## 10. Domesticação

- Dificuldade do minigame.
- Quantidade de tentativas.
- Influência da preferência alimentar.
- Influência da raridade dos alimentos.

## 11. Economia

- Gold recebido por batalha.
- Valor de venda das criaturas.
- Preço dos alimentos.
- Preço das magias.
- Capacidade inicial do estábulo.

## 12. Gacha

- Criaturas disponíveis no ovo universal.
- Probabilidades por raridade.
- Probabilidades de variantes e tamanhos.
- Formas de obtenção gratuita.
- Preços e custos de abertura.

## 13. Monetização

- Preços dos pacotes de Gold.
- Preço do pacote inicial.
- Conteúdo do pacote inicial.
- Definição e balanceamento da criatura lendária do pacote inicial.
- Preços dos passes de gacha.

## 14. Mundos e multiplayer

- Poder necessário para desbloquear futuros mundos.
- Poder recomendado por mundo.
- Limite de jogadores por servidor.

## Considerações

Todos os valores serão definidos durante o desenvolvimento e os testes, respeitando as mecânicas já implementadas.

Nenhum valor deste documento deve ser considerado definitivo antes do balanceamento.

---

# Decisões e metas (dono, 21/12/2026)

Valores em `src/shared/Config`, todos PROVISÓRIO até o playtest do dono.

## Raridade × estrelas (relevância dos comuns)

- Na **mesma estrela**, um Lendário é **2–2,5× mais forte que um Comum no geral** (força e vida). Usado: 2,25×.
  `Rarities.BaseStrength` = 1 · 1,3 · 1,6 · 1,9 · 2,25 · 2,6 e `Combat.CreatureHpByRarity` na mesma proporção, então o PWR também fica 2,25×.
- Estrelas são o investimento de verdade (5★ = 4,4×). PWR no Nv. 20: Comum 92 / 133 / 193 / 280 / 404 (1★→5★); Lendário 207 / 300 / 434 / 631 / 910.
  Comum 5★ fica entre o Lendário 2★ e o 3★; o Lendário 5★ é o topo.
- 5★ pede 81 cópias de 1★ da mesma espécie: viável em Comum, quase impossível em Lendário. O Comum é o caminho natural para 5★.
- Variante elemental luta na raridade dela (Mossy Abissal = Raro). `Variants.TierMultiplier` vale só para Gold e venda.
- Selvagens: vida por raridade 170 · 240 · 320 · 450 · 700 · 900 (antes ia até 6000). O perigo vem do nível, da zona e das estrelas.

## Dano do Domador

- **Fixo**, não depende mais da vida do selvagem (antes: 3,5% da vida máxima, o que derrubava Lendário cedo demais).
  Pulso = `Combat.Spell.Damage` (7); as outras magias = 7 × Power delas. Chefe: `Runebark.SpellDamage` (134).
- Hoje evolui pela maestria da magia e pelos talentos. **Pendente:** um jeito próprio de evoluir o dano do Domador.

## Começo da Floresta

- Orvalho: Nv. 1–4, só 1★, sem Colosso. Âmbar, Cascatas e Brejo: no máximo 2★ (`ForestZones` MaxStars / NoColossal).
- Letreiro de entrada de toda zona mostra faixa de nível e perigo (Tranquilo, Desafiador, Perigoso, Muito perigoso).
- Nível do selvagem na placa: amarelo se for +3 a +5 acima do seu Runan mais forte; vermelho se for +6 ou mais.

## Ritmo de progressão (metas)

| Marco | Meta | Estimativa atual |
|---|---|---|
| Primeiro time (3 Runans) | 10–15 min | ~10 min |
| Primeira Ascensão (3 iguais → 2★) | 20–30 min | ~20–30 min |
| Primeiro Lendário | 3–4 h | ~1,5–2 h só de encontro, mais o tempo de ter time para domar |
| Completar a Floresta (time ~Nv. 18–20 + chefe) | 2,5–3,5 h | ~250 lutas, ~2,5–3 h |
| 5★ de um Comum | longo prazo | ~50 capturas da mesma espécie |

Estimativa: curva de XP atual, ~40 s por luta contando a andança, XP igual para o time todo.

## Para decidir com o jogo completo

- Tempo até 5★ de Lendário (hoje quase impossível de propósito).
- Curva de nível acima de 20 (a Floresta vai até 20; o resto é para os próximos biomas).
- Poder exigido nos portais (`Worlds.Required`: Deserto 1500, Vulcão 4500). Ficou fora de escala depois da revisão da força e precisa ser refeito junto com esses biomas.
- Reações elementais ainda tiram fração da vida máxima do selvagem (`Config/Reactions`: Burst, Burn, Toxic). Ver se viram dano fixo como o do Domador.
- Economia (preços, comida, venda), monetização e nicho estratégico de cada espécie (perfil, elemento e kit já diferenciam).

## Magias com estrelas e árvore nova (dono, 21/12/2026)

- **Estrelas das magias:** a magia aprendida começa em 1★ e sobe até 5★ com fragmentos dela + essência, na Lyra (`Config/Spells` Stars).
  - Custo para chegar em 2★ / 3★ / 4★ / 5★: 6 / 12 / 25 / 50 fragmentos e 250 / 800 / 2500 / 6000 de essência.
  - Dano por estrela: ×1 / 1,6 / 2,6 / 4,2 / 6,5. Sobe mais que nos Runans porque a magia não ganha nível nem raridade. Cura e reforço sobem menos (×1 a 1,45).
- **Fragmentos:** continuam caindo depois de aprender e servem para as estrelas. O Pulso também recebe. Runan mais raro solta mais fragmentos por vez: Comum e Incomum 1, Raro 2, Épico 3, Lendário 4, Secreto 5, chefe 4. A chance por vitória passou de 35% para 40%.
- **Pulso:** dano base 4 (era 7), × estrelas × maestria × talentos.
- **Metas** (dano por segundo do Domador comparado ao Runan forte):

| Momento | Sem investir | Foco total em magia |
|---|---|---|
| Começo (Nv. 1) | ~50% (o Domador ajuda bastante no início) | ~50% |
| Fim da Floresta (Nv. 20, Raro 2★) | ~17% | ~90% (Pulso 3★, maestria 5, talentos) |
| Fim de jogo (Nv. 30, Lendário 3★) | ~15% | ~95% (Pulso 5★) |
| Topo (Lendário 5★) | ~7% | ~46%: o Runan topo continua acima |

- **Árvore:** duas abas.
  - **Domador:** Sobrevivência, Exploração e Magia. O ramo Magia dá bônus para todas as magias: dano, recarga, tiro carregado e reações.
  - **Elementos:** Ígneo, Abissal, Silvestre e Arcano. Cada caminho tem afinidade (+10% por posto, 3 postos) e duas passivas únicas que combam com as magias do elemento:
    - **Ígneo:** Combustão (Pulso +60% em alvo Queimando); Coração de Brasa (Cometa em alvo Queimando devolve metade da recarga).
    - **Abissal:** Maré Viva (cada jato da Torrente cura Domador e Runan em 1,2%); Encharcar (o 1º jato já deixa Molhado).
    - **Silvestre:** Raízes Famintas (alvo Enraizado: o Runan cura 25% do dano que causa); Bosque Sagrado (Florescer em luta enraíza o selvagem).
    - **Arcano:** Ressonância (Faísca em alvo Eletrizado devolve metade da recarga); Pulso Arcano (o tiro carregado põe carga Arcana).
  - Total possível: 57 pontos para 29 disponíveis (Domador Nv. 30). É preciso escolher.
  - Quem já tinha pontos recebe todos de volta (save v12).
