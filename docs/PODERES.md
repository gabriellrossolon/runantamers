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
- **Efeitos de classe** (22/12/2026, `docs/CLASSES.md`): Fortificar, Fortalecer, Acelerar, Espinhos e
  Inspirar ficam no time e continuam depois da troca. Enfraquecer, Atordoar e Provocar vão no selvagem.
  Efeito igual não soma, só renova.

## 3. Modelo de kit (3 poderes, como pede o MVP)

| Tecla | Slot | Papel |
|---|---|---|
| Q (controle: X) | 1 | poder comum, recarga curta |
| R (controle: R1) | 2 | utilidade: controle, suporte ou fraqueza |
| F (controle: Y) | 3 | assinatura forte (`Heavy`): carga maior, efeito grande |
| (troca de líder) | 0 | ataque de entrada da espécie |

## 4. Repertório compartilhado e kit de cada espécie

Decidido com o dono em 22/12/2026 (rework depois da A1/A2/A3):
- **Os poderes são um repertório**, e cada espécie escolhe 3. **Repetir é permitido**.
- **A mecânica é do poder.** O dano escala com a força de cada bicho, e a cara (cor e tipo do tiro) vem da
  espécie (`Config.CombatStyles.Shot`: pedra, nota, água…). A Rajada do Chime solta notas; a do Dewy, água.
- **Nome igual em todo bicho.**
- **Buff e debuff só quando fazem sentido.** Muitos poderes são dano puro, para a luta não virar uma
  chuva de efeitos. Os efeitos de classe moram no R; Q e F são quase todos dano.
- **Poder novo = uma linha em `Config/Skills.luau`.** O visual lê os dados do poder (`Drain`, `Ramp`,
  `Root`, `Mark`, `Poison`, `Spread`, `Thorns`, `Heal`), não o id. Não precisa de código novo.

### Repertório

| Tecla | Poder | Entrega | O que faz | Quem usa |
|---|---|---|---|---|
| Q | Investida (`Strike`) | Dash | investida | Bark, Bloomback, Runebark |
| Q | Garras (`Claws`) | Dash | 3 cortes rápidos | Sylvar, Void |
| Q | Disparo (`PowerShot`) | Projectile | tiro forte | Wick, Eclipse |
| Q | Rajada (`Volley`) | Projectile | 3 tiros rápidos | Chime, Dewy |
| Q | Leque (`Fan`) | Projectile | 3 tiros em leque | Grumble, Loom |
| Q | Tiro Venenoso (`VenomShot`) | Projectile | tiro + 1 veneno | Shroom |
| Q | Semente Vital (`LifeSeed`) | Projectile | tiro + cura leve do time | Mossy |
| R | Casca Grossa (`BarkSkin`) | Shield | escudo + Fortificar 6 s + Provocar 6 s | Bark, Runebark |
| R | Casulo de Espinhos (`ThornShell`) | Shield | escudo + Espinhos 8 s | Bloomback |
| R | Prisão (`Snare`) | Erupt | Enraizar 2,5 s (interrompe o golpe avisado) | Grumble, Loom |
| R | Nuvem Tóxica (`ToxicCloud`) | Zone | veneno + Enfraquecer 3 s | Shroom |
| R | Broto Curativo (`Bloom`) | Regen | cura o time no tempo | Mossy |
| R | Acorde (`Harmony`) | Regen | cura leve + Acelerar 8 s + Inspirar 8 s | Chime |
| R | Marca do Caçador (`HunterMark`) | Hex | Marca + Acelerar 6 s | Sylvar |
| R | Jato (`PressureJet`) | Beam | raio curto + Acelerar 6 s | Dewy |
| R | Maldição (`Curse`) | Hex | Vulnerável 6 s | Void, Wick, Eclipse |
| F | Golpe Sísmico (`Quake`) | Area | salto em área + Provocar 6 s | Runebark |
| F | Fúria (`Fury`) | Dash | combo de 4, último golpe forte | Bark, Bloomback, Sylvar |
| F | Chuva de Pedras (`Rockfall`) | Rain | chuva + Atordoar 1,2 s | Grumble |
| F | Teia Gigante (`GiantWeb`) | Zone | zona + Enraizar | Loom |
| F | Erupção Tóxica (`ToxicBurst`) | Erupt | detona o veneno | Shroom |
| F | Jardim (`Garden`) | Summon | planta que atira + Fortalecer 8 s | Mossy |
| F | Sinfonia (`Symphony`) | Zone | zona de dano | Chime |
| F | Maré (`Tide`) | Area | 5 ondas | Dewy |
| F | Raio Drenante (`DrainBeam`) | Beam | raio que rouba vida | Void |
| F | Explosão (`Explosion`) | Area | explosão crescente | Wick |
| F | Bombardeio (`Bombard`) | Rain | chuva de dano alto | Eclipse |

