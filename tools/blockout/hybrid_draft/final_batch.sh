#!/usr/bin/env bash
# Финальные кадры игры пачками по 1–2 часа: по одному, 1920×1080. Запускать только по слову разработчика.
# Состав пачек и что стоит в игре сейчас — docs/art/render-list.md.
#   bash tools/blockout/hybrid_draft/final_batch.sh 1        — пачка 1 (номера 1–7); кончилась — очередь остановилась
#   LIST=1 bash … 1                                          — только показать пачку, ничего не считать
#   PICK='corridor|ward' bash … 1                            — только кадры, чьё имя подходит под выражение
#   RES=320,180 CS=16 GAME=0 DEST=… bash … 1                 — проверить саму очередь на крошечных кадрах, не трогая игру
# Готовый кадр пропускается, поэтому прерванную пачку продолжает тот же запуск. Ошибка в одном кадре остальные не
# останавливает. Мягкая остановка после текущего кадра — создать файл renders/final/STOP. Итог —
# renders/final/frames/<имя игры>.png, он же сразу встаёт в игру (final_install.py; GAME=0 — не ставить). Проходы —
# renders/final/work/<имя>/ (правка сборки без рендера: ONLY=comp у frame.sh), журнал — renders/final/batch<номер>.log.
# Пока очередь идёт, компьютер не засыпает (настройки питания не меняются); кончилась — засыпает как обычно.
set -u
{   # скобки: bash читает файл целиком до запуска, и правка скрипта во время ночи очередь не ломает
BATCH=${1:?номер пачки: 1–7}
cd "$(dirname "$0")/../../.."
H=tools/blockout/hybrid_draft
DEST=${DEST:-$(cygpath -m "$PWD")/assets/_source/blockout/renders/final}
mkdir -p "$DEST/work" "$DEST/frames"; LOG=$DEST/batch$BATCH.log
export RES=${RES:-1920,1080}
say() { echo "$(date '+%d.%m %T') $*" | tee -a "$LOG"; }
OK=0; BAD=0; N=0
install() { [ "${GAME:-1}" = 0 ] || python $H/final_install.py "$DEST/frames" "$@" 2>&1 | tee -a "$LOG"; }
stopped() { [ -e "$DEST/STOP" ] && { [ -n "${SAID:-}" ] || say "остановлено файлом STOP"; SAID=1; }; }
# кадр ИМЯ КАМЕРА ФАЗА [ПОЗА] [ПЕРЕМЕННАЯ=значение …]; LINES=<имя> — линии того же вида уже посчитаны там
frame() {
  local name=$1 cam=$2 phase=$3 pose=${4:-}; shift 3; [ $# -gt 0 ] && shift
  [[ $name =~ ${PICK:-.} ]] || return
  N=$((N+1)); [ -n "${LIST:-}" ] && { echo "$N. $name — $cam $phase $pose $*"; return; }
  [ -s "$DEST/frames/$name.png" ] && { say "есть: $name"; OK=$((OK+1)); return; }
  stopped && return
  local w=$DEST/work/$name t0=$SECONDS nola="" v; mkdir -p "$w"
  for v in "$@"; do case $v in LINES=*) local src=$DEST/work/${v#LINES=}/la
    [ -s "$src/la_frame.png" ] && { rm -rf "$w/la"; cp -r "$src" "$w/la"; nola="NOLA=1"; };; esac; done
  rm -f "$w/frame.png"
  say "начат: $name"
  env "$@" $nola bash $H/frame.sh "$cam" "$phase" "$w" $pose > "$w/log.txt" 2>&1
  if [ -s "$w/frame.png" ] && ! grep -q Traceback "$w"/log*.txt; then
    cp "$w/frame.png" "$DEST/frames/$name.png"; OK=$((OK+1)); say "готов: $name, $(((SECONDS-t0)/60)) мин $(((SECONDS-t0)%60)) с"
    install "$name"
  else BAD=$((BAD+1)); say "ОШИБКА: $name, смотри $w/log.txt"; fi
}
ward() {
  [[ bg_ward =~ ${PICK:-.} ]] || return
  N=$((N+1)); [ -n "${LIST:-}" ] && { echo "$N. палата: bg_ward_wake_sharp, bg_ward_talk, bg_ward_exit"; return; }
  [ -s "$DEST/frames/bg_ward_exit.png" ] && { say "есть: палата"; return; }
  stopped && return
  say "начат: палата, три кадра"; local w=$DEST/work/ward n
  CS=${CS:-1024} bash $H/ward/ward_frame.sh "$w" > "$DEST/work/ward.txt" 2>&1
  for n in wake talk exit; do
    if [ -s "$w/$n/frame.png" ]; then cp "$w/$n/frame.png" "$DEST/frames/bg_ward_$([ $n = wake ] && echo wake_sharp || echo $n).png"
    else BAD=$((BAD+1)); say "ОШИБКА: палата $n, смотри work/ward.txt"; fi
  done; say "палата закончена"
  install bg_ward_wake_sharp bg_ward_talk bg_ward_exit
}
if [ -z "${LIST:-}" ]; then
  if ! mkdir "$DEST/.lock" 2>/dev/null; then echo "очередь уже идёт (или оборвалась: тогда удали $DEST/.lock)"; exit 1; fi
  # не давать системе уснуть, пока жив этот процесс
  powershell -NoProfile -WindowStyle Hidden -Command "\$k=Add-Type -PassThru -Name K -Namespace N -MemberDefinition '[DllImport(\"kernel32.dll\")] public static extern uint SetThreadExecutionState(uint f);'; while(\$true){[void]\$k::SetThreadExecutionState([uint32]2147483649); Start-Sleep 50}" & AWAKE=$!
  trap 'kill $AWAKE 2>/dev/null; rmdir "$DEST/.lock" 2>/dev/null' EXIT
  say "пачка $BATCH, размер $RES"
fi
# комната героя: сначала «ПК включён», из него берутся линии для «выключен»
hero() {
  local p; for p in evening night day morning; do
    frame bg_room_$1_${p}_pc_on frame_$1 $p
    frame bg_room_$1_${p}_pc_off frame_$1 $p "" PCOFF=1 LINES=bg_room_$1_${p}_pc_on
  done
}
# пустая комната нужна и там, где есть Джейн: в разговоре за спрайтом стоит размытый кадр без неё
case $BATCH in
  1) ward                                                                  # день 1: пролог и вечер у Джейн
     frame bg_corridor_arrival_jane frame_corridor_entry day jane_door_greet DRESS=boxes
     frame bg_corridor_arrival frame_corridor_entry day "" DRESS=boxes
     frame bg_room_empty frame_main day "" DRESS=empty
     frame bg_corridor_evening frame_corridor_room evening
     frame bg_roommate_room_evening_bed frame_jane evening jane_bed_book
     frame bg_roommate_room_evening frame_jane evening;;
  2) hero main;;                                                           # комната героя, общий вид
  3) hero pc;;                                                             # комната героя, за ПК
  4) frame bg_corridor_night frame_corridor_room night                     # ночь дня 1 и утро дня 2
     frame bg_corridor_morning frame_corridor_room morning
     frame bg_kitchen_morning_sitting frame_living_kitchen morning jane_kitchen_coffee
     frame bg_kitchen_morning frame_living_kitchen morning
     frame bg_corridor_day frame_corridor_room day;;
  5) for p in day evening night; do frame bg_kitchen_$p frame_living_kitchen $p; done
     for p in evening night; do frame bg_living_$p frame_living_sofa $p; done;;
  6) for p in day morning; do frame bg_living_$p frame_living_sofa $p; done
     frame bg_living_day_sofa frame_living_sofa day jane_sofa_phone
     for p in day morning; do frame bg_roommate_room_$p frame_jane $p; done;;
  7) # ночью мониторы горят и без неё: герой застаёт её за ПК
     frame bg_roommate_room_night frame_jane night "" PCON=1
     frame bg_roommate_room_night_at_pc frame_jane night jane_pc_focus
     frame bg_roommate_room_night_at_pc_knees frame_jane night jane_pc_knees;;
  *) echo "нет такой пачки: $BATCH"; exit 1;;
esac
if [ -z "${LIST:-}" ] && [ "${GAME:-1}" != 0 ]; then
  # картинки, пришедшие мимо редактора, Godot видит только после импорта
  GODOT=$(ls -d "$(cygpath "$LOCALAPPDATA")"/Microsoft/WinGet/Packages/GodotEngine*/Godot*_console.exe 2>/dev/null | tail -1)
  timeout 300 "$GODOT" --headless --path . --import > "$DEST/import.txt" 2>&1; say "импорт Godot: код $?"
  timeout 120 "$GODOT" --headless --path . -s tools/validate_data.gd > "$DEST/validate.txt" 2>&1; say "валидатор: код $?"
fi
[ -n "${LIST:-}" ] || say "всё: готово $OK, ошибок $BAD, $((SECONDS/60)) мин"
exit 0
}
