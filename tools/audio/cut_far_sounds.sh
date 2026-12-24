#!/bin/bash
# Редкие далёкие звуки для квартиры: вырезаны из принятых записей улицы и парка, ничего не синтезируется
# (docs/art/sound-list.md, «Тихая квартира»). Запуск из корня проекта: bash tools/audio/cut_far_sounds.sh
set -e
A=assets/audio
# Машина: подъём шума на стыке круга (конец записи и её начало), плавно из тишины и обратно в тишину.
ffmpeg -v error -y -stream_loop 1 -i $A/amb_street_day.wav -af "atrim=30.5:42.5,asetpts=N/SR/TB,afade=t=in:d=4:curve=qsin,afade=t=out:st=6:d=6:curve=qsin" -ac 1 -c:a pcm_s16le $A/sfx_far_car.wav
# Птица: одиночный свист; всё ниже него (ветер, дорога) срезано, края приглушены.
ffmpeg -v error -y -i $A/amb_park_day.wav -af "atrim=20.6:21.12,asetpts=N/SR/TB,highpass=f=2100:p=2,highpass=f=2100:p=2,lowpass=f=5200,afade=t=in:d=0.06,afade=t=out:st=0.4:d=0.12,volume=8dB" -ac 1 -c:a pcm_s16le $A/sfx_far_bird.wav