### Kit de cada espécie

| Espécie | Classe | Q | R | F | T (Despertar) |
|---|---|---|---|---|---|
| Bark | Guardião | Investida | Casca Grossa | Fúria | Muralha de Raízes |
| Bloomback | Guardião | Investida | Casulo de Espinhos | Fúria | Fortaleza Florida |
| Runebark (chefe) | Guardião | Investida | Casca Grossa | Golpe Sísmico | Coração Ancestral |
| Grumble | Controlador | Leque | Prisão | Chuva de Pedras | Terremoto |
| Shroom | Controlador | Tiro Venenoso | Nuvem Tóxica | Erupção Tóxica | Nuvem Pestilenta |
| Loom | Controlador | Leque | Prisão | Teia Gigante | Casulo de Seda |
| Mossy | Suporte | Semente Vital | Broto Curativo | Jardim | Bosque Sagrado |
| Chime | Suporte | Rajada | Acorde | Sinfonia | Grande Concerto |
| Sylvar | Duelista | Garras | Marca do Caçador | Fúria | Dança do Vento |
| Dewy | Duelista | Rajada | Jato | Maré | Maré Veloz |
| Void | Assaltante | Garras | Maldição | Raio Drenante | Colapso do Vazio |
| Wick | Assaltante | Disparo | Maldição | Explosão | Supernova |
| Eclipse | Assaltante | Disparo | Maldição | Bombardeio | Queda Lunar |

Combos pensados:
- Marca do Caçador → Fúria (combo crítico).
- Tiro Venenoso / Nuvem Tóxica → Erupção Tóxica.
- Maldição → qualquer F.
- Prisão para salvar o Runan de um golpe avisado.

Despertares (T): `docs/DESPERTAR.md`.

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
| Slam (salto esmagador) | arco alto, queda pesada | Bark, Runebark, Chime | Bark: Fortificar + Provocar 5 s. Runebark: Fortificar 5 s. Chime: Acelerar 6 s |
| Meteor (meteoro) | sobe, para e despenca girando numa casca de pedra | Grumble | lento 3 s |
| Sprout | Pouso de Rosas espalha pétalas ao aterrissar | Bloomback | Espinhos 6 s |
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
3. **Selvagens usam poderes.** Feito em 22/12/2026 (A6, pedido do dono): cada selvagem usa os poderes do kit (Q/R/F) ao acaso, com recarga maior, numa versão selvagem mais fraca, sempre avisada e com resposta (prender cancela, trocar escapa/limpa, escudo bloqueia); sem Provocar/Inspirar. Ver `docs/INIMIGOS.md`.
4. **Depois:** queimadura e sangramento (com espécies de fogo e corte), combos entre criaturas do time e elementos.

## 7. Decisões em aberto (do dono)

- Teclas Q / R / F e, no controle, X / R1 / Y (PROVISÓRIO).
- Elementos das espécies. Enquanto não houver, a cor do poder é a cor da espécie.
- ~~Se e quando os selvagens usam poderes (fase 3).~~ Decidido: `docs/INIMIGOS.md`.
- Todos os números (dano, recarga, duração dos status).
