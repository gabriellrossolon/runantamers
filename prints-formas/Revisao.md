# Runan Tamers · revisão visual de 21/12/2026

Abra [o índice local](index.html) para comparar os prints. Os nomes dos arquivos individuais seguem PoseKey. Runebark corresponde a Thorg.

## Mudanças em src/client

| Arquivo | Alteração |
| --- | --- |
| Lib/FormFx.luau | Cadastro de 27 formas, pontos em ossos, partículas, luz, seda, LOD e projeção de texturas nas prévias. |
| Lib/CreaturePose.luau | Inicia e atualiza os efeitos para selvagens, seguidores, batalha e galeria. Ajusta alcance, altura, cadência, movimento do casulo, canto do Chime, saltos do Dewy, defesa e apoio de Thorg. |
| Controllers/WorldFxController.luau | Usa o limite de fúria existente inclusive ao carregar Thorg ferido. Ajusta o apoio de quadrúpedes no bote, evita inclinação dupla do chefe e repassa o estágio ao aviso de troca. |
| Controllers/EvolutionController.luau | Liga o efeito na revelação, enquadra a nova forma de frente em três quartos e controla o campo de visão pelo Juice. |
| Controllers/BattleController.luau | Efeitos nos retratos da equipe. |
| Controllers/BestiaryController.luau | Efeitos nas formas reveladas, preservando as silhuetas ocultas. |
| Controllers/InventoryController.luau | Efeitos nas prévias do estábulo. |
| Controllers/FusionController.luau | Efeitos nas prévias de ascensão. |
| Controllers/LabController.luau | Efeitos nas prévias do laboratório. |
| UI/SwapBanner.luau | Retrato com o estágio correto e seus efeitos. |
| UI/TameReveal.luau | Liga os efeitos no retrato da captura. |

Sem alterações em pesos, assets, catálogo, servidor, economia, dano, save ou regras de evolução. Nenhum texto novo dentro do jogo.

## Verificação

- Build local com Rojo 7.7.1 e Play no Studio. As imagens individuais usam clones da galeria em escala de estágio, com a câmera a 4,6 studs do piso. A maior diferença absoluta entre a base da caixa em repouso e o topo do disco foi 0,00028 stud antes de aplicar a pose. A caixa não mede os vértices deformados.
- Para comparar passada, ataque e guarda, usei clones a quatro studs de altura e as funções advance e sample. Os quadros são amostras dos movimentos. A menor folga calculada da caixa dos flutuantes foi 0,124 stud nessa escala, incluindo inclinações de ataque e guarda. O valor não inclui movimentos adicionais de habilidades.
- Testei as 27 formas a 30, 110, 180 e novamente 40 studs. Conferi LOD, vínculo ao osso, luzes e trilha. Foram 214 instâncias adicionais no conjunto, no máximo 22 por modelo. A contagem se manteve por 90 atualizações e ao reaplicar a pose. Nas 27 prévias, a projeção foi visível e sobraram zero imagens de efeito depois da destruição dos clones.
- Combate real no Play com Bark Adulto contra o boneco da cidade. A equipe carregada também tinha Mossy Adulto e Grumble Adulto. As cinco linhas novas estavam nos assets e fora de Config.Species. Não testei luta real com elas.
- Acionei a função de cinema em uma cópia temporária do controlador no cliente. Bark e Loom passaram de Filhote para Jovem. Para Loom, a cópia aplicou a escala do estágio no lugar da consulta de variante e raridade ausentes. Não disparei ganho de nível, evento de servidor nem gravação de progresso para testar a cena.

## Para o Claude

- Galeria, todos os terrestres, repouso e caminhada. O disco tem espessura 0,30 e centro 0,05 acima do piso. Pad e Pos ficam no piso, 0,20 stud abaixo da face superior. Corrigi a referência dos clones apenas no Play para as capturas. O controlador da galeria permanece reservado.
- Thorg, patas dianteiras, impacto. A pose translacionava o corpo para baixo e inclinava o tronco ao mesmo tempo. Retirei o mergulho do apoio no impacto e conferi de novo em attack3.jpg.
- Não consegui atribuir deformação inequívoca aos pesos nos quadros inspecionados. As peças rígidas intencionais foram preservadas. Repetir a inspeção em movimento contínuo após reinstalar os rigs, em especial nas garras durante golpes e nos apoios em curvas e arrancadas. Os quadros não comprovam ausência total de deslizamento.

## Limites

Sem teste em celular físico, multiplayer, rede adversa ou perfil de GPU. A prévia usa imagens projetadas em vez de simulação volumétrica e não reproduz a iluminação do mundo. A rotação do halo é visual, sem mover a malha rígida. A fúria usa a fase existente, mas não acompanhei uma luta completa contra Thorg até essa transição.
