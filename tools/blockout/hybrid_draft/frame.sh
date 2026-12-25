#!/usr/bin/env bash
# Кадр гибридом целиком: линии, проходы цветов и масок, свет Cycles, сборка, линии поверх.
#   bash tools/blockout/hybrid_draft/frame.sh КАМЕРА ФАЗА ПАПКА [ПОЗА]
#   КАМЕРА — frame_living_kitchen | frame_living_sofa; ФАЗА — day | morning | evening | night;
#   ПОЗА — tools/blockout/poses/<поза>.json (персонаж в кадре, вариант А).
# env: RES (1920,1080), CS (выборки Cycles), GAIN (яркость сборки), ONLY=comp — только сборка по готовым проходам;
#      ONLY=light — только свет Cycles и сборка (проходы цветов и линии уже в папке);
#      ONLY=nolight — всё, кроме света Cycles (свет из папки — мелкая правка геометрии без часового пересчёта);
#      NOLA=1 — без линий (они уже в папке);
#      DRESS=boxes|empty — одноразовый вид первого дня (tools/blockout/first_day.py).
# Рецепты фаз — скилл final-frame (.claude/skills/final-frame/SKILL.md), таблица «Рецепты фаз».
set -u
CAM=$1; PHASE=$2; OUT=$3; POSE=${4:-}
cd "$(dirname "$0")/../../.."
H=tools/blockout/hybrid_draft; B="/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"; F=${BLEND:-assets/_source/blockout/apartment_lit.blend}
export RES=${RES:-1920,1080}
export ALBS=${ALBS:-128}   # выборки прохода цветов: при 32 днём на полу и шторах видно зерно (22.12.2026)
[ "${DRESS:-}" = empty ] && export PCOFF=1   # компьютера ещё нет: от монитора не идёт свет
RX=${RES%,*}; RY=${RES#*,}
case $CAM in
  frame_living_kitchen) LAROOM="room=living cam=kitchen"
    case $PHASE in day|morning) CS=${CS:-2048};; esac;;
  # торшер в кадре: абажур светится зелёным, как его ткань (GLOWCOL — для всех светящихся в кадре; на кухне ленту
  # и подвес он перекрасил бы, поэтому только здесь). Разработчик 17.12.2026
  # углы дивана освещены только отражённым светом: при 1024 выборках денойзер оставляет тёмные крапины
  frame_living_sofa) LAROOM="room=living cam=sofa"; CS=${CS:-2048}; GLOW_ENV="GLOWCOL=0.28,0.36,0.14 GLOWCORE=1 BLOOM=0.3";;
  # дверь Джейн открыта: днём и утром её шторы просвечивают, как в её кадрах (иначе за Джейн чёрная комната)
  frame_corridor_entry) LAROOM="room=corridor cam=entry"
    export CURTSHEER=${CURTSHEER:-$(case $PHASE in day|morning) echo 0.1;; esac)}
    # днём и утром шторы Джейн чуть раздвинуты: из проёма её двери идёт дневной свет (разработчик, 21.12.2026)
    export CURTOPEN=${CURTOPEN:-$(case $PHASE in day|morning) echo 0.5;; esac)};;
  frame_corridor_room) LAROOM="room=corridor cam=room";;
  # лента под столом фиолетовая: свечение берёт цвет из прохода цветов, а не тёплый общий
  # рука Джейн в пятне настольной лампы: перепад света по фигуре мягче (JDIR 1), разработчик 18.12.2026
  # ночь (21.12.2026): перепад ещё мягче — бедро под столом уходило в чёрное; самое тёмное чуть приподнято;
  # картинка экранов ×2
  frame_jane) LAROOM="room=jane testchar=0"; GLOW_ENV="GLOWALB=1"; JDIR=${JDIR:-1.0}
    [ "$PHASE" = night ] && { JDIR=0.5; export ROOMLIFT=${ROOMLIFT:-0.05}; SCRK=${SCRK:-2}; }
    # день (21.12.2026): комната тёмная (графит, потолок) — яркость 24; шторы пропускают 10 % света неба;
    # все выборки Cycles в каждый пиксель — иначе в тёмных углах чёрные пятна денойзера
    [ "$PHASE" = day ] && [ -z "${GAIN:-}" ] && GAIN=24
    export CURTSHEER=${CURTSHEER:-$(case $PHASE in day|morning) echo 0.1;; esac)} NOADAPT=${NOADAPT:-1}
    case $PHASE in day|morning) CS=${CS:-2048};; esac;;
  # комната героя (21.12.2026): окно на юг, как у Джейн — днём солнца нет; все выборки в каждый пиксель
  # день без солнца (окно на ту же сторону, что у Джейн) — яркость 32 (разработчик)
  # торшер: абажур светится цветом своей ткани (из прохода цветов), как в гостиной
  frame_main|frame_pc) LAROOM="room=hero cam=${CAM#frame_}"; export NOADAPT=${NOADAPT:-1} CASEK=${CASEK:-0.35} SCRLIGHT=${SCRLIGHT:-3}
    GLOW_ENV="GLOWALB=1 GLOWCORE=1 BLOOM=0.3"
    case $PHASE in day|morning) CS=${CS:-2048};; esac
    [ "$PHASE" = day ] && [ -z "${GAIN:-}" ] && GAIN=32
    # утро: цвет света по рецепту, как у Джейн тем же утром (разработчик, 21.12.2026), темнее дня
    [ "$PHASE" = morning ] && [ -z "${GAIN:-}" ] && GAIN=16;;
  *) echo "нет настройки линий для $CAM"; exit 1;;
