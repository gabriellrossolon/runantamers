# Poderes das criaturas — categorias e kits

Plano aprovado pelo dono em 19/12/2026 ("perfeito.. por enquanto da p gente seguir assim").
Objetivo: cada espécie ter uma identidade em batalha, para que as lutas não pareçam iguais.
Os números ficam em `src/shared/Config/Skills.luau` e `Config/Combat.luau` (`Status`), todos PROVISÓRIOS.

## 1. Forma de entrega (`Kind`): como o poder chega no alvo

| Kind | O que é | Exemplo |
|---|---|---|
| Projectile | tiro único, rajada ou perfurante; vai da criatura até o alvo | Semente, Pedrada, Rajada de Vento |
| Beam | raio contínuo da criatura até o alvo. Dá dano em parcelas durante a canalização. **O golpe avisado do selvagem acertando a criatura interrompe o raio** | Feixe Celeste, Feixe do Abismo |
| Dash | corpo a corpo: investida ou combo | Galhada, Fúria da Floresta |
| Area | a criatura salta e explode em volta | Supernova (genérico) |
| Erupt | brota do chão embaixo do alvo, sem a criatura sair do lugar | Raiz Prisão, Explosão de Fungos |
| Hex | maldição ou marca lançada no alvo | Marca do Caçador, Vazio |
| Rain | chuva com atraso caindo sobre o alvo | Chuva de Pedras |
| Zone | campo no chão que dá dano ao longo do tempo | Nuvem Tóxica |
| Summon | invoca algo que luta sozinho por alguns segundos | Jardim |
| Regen | cura o time ao longo do tempo | Broto Curativo |
| Heal / Shield | cura direta / escudo que anula o próximo golpe avisado | Seiva Vital, Casca Grossa |

Zone, Summon, Rain e Projectile continuam valendo depois de uma troca de líder, porque o poder já saiu da criatura.
Beam, Dash e Area param se a criatura sair de campo.

## 2. Efeitos (o que o poder faz)

- **Dano direto.** `Ramp` faz as parcelas crescerem (raio crescente, combo com golpe final forte).
- **Dano no tempo.** **Veneno** acumula (até 5) e dá dano a cada 1 s.
  - Queimadura e sangramento ficam para quando existirem espécies de fogo ou corte.
- **Controle**
  - **Lentidão**: o selvagem ataca mais devagar e com aviso mais longo.
  - **Enraizar**: o selvagem fica preso, sem atacar, e o golpe avisado em andamento é **interrompido**. Golpe pesado e chefe resistem à interrupção.
- **Fraqueza**
  - **Vulnerável**: o selvagem leva +30% de todo dano (poderes, ataque básico, magia).
  - **Marca**: o próximo poder sai crítico e consome a marca.
- **Suporte**
  - Cura direta, cura no tempo do time todo (`Regen`) e cura leve do time a cada acerto (`TeamHeal`).
  - Escudo.
  - Dreno (`Drain`): parte do dano volta como vida.
- **Detonar**: consome os acúmulos de veneno e transforma cada um em dano extra.

## 3. Modelo de kit (3 poderes, como pede o MVP)

| Tecla | Slot | Papel |
|---|---|---|
| Q (controle: X) | 1 | poder comum, recarga curta |
| R (controle: R1) | 2 | utilidade: controle, suporte ou fraqueza |
| F (controle: Y) | 3 | assinatura forte (`Heavy`): carga maior, efeito grande |
| (troca de líder) | 0 | ataque de entrada da espécie |

## 4. Função e kit de cada espécie (Floresta + Void)

