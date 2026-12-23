# Floresta

O portal do Hub deixa o jogador num canto: a clareira do portal, na borda sul (X 0, Z −484), de costas para o paredão de pedra. Daí a Floresta abre em leque e é livre para andar em qualquer direção. Ela é **semi-linear**: quanto mais longe do portal, em qualquer direção, mais perigosa a região (decisão do dono, 22/12/2026). O Runebark fica na ponta norte. Uma coluna de luz verde-dourada sai do Coração das Raízes e se vê desde o portal (`Decor.CrownBeacon`, modelo `Persistent` no streaming).

| Degrau | Região | Distância do portal | Nível | Perigo |
| --- | --- | --- | --- | --- |
| 1 | Bosque das Cerejeiras (em volta do portal) | 0–400 | 1–4 | Tranquilo |
| 2 | Brejo dos Vaga-lumes (oeste), Pinheiral da Neblina (leste) | ~500 | 4–8 | Desafiador |
| 2 | Clareira do Orvalho (miolo) | ~560 | 6–10 | Desafiador |
| 3 | Bosque de Âmbar, Mata Lunar | ~800 | 9–13 | Perigoso |
| 3 | Vale das Cascatas (leste), Bosque dos Cogumelos (oeste) | ~835 | 10–15 | Perigoso |
| 4 | Ravina das Sequoias, Floresta Sombria, Mata das Ruínas | ~1.100 | 14–19 | Muito perigoso |
| — | Coração das Raízes (chefe) | ~1.280 | 20 | Santuário |

Raridade, estrelas e variantes sobem junto com o degrau (`Config/ForestZones`). As Cerejeiras têm só comuns 1★, sem Colosso e sem poderes de selvagem (`WildTricks.OffZones`). Lendário selvagem só no último degrau. Números PROVISÓRIOS.

Uma trilha sai do portal para o norte e encontra o anel de trilhas. Placas de madeira (`Decor.Signs`, tábuas com a tag `RegionSign` e o atributo `Zone`) mostram nome, nível e perigo das regiões em cada direção; o texto é escrito no cliente (`RegionSignController`), em PT/EN. Placas: entroncamento sul (Orvalho ↑, Brejo, Pinheiral) e miolo, onde ficava o portal antigo (Coração das Raízes ↑, Mata Lunar, Âmbar).

População: cerca de 200 Runans, com cota por região em `ForestZones.Share`, proporcional à área. Os pontos de spawn são gerados por região ao abrir o servidor, e não nascem Runans num raio de 58 studs do portal (`Forest.Entrance`). O acampamento anterior está guardado em `ServerStorage.Archive.CampBeforeSouth`, junto com os props retirados da clareira nova.

Os ajustes ficam em `src/shared/Config/ForestZones.luau` e `Config/Levels.luau`. A função `at` identifica a região do jogador e a função `habitat` exclui a clareira do portal e o acesso ao santuário.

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

As oito regiões aparecem em `ForestZones.at` e têm Runans (ver tabela de degraus acima). As pastas em `Workspace.World.Wildlands` ficam fora do modelo atômico da floresta central para permitir carregamento por proximidade.

## Coração das Raízes e Runebark

O subbioma começa após as ruínas, perto de Z 590. A arena fica em X 0, Z 722, cercada de árvores, raízes e cipós luminosos. A mata ao redor e a arena são reservadas ao miniboss.

O marcador `Workspace.World.Biomes.Forest.Decor.Crown.MinibossSpawn` recebe um único Runebark por servidor, fora da população comum. O modelo com seis ossos está em `ReplicatedStorage.Assets.RiggedCreatures.Runebark` (asset 117035636758447). Tem 12 studs na arena e 4,4 como companheiro.

O combate dura até 80 segundos. Espinhos marca o Domador, Punho de Carvalho marca o líder e Abalo Ancestral atinge o centro da arena. Na metade da vida, a fúria acelera os ataques e adiciona duas áreas laterais aos espinhos. Abaixo de 30% o chefe fica atordoado. O Domador pode finalizar com duas Faíscas ou se aproximar para domar.

Cada vitória por finalização dá uma Fruta-Estrela de quatro estrelas, respeitando o limite do inventário. A captura exige a fruta e seis acertos. O segundo erro encerra a tentativa. A fruta só é consumida no sucesso. O chefe reaparece 90 segundos depois da derrota ou captura. Os ajustes principais ficam em `src/shared/Config/Runebark.luau`. Eventos globais continuam em planejamento.

## Manutenção no Studio

O cenário fica no place. O Rojo sincroniza os scripts. Para verificar o mapa, execute `tools/check_forest.luau` em Edit e confira a lista `issues`.

Para reconstruir, use uma cópia do place com a biblioteca de arte e o Rojo conectado. Execute `tools/build_wildlands.luau` em Edit para preparar o terreno da arena, depois `tools/build_forest.luau`, depois `tools/fit_colliders.luau` (colisões das árvores e dos objetos sólidos) e por fim a verificação. A reconstrução substitui as pastas geradas e refaz o terreno da região, inclusive alterações manuais posteriores. A primeira versão do cenário anterior fica em `ServerStorage.Archive.ForestBeforeHabitats`. A cópia do terreno anterior à expansão fica em `ServerStorage.Archive.BeforeWildlands.Terrain`, com a origem em células no atributo `Corner` da pasta. A versão de 2.048 studs ficou arquivada em `ServerStorage.Archive.Forest2048`, com as tags de jogo removidas das cópias.
