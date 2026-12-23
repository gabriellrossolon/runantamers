# Classes e sinergias dos Runans (A1)

Decidido com o dono em 22/12/2026. Código: `src/shared/Config/Classes.luau` (números PROVISÓRIOS).
Esta é a referência para toda espécie nova: escolha a classe pelo que o bicho **é**, depois monte o kit
com os efeitos da classe.

## 1. Regras gerais

- Cada espécie tem **uma** classe principal, mostrada no Estábulo, no Bestiário, na revelação da domação
  e no cartão do time em luta (brasão).
- A classe é independente de elemento, raridade e estilo de combate.
- A classe não tem nível, árvore, equipamento nem bônus próprio. Ela só diz que tipo de efeito o kit da
  espécie traz. Os efeitos vêm dos poderes e das entradas que já existem.
- Espécie repetida no time é permitida.
- Raridade baixa continua útil: o efeito vale o mesmo para qualquer raridade, e o que muda é o dano.
- Lendária não é a melhor em tudo: ela só cumpre o papel da classe dela, e o time precisa das outras.

## 2. As cinco classes

| Classe | Cor | Papel | Espécies |
|---|---|---|---|
| Guardião | azul | segura o selvagem: Fortificar + Provocar | Bark, Bloomback, Runebark |
| Assaltante | vermelho | dano alto, abre o alvo (Vulnerável/Marca) | Wick, Eclipse, Void |
| Suporte | verde | cura e buffs para o time | Mossy, Chime |
| Controlador | roxo | trava e enfraquece o selvagem | Shroom, Grumble, Loom |
| Duelista | laranja | ritmo rápido, Acelerar | Dewy, Sylvar |

## 3. Os oito efeitos

Efeitos de **equipe** ficam no time, não no Runan. Valem para quem estiver em campo e **continuam
depois de uma troca**.

| Efeito | Lado | Valor | O que faz |
|---|---|---|---|
| Fortificar | equipe | −30% | dano recebido (Runan e Domador) |
| Fortalecer | equipe | +25% | dano dos poderes e do ataque básico |
| Acelerar | equipe | +30% | velocidade do ataque básico |
| Espinhos | equipe | 35% | do dano recebido volta para o selvagem |
| Inspirar | equipe | −50% | recargas de quem entra na próxima troca (consome); a espera da troca também cai pela metade |
| Enfraquecer | selvagem | −25% | dano causado pelo selvagem |
| Atordoar | selvagem | até 1,5 s | para tudo, inclusive golpe pesado em carga |
| Provocar | selvagem | — | o golpe avisado mira o Runan, não o Domador |

**Acumulação:** efeito igual não soma. Aplicar de novo só renova a duração (fica a mais longa), com
teto de 12 s a partir de agora. Efeitos diferentes convivem.

**Atordoar:** quem já está atordoado não é atordoado de novo. Golpe com vários acertos não estica o
efeito e não dá para prender em cadeia. Chefe (Coroa) resiste.

## 4. Quem dá o quê

Atualizado no rework do repertório (22/12/2026, `docs/PODERES.md` §4). Os efeitos ficam no R, e no
F só quando são a cara do poder. Os Despertares (T) têm a versão turbinada (`docs/DESPERTAR.md`).

| Espécie | Classe | Efeitos de classe no kit |
|---|---|---|
| Bark | Guardião | Casca Grossa (R): Fortificar 6 s + Provocar 6 s. Entrada: Fortificar 5 s + Provocar 5 s |
| Bloomback | Guardião | Casulo de Espinhos (R): Espinhos 8 s. Entrada: Espinhos 6 s |
| Runebark (chefe) | Guardião | Casca Grossa (R): Fortificar + Provocar. Golpe Sísmico (F): Provocar 6 s. Entrada: Fortificar 5 s |
| Mossy | Suporte | Jardim (F): Fortalecer 8 s (mais as curas) |
| Chime | Suporte | Acorde (R): cura leve + Acelerar 8 s + Inspirar 8 s. Entrada: Acelerar 6 s |
| Shroom | Controlador | Nuvem Tóxica (R): Enfraquecer 3 s |
| Grumble | Controlador | Chuva de Pedras (F): Atordoar 1,2 s. Prisão (R): Enraizar |
| Loom | Controlador | Prisão (R) e Teia Gigante (F): Enraizar |
| Sylvar | Duelista | Marca do Caçador (R): Acelerar 6 s |
| Dewy | Duelista | Jato (R): Acelerar 6 s. Entrada: Acelerar 5 s |
| Wick, Eclipse, Void | Assaltante | Maldição (R): Vulnerável |

Ajustes de números feitos junto (dano e recarga): `docs/PODERES.md` §4.

## 5. Contra chefes e mini-chefes

- **Guardião:** Fortificar e Provocar tiram o golpe pesado do Domador. Contra chefe é o que mais segura.
- **Controlador:** o chefe resiste a Atordoar, mas Enfraquecer vale.
- **Suporte:** cura, Fortalecer e Inspirar valem para qualquer alvo.
- **Duelista e Assaltante:** são o dano, junto com Vulnerável e Marca.

## 6. Co-op (futuro)

Hoje o "time" é o do jogador (`Battle.Team`, atributos `Tm<Efeito>` no jogador). Para a luta em grupo,
o mesmo dicionário passa a ser do grupo. A regra de acumulação já serve para vários jogadores: dois
Suportes não dobram o Fortalecer, só renovam. Nada no cliente precisa mudar além de ler o atributo do
grupo.

## 7. Arte

Brasões e ícones dos efeitos: `docs/UI_ARTE.md`, Lote 7 (atlas `icons_6`).
