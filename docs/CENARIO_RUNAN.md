# Cenário de Runan

A biblioteca `ServerStorage.ArtLibrary.RunanGrove` contém modelos originais texturizados. As casas de madeira e as cores dos Runans orientam o conjunto. Os volumes são arredondados, as folhas têm sombras pintadas, as raízes se abrem junto ao chão e as pedras recebem musgo nas bordas superiores.

## Aplicação

1. Abra o lugar em modo Edit. Se estiver reconstruindo o cenário, conclua a vila, a floresta, as regiões externas e o ajuste das colisões primeiro.
2. Confira se a biblioteca está presente. Em outro arquivo do Studio, restaure os modelos da tabela em `ServerStorage.ArtLibrary.RunanGrove` com os nomes da primeira coluna e a malha principal definida como `PrimaryPart`.
3. Execute `tools/dress_runangrove.luau` na barra de comando. O script recompõe a decoração da praça, da feira, dos jardins e das regiões naturais. As posições, rotações e variações derivam das coordenadas de cada peça.
4. Para remover a decoração, execute o mesmo script com `RESTORE = true`. A biblioteca permanece disponível. Para reconstruir uma região com os geradores antigos, retire a decoração antes e reaplique depois.

As peças novas recebem o atributo `RunanGroveArt` e ficam sem colisão, toque ou consulta por raio. Os originais ocultos preservam colisões e referências do jogo. Os atributos `GroveOld…` guardam a aparência anterior. Evite editar as peças geradas individualmente, pois o script as recria.

## Biblioteca

| Modelo | Uso | ID de modelo |
| --- | --- | --- |
| `oak` | Carvalho de folhas largas | 115453930478104 |
| `magic` | Árvore de lanternas | 84505343725038 |
| `pine` | Pinheiro ornamental | 127797700966810 |
| `fir` | Conífera silvestre | 71267665844677 |
| `blossom` | Cerejeira e variação de outono | 103248144848540 |
| `bush` | Arbusto florido | 102116217717191 |
| `stone` | Pedra com brotos | 103322492396055 |
| `crag` | Rocha baixa com musgo | 77894934799381 |
| `cap` | Cogumelo de chapéu curvo | 102494838152285 |
| `stall` | Barraca de frutas | 133489525690270 |
| `hat` | Chapéu de palha da vila | 128051414939509 |
| `island` | Ilha do moinho | 93540139532078 |
| `balloon` | Balão de viagem | 74996528729058 |
| `clinic` | Torre da casa de cura | 113302058983133 |
| `herbs` | Floreira da botica | 79413006840575 |
| `snag` | Árvore seca do Oco | 90575486756331 |
| `stump` | Toco com samambaia | 132952980232050 |
| `logwood` | Tronco caído com musgo | 101763141412897 |
| `bench` | Banco da fonte e do hospital | 101163681507180 |
| `hay` | Fardo de feno | 99396379838286 |
| `floret` | Margaridas, papoulas e flores altas | 115729703911627 |
| `poppy` | Folhagem com flores de cobertura | 122537801501033 |

## Revisão do mapa

Execute `tools/review_map.luau` após montar a vegetação, o hospital e as ruas. O script reaplica a revisão sem acumular cópias. Ele ajusta a colisão dos dois arbustos da praça e reposiciona duas árvores deslocadas junto com suas colisões. Os demais modelos usam os volumes de colisão originais.

Antes de reconstruir uma camada anterior, desfaça esta revisão com `RESTORE = true`. Após a reconstrução, reaplique a revisão e execute `tools/check_forest.luau` e `tools/check_hospital_roads.luau` em Edit.

## Ligações da vila

Execute `tools/connect_village.luau` em Edit após a revisão do mapa. A pasta `Roads.VillageLinks` contém os novos ramais. As peças originais alteradas guardam as propriedades anteriores nos atributos `BeforeLink…`.

Depois execute `tools/soften_paths.luau` para misturar os materiais da trilha, do curral e dos portais. Finalize com `tools/plant_village.luau`. Os canteiros ficam em `Hub.Gardens.FlowerBorders`. As caixas antigas e as coordenadas das células de tijolo convertidas em grama ficam em `ServerStorage.VillagePlantersBackup`.

Para reconstruir as ruas, execute os três scripts com `RESTORE=true` em ordem inversa, começando por `plant_village`, seguido de `soften_paths` e depois `connect_village`. Reaplique na ordem normal após a reconstrução.

Execute `tools/check_village_links.luau` para verificar as ligações. O teste parte da praça, percorre uma grade de um stud sobre o piso visível, confere as colisões e os desníveis e aceita chegadas a até dois studs de cada alvo. O resultado esperado é uma lista `unreachable` vazia. O teste não simula a movimentação de um avatar.

## Hospital e caminhos da vila

Com o hospital, a praça e o terreno atuais montados, execute `tools/dress_hospital_roads.luau` em Edit. O script usa as coordenadas da vila centrada em (0, 0, -3000). A decoração da fachada e o calçamento ficam em pastas `VilaDasErvas` dentro de `Hospital` e `Roads`. Execute com `RESTORE = true` para remover esses dois conjuntos e recuperar as propriedades originais. O piso decorativo preserva a pintura e as colisões do terreno. A placa mantém o caminho usado pelo controlador de idiomas.

## Céu e vida ambiente

Execute `tools/build_runansky.luau` em Edit para configurar a atmosfera, o vento e as nuvens. O fundo usa as seis imagens do céu anterior. A primeira execução guarda o Sky original na biblioteca. Os modelos do horizonte ficam em `ReplicatedStorage.Assets.RunanSky`.

Em Play, `AmbienceController` anima o balão, as ilhas e os efeitos próximos ao jogador. A tag `RunanFlowers` atrai borboletas. Os efeitos diminuem no combate e em aparelhos com toque sem teclado e ficam suspensos durante as cenas cinematográficas.

Os scripts de montagem em `tools` atuam no mapa do Studio. O build Rojo por si só não reconstrói o terreno nem a biblioteca de arte.