| Espécie | Função | Q | R | F |
|---|---|---|---|---|
| Mossy | Suporte | Semente: tiro + cura leve do time | Broto Curativo: cura o time no tempo | Jardim: planta que atira por 6 s |
| Shroom | Corrosivo | Esporo: tiro + 1 veneno | Nuvem Tóxica: zona, +1 veneno por pulso | Explosão de Fungos: detona o veneno |
| Bark | Lutador | Galhada: investida | Casca Grossa: escudo + cura | Fúria da Floresta: combo de 4, último golpe forte |
| Grumble | Controlador | Pedrada: tiro + lentidão | Raiz Prisão: enraíza e interrompe | Chuva de Pedras: área com atraso |
| Bloomback | Defensor | Leque de Espinhos lança três espinhos e reduz a velocidade | Casulo em Flor recupera 18% da vida e protege por até 5 s | Rolo de Espinhos acerta três investidas de força crescente |
| Sylvar | Atacante | Rajada de Vento: 3 tiros rápidos | Marca do Caçador: próximo poder crítico | Feixe Celeste: raio crescente de 3 s |
| Void | Caos | Fenda: 2 cortes que atravessam | Vazio: deixa vulnerável | Feixe do Abismo: raio que drena vida |
| Runebark (chefe) | Guardião | Espinhos: 2 tiros + lentidão | Seiva Vital: escudo + cura | Erupção: raízes em 3 ondas + enraíza |

Combos pensados:
- Marca do Caçador → Feixe Celeste (raio crítico).
- Esporo / Nuvem → Explosão de Fungos.
- Vazio → qualquer F.
- Raiz Prisão para salvar a criatura de um golpe avisado.
- Mossy segura o time vivo.

As espécies do Deserto e do Vulcão (fora do MVP) usam os poderes genéricos antigos (Disparo, Escudo, Supernova…) até ganharem kit próprio.

## 5. Troca de líder e ataque de entrada

Pedido do dono em 19/12/2026: trocar de líder tinha pouco impacto e todos entravam com o mesmo pulo.

**Momento da troca (todos):**
- quem sai brilha, deixa rastro e volta para a plateia;
- quem trocou vê a faixa "VAI, NOME!" com retrato 3D e o nome da entrada (`UI/SwapBanner`);
- na chegada: um instante congelado, poeira e soco de câmera, mais forte nas entradas pesadas.

**Categorias de entrada (`Entry` em `Config.Skills`).** `Arrive` = tempo da plateia até o campo, que também é a carga do golpe.

| Categoria | Como chega | Espécies | Efeito da entrada |
|---|---|---|---|
| Slam (salto esmagador) | arco alto, queda pesada | Bark, Runebark | Bark: escudo 4 s. Runebark: prende 1,5 s |
| Meteor (meteoro) | sobe, para e despenca girando numa casca de pedra | Grumble | lento 3 s |
| Sprout | Pouso de Rosas espalha pétalas ao aterrissar | Bloomback | raízes por 1,5 s |
| Dash (investida) | rasante, inclinado, rastro de vento | Sylvar | marca 6 s |
| Sprout (brotar) | mergulha, rastro de terra, brota no campo | Mossy, Shroom | Mossy: cura 8% do time. Shroom: 2 de veneno |
| Rift (fenda) | afunda numa fenda escura, sai de outra | Void | vulnerável 5 s |

A recarga da troca continua em 8 s (`Config.Combat.SwapCooldown`).

## 6. Fases

1. **Base (feito em 19/12/2026):**
   - 3º slot;
   - entregas Beam, Erupt, Hex, Rain, Zone, Summon e Regen;
   - status Veneno, Lentidão, Enraizar + interrupção, Vulnerável e Marca;
   - dreno e detonar.
2. **Kits de todas as espécies existentes (feito em 19/12/2026):** tabela acima.
3. **Selvagens usam poderes.** Pendente; decisão do dono.
4. **Depois:** queimadura e sangramento (com espécies de fogo e corte), combos entre criaturas do time e elementos.

## 7. Decisões em aberto (do dono)

- Teclas Q / R / F e, no controle, X / R1 / Y (PROVISÓRIO).
- Elementos das espécies. Enquanto não houver, a cor do poder é a cor da espécie.
- Se e quando os selvagens usam poderes (fase 3).
- Todos os números (dano, recarga, duração dos status).
