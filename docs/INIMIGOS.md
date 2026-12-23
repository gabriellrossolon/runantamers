# Poderes dos selvagens (A6)

> Pedido do dono em 22/12/2026: "os inimigos também usarem essas artimanhas (classes, buffs e debuffs),
> mas de maneira equilibrada pra não estragar a experiência de combate".
> Revisão do dono no mesmo dia: usar o kit todo (Q/R/F), ao acaso, com recarga maior; tirar o que não faz
> sentido num selvagem (Provocar etc.).
> Código: `src/shared/Config/WildTricks.luau` (números PROVISÓRIOS), servidor em `CombatService`,
> visual em `src/client/Lib/WildTrickFx.luau`.

## 1. Regra

- O selvagem usa os **poderes do kit da própria espécie** (Q, R e F de `Config.Skills`), numa **versão
  selvagem**: mesmo nome e ícone que o jogador conhece, efeito mais fraco.
- **Ao acaso e com pouca frequência** (dono, 22/12/2026): o primeiro sai entre 6 e 9 s de luta; depois,
  um a cada 8–13 s, sorteado entre os poderes do kit que já recarregaram. A recarga de cada poder é a do
  jogador × 2,5, então o F quase nunca repete. Numa luta normal (15–30 s) saem de 2 a 3 poderes.
