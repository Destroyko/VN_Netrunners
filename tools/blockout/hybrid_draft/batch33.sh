cd /c/PROJECTS/VN-netrunners
S=C:/Users/mrdes/AppData/Local/Temp/claude/s/621729729890/scratchpad; B="/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"; F=assets/_source/blockout/apartment_lit.blend
export POSEDIR=$S/poses
D=$S/h33_face; mkdir -p $D
SUNV=0.15,0.8,-0.5,14; COL=1.0,0.82,0.58
"$B" -b $F --python $S/la_pose.py -- $S/la33 kit lines room=living cam=kitchen res=1920,1080 phase=morning pose=test_face > $S/la33.txt 2>&1; grep -h Traceback -A6 $S/la33.txt
JANE=test_face CEL=1 WALL=A9BDD9 MASK=1 ALBEDO_ONLY=1 SUN=$SUNV SUNCOL=$COL "$B" -b $F --python $S/hybrid.py -- frame_living_kitchen morning $D > $S/h33m.txt 2>&1
cp $D/winmask.exr $D/winmask_keep.exr
JANE=test_face REAL=1 FABRIC=0.3 WALL=A9BDD9 NOWIN=1 SKY=0.55,0.7,1.0,3 CS=1024 SUN=$SUNV SUNCOL=$COL SUNANG=3 TULLE=0.5 "$B" -b $F --python $S/hybrid.py -- frame_living_kitchen morning $D > $S/h33.txt 2>&1
cp $D/winmask_keep.exr $D/winmask.exr
grep -h Traceback -A6 $S/h33m.txt $S/h33.txt
for m in B A V; do JANEMODE=$m BASE=1 FRAMEDIM=0.15 WINGRADE=1.1,1.0 "$B" -b --factory-startup --python $S/recomp.py -- $D $D 11 0.3 $D/g$m.png 1.15 r6 0 $S/fir2 0.8 2>&1 | grep -A5 Traceback
"$B" -b --factory-startup --python tools/blockout/contour/combine_la.py -- $D/g$m.png $S/la33/la_kit.png $S/la33/geo_kit.exr $D/c$m.png >/dev/null 2>&1; done
ls $D
