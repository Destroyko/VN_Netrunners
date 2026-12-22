#!/usr/bin/env bash
# Кадры палаты гибридом (вступление): wake — проснулся, talk — разговор, exit — выписка.
#   bash tools/blockout/hybrid_draft/ward/ward_frame.sh ПАПКА [wake,talk,exit]
# env: RES (960,540), CS (выборки Cycles), GAIN, WB, WINB; ONLY=comp — только сборка; ONLY=lines — линии и сборка.
# Файл палаты открывается и не сохраняется. Ракурсы и мелкие правки сцены — ward_cams.py.
set -u
OUT=$(cygpath -m "$1"); NAMES=${2:-wake,talk,exit}
cd "$(dirname "$0")/../../../.."; H=tools/blockout/hybrid_draft
B="/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"; F=assets/_source/blockout/hospital_ward.blend
mkdir -p $OUT
if [ -z "${ONLY:-}" ]; then
  "$B" -b $F --python $H/ward/ward_hybrid.py -- $OUT $NAMES > $OUT/log_h.txt 2>&1; grep -A8 Traceback $OUT/log_h.txt
fi
for n in ${NAMES//,/ }; do D=$OUT/$n
  if [ "${ONLY:-}" != comp ]; then
    "$B" -b $F --python $H/ward/ward_lines.py -- $OUT $n > $OUT/log_la_$n.txt 2>&1; grep -A8 Traceback $OUT/log_la_$n.txt
  fi
  env BASE=1 WB=${WB:-1.18,1.05,0.9} FRAMEDIM=0.15 GLOWALB=1 GLOWCORE=0.9 BLOOM=0.15 "$B" -b --factory-startup --python $H/recomp.py -- $D $D ${GAIN:-5.5} 0.2 $D/g.png ${WINB:-0.9} r6 > $D/log_c.txt 2>&1; grep -A8 Traceback $D/log_c.txt
  "$B" -b --factory-startup --python tools/blockout/contour/combine_la.py -- $D/g.png $D/la_frame.png $D/geo_frame.exr $D/frame.png > $D/log_k.txt 2>&1; grep -A8 Traceback $D/log_k.txt
done