esac
# рецепты фаз: свет (SKY, SUN, PH) и сборка (GAIN, COOL, WINB, WB)
SUNV=0.1,0.55,-0.83,0; SUNCOL=1.0,0.82,0.58; SUNANG=0.6; PH=""; WB=""
case $PHASE in
  day)     SKY=0.6,0.72,0.95,4;    G=16;  COOL=0.2; WINB=0.9;  WB=1.55,1.3,0.97;;
  morning) SKY=0.55,0.7,1.0,3;     G=11;  COOL=0.3; WINB=1.15; SUNV=0.15,0.8,-0.5,14; SUNANG=3;;
  evening) SKY=0.75,0.6,0.65,0.8;  G=2.5; COOL=0.3; WINB=1.0;  WB=1.12,1.0,0.86; PH=ceiling=0;;
  night)   SKY=0.1,0.15,0.35,0.3;  G=1.2; COOL=0.3; WINB=0.7;  PH=pendant=0,ceiling=0;;
  *) echo "фаза: day | morning | evening | night"; exit 1;;
esac
# торшер (вечер, ночь): спад 1/r и малое пропускание абажура — комната темнее прежнего рецепта, яркость ×1.44
[ "$PHASE" = evening ] && [ "$CAM" = frame_living_sofa ] && G=3.6
[ "$PHASE" = night ] && [ "$CAM" = frame_living_sofa ] && G=1.7
# ночь кухни принята 22.12.2026 вариантом Б: с новым светом при 1.2 холодильник и угол уходили в чёрное
[ "$PHASE" = night ] && [ "$CAM" = frame_living_kitchen ] && G=1.7
G=${GAIN:-$G}
# диван днём с Джейн: щель между бедром и пледом уходила в чёрное — самые тёмные места чуть приподняты (22.12.2026)
[ "$PHASE" = day ] && [ "$CAM" = frame_living_sofa ] && [ -n "$POSE" ] && export SHLIFT=${SHLIFT:-0.04}
# кухня утром с Джейн: перепад света по фигуре мягче (JDIR 1.5) — ступни и рукав уходили в чёрное; подъём щелей; JRIM — без светлой кромки у волос и плеча на фоне тёмного угла (22.12.2026)
[ "$PHASE" = morning ] && [ "$CAM" = frame_living_kitchen ] && [ -n "$POSE" ] && { export SHLIFT=${SHLIFT:-0.04} JRIM=${JRIM:-1}; JDIR=${JDIR:-1.5}; }
# WBX — баланс белого сборки вместо рецепта фазы (подбор на глаз, ONLY=comp)
[ -n "${WBX:-}" ] && WB=$WBX
# коридор без окон: его лампы светят одинаково в любой фазе — баланс белого и холод сборки как у принятого
# вечера; от фазы меняется только свет из арки (разработчик 18.12.2026)
case $CAM in frame_corridor_*) WB=${WBX:-1.12,1.0,0.86}; COOL=0.3;; esac
# коридор: лампы так, чтобы при яркости фазы он выглядел как принятый день (5 Вт при 16)
export CORW=$(awk "BEGIN{print 5*16/$G}")
# экраны мониторов в проходе света: после сборки — свой цвет (картинка консоли), без засвета
# SCRK — множитель яркости картинки экрана (проба: Джейн ночью освещена мониторами ярче)
export SCRGLOW=$(awk "BEGIN{print 1.8*${SCRK:-1}/$G}") SCRWB=$WB
# день коридора принят 18.12 в виде «лампы 5 Вт, яркость 7»: дневной свет из арки и так светлит коридор
[ "$PHASE" = day ] && [ "${CAM#frame_corridor_}" != "$CAM" ] && [ -z "${GAIN:-}" ] && { G=7; export CORW=5; }
# утро коридора принято 18.12 так же: лампы как при яркости 11 (7,27 Вт), сборка 8
[ "$PHASE" = morning ] && [ "${CAM#frame_corridor_}" != "$CAM" ] && [ -z "${GAIN:-}" ] && { G=8; export CORW=7.27; }
# CORWX — мощность ламп коридора вместо рецепта (утро с погашенной лампой: CORWX=0)
[ -n "${CORWX:-}" ] && export CORW=$CORWX
DN=$OUT/notulle; LA=$OUT/la; mkdir -p $OUT $DN $LA
# кожа персонажа — смесь светлой и теневой текстуры по свету сцены, как во всех принятых кадрах: так персонаж
# лучше вписан в комнату (разработчик 17.12.2026); JALB=1 даёт светлую кожу спрайта
# ключ света персонажа замеряется в кадре (CELKEY), основа кожи — теневая текстура (JALB=0), тени cel вдвое
# контрастнее (JCEL=2 в сборке) — вариант 3, разработчик 18.12.2026
J=""; [ -n "$POSE" ] && J="JANE=$POSE CELKEY=1 JALB=${JALB:-0}"
log() { echo "$(date +%T) $*"; }
if [ "${ONLY:-}" != comp ]; then
  if [ "${ONLY:-}" != light ]; then
  # NOLA=1 — линии уже в папке (правка цвета материала: геометрия та же)
  [ -z "${NOLA:-}" ] && log линии
  PA=""; [ -n "$POSE" ] && PA="pose=$POSE"
  [ -z "${NOLA:-}" ] && "$B" -b $F --python tools/blockout/contour/la_apartment.py -- $LA frame lines $LAROOM res=$((RX*2)),$((RY*2)) phase=$PHASE $PA > $OUT/log_la.txt 2>&1
  log "цвета без тюля"
  env $J PH=$PH ALB_TULLE=0 WALL=A9BDD9 ALBEDO_ONLY=1 SUN=$SUNV SUNCOL=$SUNCOL "$B" -b $F --python $H/hybrid.py -- $CAM $PHASE $DN > $OUT/log_n.txt 2>&1
  log "цвета, cel, маски"
  env $J CEL=1 PH=$PH WALL=A9BDD9 MASK=1 ALBEDO_ONLY=1 SUN=$SUNV SUNCOL=$SUNCOL "$B" -b $F --python $H/hybrid.py -- $CAM $PHASE $OUT > $OUT/log_m.txt 2>&1
  cp $OUT/winmask.exr $OUT/winmask_keep.exr
  fi
  if [ "${ONLY:-}" != nolight ]; then
  log "свет Cycles"
  env ${POSE:+JANE=$POSE} PH=$PH REAL=1 FABRIC=0.3 WALL=A9BDD9 NOWIN=1 SKY=$SKY CS=${CS:-1024} SUN=$SUNV SUNCOL=$SUNCOL SUNANG=$SUNANG TULLE=0.5 "$B" -b $F --python $H/hybrid.py -- $CAM $PHASE $OUT > $OUT/log_l.txt 2>&1
  cp $OUT/winmask_keep.exr $OUT/winmask.exr
  fi
  grep -h -A6 Traceback $OUT/log_*.txt
