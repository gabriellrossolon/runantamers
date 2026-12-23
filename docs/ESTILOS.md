# Estilos de combate dos Runans (A2)

Decidido com o dono em 22/12/2026. Código: `src/shared/Config/CombatStyles.luau` (números
PROVISÓRIOS). Este doc é a **referência do Rework das Animações**: cada linha da tabela diz que golpe a
animação daquele Runan, naquela fase, precisa mostrar.

## 1. Regras

- **Três estilos.** O estilo decide como sai o **ataque básico**, onde o Runan fica e como se mexe.
  - **Corpo a corpo:** fica perto e avança para morder ou bater.
  - **À distância:** fica mais longe, atira e de tempos em tempos anda de lado em volta do selvagem.
  - **Híbrido:** 2 botes de perto, recua, 1 tiro, e repete.
- Os poderes (Q/R/F) **não mudam**.
- **Dano por segundo igual para todos.** O ritmo muda o intervalo e o dano de cada golpe na mesma
  proporção. Lento = 1,3× (bate mais devagar e mais forte), Normal = 1×, Rápido = 0,75×.
- **O estilo pode mudar por fase** (Filhote, Jovem, Adulto). A classe (`docs/CLASSES.md`) não muda.
  Trocar de fase não dá dano a mais.
- Ficar longe **não protege**: o golpe avisado do selvagem mira onde o Runan está.

## 2. Tabela

| Runan | Classe | Filhote | Jovem | Adulto | Ritmo | Tiro |
|---|---|---|---|---|---|---|
| Bark | Guardião | Corpo a corpo: cabeçada de toco | Corpo a corpo: trombada | Corpo a corpo: soco de galho pesado | Lento | — |
| Bloomback | Guardião | Corpo a corpo: rolada de espinhos | — | — | Lento | — |
| Grumble | Controlador | Corpo a corpo: rola e bate | Híbrido: soco + arremessa pedra | Híbrido: soco de gorila + pedregulho | Lento | pedra |
| Shroom | Controlador | À distância: solta esporo saltitando | Corpo a corpo: chute/cabeçada de cogumelo | Corpo a corpo: chute com as pernas longas | Normal | esporo |
| Loom | Controlador | À distância: fio de seda | À distância: fio de seda | À distância: paira e solta seda do alto | Normal | seda |
| Mossy | Suporte | À distância: cospe semente | À distância: semente | Híbrido: pisão de bicho-arbusto + semente | Normal | semente |
| Chime | Suporte | À distância: notinha | À distância: nota | À distância: onda sonora grande | Normal | nota |
| Sylvar | Duelista | Corpo a corpo: chifrada rápida | Híbrido: chifrada + rajada de vento | Híbrido: chifrada + rajada | Rápido | vento |
| Dewy | Duelista | À distância: bolha | À distância: jato d'água | Híbrido: mordida de lagarto + jato | Rápido | água |
| Void | Assaltante | Corpo a corpo: investida de cristal | Corpo a corpo: garra, entra e sai | Híbrido: rasante + bola sombria | Rápido | sombra |
| Wick | Assaltante | À distância: brasa | À distância: bola de fogo | Híbrido: soco em chamas + bola de fogo | Normal | fogo |
| Eclipse | Assaltante | À distância: raio lunar | À distância: flutua e atira | À distância: raio do halo | Normal | lua |
| Runebark (chefe) | Guardião | Corpo a corpo | — | — | Lento | — |

## 3. Como funciona (para quem mexer no código)

- **Servidor (`CombatService`):**
  - o intervalo do básico é `BasicPeriod × ritmo ÷ (SPD × Acelerar × magia)`, e o dano de cada golpe é
    `poder × BasicPeriod × ritmo`;
  - a cada golpe publica a época, o período e o **tipo do próximo golpe** (`StrikeEpoch`,
    `StrikeEpochPeriod`, `StrikeEpochKind`; no boneco `DummyStrike*`);
  - `BattleHit` leva `Kind` = `Melee` ou `Shot`;
  - o golpe avisado mira o ponto de luta com a distância do estilo (`fighterSpot`).
- **Cliente:**
  - `Lib/FighterBrain` é uma FSM única (Engage, Kite, Reposition) configurada pela tabela, sem IA por
    espécie;
  - `Lib/ShotFx` desenha o tiro, que sai antes e chega no instante do dano;
  - o bote continua no ciclo do `WorldFxController`, sincronizado com o servidor.
- **Espécie nova:** adicionar uma linha em `CombatStyles.BySpecies` (ritmo, tiro, estilo das 3 fases).
  O `ConfigCheck` barra espécie sem estilo.

## 4. Para o Rework das Animações

Cada espécie precisa de animação para o golpe da tabela, em cada fase que existir:
- **Corpo a corpo:** preparo → bote → contato → volta (o contato é o instante do dano).
- **À distância:** preparo → disparo (o tiro sai uns 0,15–0,4 s antes do dano) → tranco para trás.
- **Híbrido:** os dois. Também precisa de um passo para trás ao recuar para o tiro.
- **À distância:** passo de lado no reposicionamento.
