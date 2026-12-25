#!/bin/bash
# Редкие далёкие звуки для квартиры: вырезаны из принятых записей улицы и парка, ничего не синтезируется
# (docs/art/sound-list.md, «Тихая квартира»). Запуск из корня проекта: bash tools/audio/cut_far_sounds.sh
set -e
A=assets/audio
# Машина: подъём шума на стыке круга (конец записи и её начало), плавно из тишины и обратно в тишину.
ffmpeg -v error -y -stream_loop 1 -i $A/amb_street_day.wav -af "atrim=30.5:42.5,asetpts=N/SR/TB,afade=t=in:d=4:curve=qsin,afade=t=out:st=6:d=6:curve=qsin" -ac 1 -c:a pcm_s16le $A/sfx_far_car.wav
# Птица: свист и щебет в ответ вместе с воздухом вокруг, около четырёх секунд. Одиночный свист в полсекунды без фона
# похож на звук интерфейса (25.12.2026). Низ (дорога) срезан, верх приглушён, как издалека; края плавные.
ffmpeg -v error -y -i $A/amb_park_day.wav -af "atrim=19.3:23.2,asetpts=N/SR/TB,highpass=f=1900:p=2,highpass=f=1900:p=2,lowpass=f=4800,afade=t=in:d=1.1:curve=qsin,afade=t=out:st=2.6:d=1.3:curve=qsin,volume=8dB" -ac 1 -c:a pcm_s16le $A/sfx_far_bird.wav
