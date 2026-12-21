#!/usr/bin/env bash
# Folha de miniaturas de um clipe para revisão: sheet.sh <video> <saida.png> [fps=2] [colunas=8]
# Cada miniatura leva o tempo (s) no canto.
in="$1"; out="$2"; fps="${3:-2}"; cols="${4:-8}"
dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$in")
rows=$(python -c "import math;print(max(1,math.ceil(float('$dur')*$fps/$cols)))")
ffmpeg -hide_banner -loglevel error -y -i "$in" -vf "fps=$fps,scale=200:-1,drawtext=fontfile='C\:/Windows/Fonts/arialbd.ttf':text='%{pts\:flt\:2}':x=4:y=4:fontsize=20:fontcolor=yellow:box=1:boxcolor=black@0.6,tile=${cols}x${rows}" -frames:v 1 "$out"
echo "$out ($dur s)"