fi
log сборка
# JDIR — перепад света Cycles по фигуре персонажа (сторона к лампе светлее), сильно размытый;
# JHAIRF — тень тёмных материалов персонажа (волосы) не глубже средней: иначе волосы чёрные как смоль (21.12.2026)
env ${POSE:+JANEMODE=A JHAIRF=${JHAIRF:-1.0} JCEL=${JCEL:-2} JTINT=0.5 JEDGE=0 JSOFT=1 JDIR=${JDIR:-2.5} JDIRR=120} ${GLOW_ENV:-} ${WB:+WB=$WB} BASE=1 FRAMEDIM=0.15 WINGRADE=1.1,1.0 "$B" -b --factory-startup --python $H/recomp.py -- $OUT $OUT $G $COOL $OUT/g.png $WINB r6 0 $DN 0.8 2>&1 | grep -A5 Traceback
LN=$LA/la_frame.png
if [ -n "$POSE" ]; then
  "$B" -b --factory-startup --python $H/strip_char_lines.py -- $LN $OUT/janemask_h.exr $LA/la_nochar.png > /dev/null 2>&1; LN=$LA/la_nochar.png
fi
"$B" -b --factory-startup --python tools/blockout/contour/combine_la.py -- $OUT/g.png $LN $LA/geo_frame.exr $OUT/frame.png > /dev/null 2>&1
log "готово: $OUT/frame.png"
