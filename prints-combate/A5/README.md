# A5 · Revisão visual no Studio

## Capturas na altura do jogador

As imagens 01 a 16 são prévias locais no pátio de treino. Usei os módulos do cliente, com câmera lateral, poses amostradas, tempos de exibição ajustados e HUD oculto. A bolha da prévia de escudo fica no modelo para mostrar a textura. Na luta ela protege o Domador, como aparece na imagem 22.

| Grupo | Imagens |
| --- | --- |
| Básicos | [Corpo a corpo](01_Melee.jpg) · [À distância](02_Ranged.jpg) · [Híbrido, fase de tiro](03_Hybrid.jpg) |
| Poderes | [Projétil](04_Projectile.jpg) · [Área](05_Area.jpg) · [Investida](06_Dash.jpg) · [Cura](07_Heal.jpg) · [Escudo](08_Shield.jpg) · [Raio](09_Beam.jpg) |
| Outras entregas | [Chuva](10_Rain.jpg) · [Zona](11_Zone.jpg) · [Invocação](12_Summon.jpg) · [Regeneração](13_Regen.jpg) · [Maldição](14_Hex.jpg) · [Erupção](15_Erupt.jpg) |
| Despertar | [Grande Concerto](16_Despertar.jpg) |

As imagens 17 a 24 mostram a sessão de jogo no boneco, com comandos normais e HUD ativo. Algumas usam câmera lateral. Os 27 poderes equipados cobrem 11 entregas. A prévia de cura direta usa também a definição de reserva Heal.

| Momento | Imagens |
| --- | --- |
| Luta | [Início](17_Treino.jpg) · [Chuva de Pedras](18_Poder.jpg) · [Aura pronta](19_Aura.jpg) · [Entrada do Chime](20_Troca.jpg) |
| Equipe | [Chime](21_Chime.jpg) · [Escudo e Fúria](22_Bark.jpg) · [T após a volta do Chime](23_T.jpg) · [Volta do Grumble](24_Grumble.jpg) |

## Checklist da seção 31 de ARCHITECTURE

- [x] Reuso de CreaturePose, Juice, CombatParticles, ShotFx, PowerFx, EntranceFx, SwapBanner e EssenceFx.
- [x] Escopo visual do GDD preservado.
- [x] Perfis em CreaturePose, kits em CombatKit e integração nos controladores do cliente.
- [x] Dados e balanceamento mantidos na configuração existente.
- [x] Autoridade do servidor e validações de rede inalteradas.
- [x] Sem novas operações críticas. O cliente controla a aura por seguidor e o disparo básico por época.
- [x] Limpeza de anexos, partículas e conexões temporárias. Reuso das listas de seguidores.
- [x] Persistência e compatibilidade preservadas, sem mudança de save ou protocolo.
- [ ] Desempenho e streaming parcialmente avaliados. Uma luta a 60 FPS em 120 quadros no Studio. Faltam três lutas próximas, celular e retorno de modelos após streaming.
- [x] Build do Rojo, SelfTest 16/16, galeria, 39 combinações de pose em 35 rigs, 27 poderes, 13 entradas e 13 Despertares em chamadas locais. Luta no boneco com Q/R/F, 1/2/3 e T. Faltam validação de contato sob latência, cancelamentos, desmaio e revisão das transições em combate de cada forma.

## Assets

Usei apenas sons de Config.Sfx e arte existente. Nenhum recurso novo obrigatório. Houve aviso intermitente da textura 115912563708957 do corpo do Grumble filhote no pré-carregamento. Na última execução apareceu apenas o aviso conhecido de 203785492.
