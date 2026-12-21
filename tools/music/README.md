# Trilha sonora original

`runan_music.py` compõe e renderiza as músicas do jogo, sem nada licenciado de terceiros. As faixas APM antigas geravam Content ID em vídeos de gameplay.

```
python runan_music.py <fluidsynth.exe> <MuseScore_General.sf2> <pasta_saida> [explore1 explore2 battle1 battle2]
```

- Dependências: FluidSynth 2.x, MuseScore_General.sf2 (licença MIT), ffmpeg no PATH e Python com numpy, scipy e mido. As cópias locais ficam em `temp/audio-tools/`, que não vai para o git.
- Saída: `.wav` para ouvir e `.ogg` para enviar ao Roblox. Tudo sai masterizado em -14 LUFS, com pico abaixo de -1 dBFS.
- Todas as faixas saem em loop perfeito. O último trecho de cada uma prepara a volta ao começo, sem final nem fade. A emenda é testada e aparece no log como `emenda`, que deve ficar < 1x.
- Cada faixa é uma função (`explore1()` etc.) com acordes, melodias e arranjo por seção. Para criar uma faixa nova, copie uma função e registre em `TRACKS`.
- Depois de enviar, coloque os IDs em `src/shared/Config/Music.luau`.
