# Kit de vídeo promocional

Ferramentas reutilizáveis para trailers e reels do Runan Tamers.

| Arquivo | Para quê |
|---|---|
| `director.luau` | Câmera de cinema no Play (colar via execute_luau no Client): `shared.Director` com path, orbit, follow, dolly, shake, `clean` (esconde HUD e nomes) e `grade`. |
| `autotame.luau` | Luta até atordoar e doma um selvagem sozinho (`_G.target`, `_G.tameOpts`). |
| `sheet.sh` | Folha de contato com tempos: `sheet.sh video.mp4 out.png [fps] [colunas]`. |
| `music_trailer.py` | Gera a trilha épica (FluidSynth + soundfont + FX em numpy): `python music_trailer.py <fluidsynth.exe> <arquivo.sf2> <pasta_saida>`. |
| `edit_trailer.py` | Monta o vídeo 1080x1920: `python edit_trailer.py <pasta_raw> <musica.wav> <logo.png> <saida.mp4>`. Os cortes, textos e flashes ficam nas listas no topo. `REUSE=1` reaproveita os planos já renderizados; `ORIENT=land` gera a versão horizontal 1920x1080 (cena no centro e fundo desfocado). Transições entre planos via `tr` (xfade), quadros interpolados para 30 fps e planos renderizados em paralelo. |
| `thumbs.py` | Thumbs "versus" (herói x chefe) com logo e chamada, em 1920x1080 e 1080x1920: `python thumbs.py <heroi.png> <chefe.png> <logo.png> <pasta_saida>`. Ajuste HERO_BOX/BOSS_BOX para outros quadros. |
| `spec_horizontal.py` | Roteiro do trailer horizontal 16:9 (cenas em `raw_h`). Use com `SPEC=spec_horizontal.py`. |

## Captura
- Retrato: Device Simulator (`iphone_17_pro`, orientação Portrait) + `video_capture` do MCP (no máximo ~30 s por take). **Depois de gravar, restaurar o simulador** (LandscapeLeft e depois StopSimulation).
- O execute_luau do MCP volta o CameraType no fim de cada chamada. O director contorna isso ligando um RenderStep.
- O DataStore do Studio é real: um DevGrant altera o seu perfil de teste.