- **Só o que faz sentido num bicho selvagem** (dono: "debuff de fazer o bicho focar você... isso não faz
  sentido num selvagem"): nada de Provocar, Inspirar ou qualquer coisa que mude quem ele mira. O escudo do
  poder do jogador também não vem. Poder de dano vira dano no seu Runan; o efeito de classe vira um efeito
  simples nele ou no seu Runan.
- **Sempre avisado:** ao lado do selvagem aparece um medalhão com o ícone do poder, um relógio enchendo e o
  nome embaixo. O aviso dura 1,1 s, e 1,5 s no F, que tem medalhão maior e vermelho. O bicho brilha e treme.
- **Nunca junto com o golpe avisado:** durante o aviso ele não dá golpe avisado nem revide, e o próximo
  golpe avisado só vem 0,9 s depois do poder.
- **Onde não tem:** Orvalho (começo seguro, onde fica a luta do tutorial), chefe Runebark (já tem o padrão
  dele) e boneco de treino.

## 2. Respostas do jogador (o equilíbrio)

| Resposta | O que faz |
|---|---|
| **Prender, atordoar ou congelar** o selvagem no aviso (Prisão, Chuva de Pedras, Teia, Congelar, Eletrocutar…) | **Cancela** o poder ("Interrompido!"). Ele volta a tentar 7 s depois. |
| **Trocar de Runan durante o aviso** | O poder mira quem estava em campo: o golpe e o efeito **erram** ("Escapou!"). |
| **Trocar depois** | O que o poder pôs no seu Runan **some** ("Livre!"). O desmaio também limpa. |
| **Escudo do Runan** (Casca Grossa, Casulo de Espinhos, Despertares de Guardião) | **Bloqueia** o golpe e o efeito ("Bloqueado!"). |
| **Fortificar / Enfraquecer** (seu time / no selvagem) | Reduzem o dano dos poderes dele, como no golpe avisado. |
| **Pulso do Domador** | Não ativa os Espinhos do selvagem. |

## 3. Tabela

**Dano** = × o golpe avisado do selvagem (o golpe avisado no Runan vale 0,6). Os poderes só acertam o
Runan, nunca o Domador.

| Tecla | Poder | Versão selvagem |
|---|---|---|
| Q | Investida, Garras, Rajada, Leque | dano 0,5 |
| Q | Disparo | dano 0,55 |
| Q | Tiro Venenoso | dano 0,45 |
| Q | Semente Vital | dano 0,35 + cura 4% |
| R | Casca Grossa | selvagem **Fortificado** (−25% de dano recebido) 5 s |
| R | Casulo de Espinhos | **Espinhos**: 15% do dano dos golpes do seu Runan volta para ele, 5 s |
| R | Broto Curativo | cura 10% em 4 pulsos |
| R | Acorde | cura 5% + selvagem **Acelerado** (+25% revide/golpe avisado; o aviso não encurta) 5 s |
| R | Jato | dano 0,3 + selvagem **Acelerado** 5 s |
| R | Prisão | seu Runan **Preso** 2 s (o ataque básico para; os poderes continuam) |
| R | Nuvem Tóxica | dano 0,2 + seu Runan **Enfraquecido** (−20% de dano) 4 s |
| R | Marca do Caçador | seu Runan **Marcado** 4 s: o próximo golpe do selvagem nele causa +50% (não muda o alvo) |
| R | Maldição | seu Runan **Vulnerável** (+20% de dano recebido) 4 s |
| F | Fúria, Erupção Tóxica, Maré, Bombardeio | dano 0,85 |
| F | Chuva de Pedras, Sinfonia | dano 0,8 (sem atordoar) |
| F | Explosão | dano 0,9 |
| F | Teia Gigante | dano 0,6 + seu Runan **Preso** |
| F | Jardim | dano 0,6 + cura 5% |
| F | Raio Drenante | dano 0,7; o selvagem cura 50% do que causou |

Comparação com a versão do jogador (`Config.Classes`): Fortificar −30% → −25%; Espinhos 35% → 15%;
Acelerar +30% → +25%; Enfraquecer −25% → −20%; Vulnerável +30% → +20%. Durações de 6–8 s → 4–5 s.
Efeito igual não soma, só renova (a mesma regra do jogador).

**Peso na luta (conta de cabeça):** o golpe avisado e o revide dão cerca de 0,19 × golpe avisado por
segundo no Runan. Os poderes somam uns 0,045/s, mas atrasam o golpe avisado e pausam o revide no aviso.
No total o selvagem fica perto de **+15% mais perigoso**, e pode ser zerado com as respostas acima.

## 4. Onde aparece

- **Placa do selvagem:** selos Fortificado / Espinhos / Acelerado (com a barrinha do tempo), antes dos
  outros estados.
- **Corpo do selvagem:** a mesma aura do efeito de equipe do jogador (`Lib/TeamBuffFx`).
- **Faixa do time (HUD):** os efeitos no seu Runan entram depois dos seus buffs, com fundo vermelho de
  alerta, tranco ao chegar e o tempo que falta.
- **Corpo do seu Runan:** contorno na cor do efeito; lascas vermelhas (Vulnerável), névoa roxa
  escorrendo (Enfraquecido), folhas e anel no chão (Preso, e ele finca as patas), mira girando em cima
  da cabeça (Marcado). Golpe avisado no Runan marcado mostra "Marcado! Troque!".
- **Primeira vez de cada efeito na sessão:** um aviso curto explica e ensina a trocar.

## 5. Para quem mexer no código

- Servidor (`CombatService`): campos `TrickKit`, `TrickCd`, `Trick`, `NextTrick`, `Wild`, `Foe`, `Heal*` na luta.
  `hold()` cancela o poder em aviso; `enter()` chama `cleanseFoe`; `hitWild` aplica o Fortificar;
  `wildThorns` devolve dano; `resolveTrick` aplica o efeito.
- Atributos: `Model.Wb<Efeito>` (selvagem) e `Player.Fd<Efeito>` (Runan em campo), fim em tempo do servidor.
- Fx: `WildTrick`, `WildTrickUsed`, `WildTrickCancelled`, `WildHeal`, `WildThornsHit`, `FoeCleansed`;
  `WildCharge`/`WildImpact` ganharam `Marked`.
- Poder novo no repertório: só entra no selvagem se tiver linha em `WildTricks.BySkill`. Espécie nova
  precisa de pelo menos um poder do kit ali (o `ConfigCheck` barra).

## 6. Decisões em aberto (do dono)

- Todos os números (tabela acima, 6–9 s / 8–13 s / recarga × 2,5 / aviso 1,1 e 1,5 s).
- Se as estrelas do selvagem devem mudar a frequência (ex.: 3★ mais vezes). Hoje é igual para todos.
- Se o chefe Runebark ganha a Casca Grossa na segunda fase.
- Se o Orvalho continua sem poderes de selvagem.
