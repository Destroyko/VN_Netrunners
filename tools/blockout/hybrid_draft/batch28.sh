cd /c/PROJECTS/VN-netrunners
S=C:/Users/mrdes/AppData/Local/Temp/claude/s/621729729890/scratchpad; B="/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"; F=assets/_source/blockout/apartment_lit.blend
mkdir -p $S/h30_day
[ -f $S/h30_day/winmask.exr ] || WALL=A9BDD9 MASK=1 ALBEDO_ONLY=1 SUN=0.1,0.55,-0.83,0 "$B" -b $F --python $S/hybrid.py -- frame_living_kitchen day $S/h30_day > $S/h30m.txt 2>&1
cp $S/h30_day/winmask.exr $S/h30_day/winmask_keep.exr
REAL=1 FABRIC=0.3 WALL=A9BDD9 NOWIN=1 SKY=0.6,0.72,0.95,4 CS=1024 SUN=0.1,0.55,-0.83,0 TULLE=0.5 "$B" -b $F --python $S/hybrid.py -- frame_living_kitchen day $S/h30_day > $S/h30.txt 2>&1
grep -h Traceback -A6 $S/h30m.txt $S/h30.txt
for fd in 0.15; do BASE=1 FRAMEDIM=$fd WINGRADE=1.1,1.0 WB=1.55,1.3,0.97 "$B" -b --factory-startup --python $S/recomp.py -- $S/h30_day $S/h30_day 16 0.2 $S/h30_day/f$fd.png 0.9 r6 0 $S/h24_dayn 0.8 >/dev/null 2>&1
"$B" -b --factory-startup --python tools/blockout/contour/combine_la.py -- $S/h30_day/f$fd.png $S/la13/la_kit.png $S/la13/geo_kit.exr $S/h30_day/c$fd.png >/dev/null 2>&1; done
ls $S/h30_day
