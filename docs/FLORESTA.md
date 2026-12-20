# Floresta

Do acampamento, atravesse a ponte. A passarela cruza o lago central. As trilhas das margens passam pela Mata Lunar e pelo Bosque de Âmbar. Para encontrar o Runebark, siga além do lago, atravesse os pórticos das ruínas e passe sob os arcos de raízes.

| Região | Direção | Vida e dano selvagem | Ouro por vitória | Peso de população |
| --- | --- | --- | --- | --- |
| Clareira do Orvalho | Entrada | 1× | 1× | 6 |
| Bosque de Âmbar | X positivo | 1,12× | 1,25× | 5 |
| Mata Lunar | X negativo | 1,25× | 1,60× | 4 |

Os pesos distribuem os 14 a 18 selvagens entre as regiões. Cada uma tem 24 pontos possíveis. A clareira recebe espécies passivas. O Void só pode nascer na Mata Lunar dentro da Floresta. Os bônus regionais terminam na captura.

Os ajustes ficam em `src/shared/Config/ForestZones.luau`. A função `at` identifica a região do jogador. A função `habitat` exclui também o acampamento e o acesso ao santuário dos pontos válidos para encontros comuns.

## Trilhas de exploração

Oito saídas conectam a mata central ao circuito externo. A trilha contorna o centro (X 0, Z 144) a uma distância que varia entre 402 e 498 studs. O relevo sobe até uma borda de pedra, com diâmetro total de 1.536 studs. O jogador vê o nome da região ao permanecer nela por pelo menos 0,75 segundo. Não há placas de divisa.

| Região | Ponto de referência (X, Z) | Paisagem |
| --- | --- | --- |
| Vale das Cascatas | 450, 144 | Lago e queda d’água entre árvores e rochedos |
| Ravina das Sequoias | 328, 472 | Encostas altas, coníferas gigantes e troncos caídos |
| Mata das Ruínas | 0, 546 | Pórticos de pedra com musgo e hera |
| Floresta Sombria | -328, 472 | Raízes expostas, cipós e árvores secas |
| Bosque dos Cogumelos | -450, 144 | Cogumelos gigantes e esporos luminosos |
| Brejo dos Vaga-lumes | -308, -164 | Alagados, taboas e vaga-lumes |
| Bosque das Cerejeiras | 0, -354 | Flores, pétalas e colinas baixas |
| Pinheiral da Neblina | 308, -164 | Pinhais altos e bancos de neblina |

As oito regiões aparecem em `ForestZones.at` e ficam fora de `habitat`. Não recebem encontros por enquanto. As pastas em `Workspace.World.Wildlands` ficam fora do modelo atômico da floresta central para permitir carregamento por proximidade.

## Coração das Raízes e Runebark

O subbioma começa após as ruínas, perto de Z 590. A arena fica em X 0, Z 722, cercada de árvores, raízes e cipós luminosos. A mata ao redor e a arena são reservadas ao miniboss.

O marcador `Workspace.World.Biomes.Forest.Decor.Crown.MinibossSpawn` recebe um único Runebark por servidor, fora da população comum. O modelo com seis ossos está em `ReplicatedStorage.Assets.RiggedCreatures.Runebark` (asset 117035636758447). Tem 12 studs na arena e 4,4 como companheiro.

O combate dura até 80 segundos. Espinhos marca o Domador, Punho de Carvalho marca o líder e Abalo Ancestral atinge o centro da arena. Na metade da vida, a fúria acelera os ataques e adiciona duas áreas laterais aos espinhos. Abaixo de 30% o chefe fica atordoado. O Domador pode finalizar com duas Faíscas ou se aproximar para domar.

Cada vitória por finalização dá uma Fruta-Estrela de quatro estrelas, respeitando o limite do inventário. A captura exige a fruta e seis acertos. O segundo erro encerra a tentativa. A fruta só é consumida no sucesso. O chefe reaparece 90 segundos depois da derrota ou captura. Os ajustes principais ficam em `src/shared/Config/Runebark.luau`. Eventos globais continuam em planejamento.

## Manutenção no Studio

O cenário fica no place. O Rojo sincroniza os scripts. Para verificar o mapa, execute `tools/check_forest.luau` em Edit e confira a lista `issues`.

Para reconstruir, use uma cópia do place com a biblioteca de arte e o Rojo conectado. Execute `tools/build_wildlands.luau` em Edit para preparar o terreno da arena, depois `tools/build_forest.luau`, depois `tools/fit_colliders.luau` (colisões das árvores e dos objetos sólidos) e por fim a verificação. A reconstrução substitui as pastas geradas e refaz o terreno da região, inclusive alterações manuais posteriores. A primeira versão do cenário anterior fica em `ServerStorage.Archive.ForestBeforeHabitats`. A cópia do terreno anterior à expansão fica em `ServerStorage.Archive.BeforeWildlands.Terrain`, com a origem em células no atributo `Corner` da pasta. A versão de 2.048 studs ficou arquivada em `ServerStorage.Archive.Forest2048`, com as tags de jogo removidas das cópias.
