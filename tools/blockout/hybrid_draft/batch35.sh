cd /c/PROJECTS/VN-netrunners
S=C:/Users/mrdes/AppData/Local/Temp/claude/s/621729729890/scratchpad; B="/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"; F=assets/_source/blockout/apartment_lit.blend
export POSEDIR=$S/poses CLOSECAM=2.93,1.36,0.9,1.6,-0.5,0.83,38 RES=1024,1536
D=$S/h35_close; DN=$S/h35_closen; mkdir -p $D $DN
SUNV=0.15,0.8,-0.5,14; COL=1.0,0.82,0.58
"$B" -b $F --python $S/la_pose.py -- $S/la35 kit lines room=living cam=kitchen res=2048,3072 phase=morning pose=test_face > $S/la35.txt 2>&1; grep -h Traceback -A6 $S/la35.txt
JANE=test_face JALB=1 CEL=1 MASK=1 ALBEDO_ONLY=1 SUN=$SUNV SUNCOL=$COL "$B" -b $F --python $S/hybrid.py -- close morning $D > $S/h35m.txt 2>&1
JANE=test_face JALB=1 ALB_TULLE=0 ALBEDO_ONLY=1 SUN=$SUNV SUNCOL=$COL "$B" -b $F --python $S/hybrid.py -- close morning $DN > $S/h35n.txt 2>&1
cp $D/winmask.exr $D/winmask_keep.exr
JANE=test_face JALB=1 REAL=1 FABRIC=0.3 NOWIN=1 SKY=0.55,0.7,1.0,3 CS=512 SUN=$SUNV SUNCOL=$COL SUNANG=3 TULLE=0.5 "$B" -b $F --python $S/hybrid.py -- close morning $D > $S/h35.txt 2>&1
cp $D/winmask_keep.exr $D/winmask.exr
grep -h Traceback -A6 $S/h35m.txt $S/h35n.txt $S/h35.txt
for m in B_1 A_0.5 S_0.5; do mode=${m%_*}; t=${m#*_}; JANEMODE=$mode JTINT=$t BASE=1 FRAMEDIM=0.15 WINGRADE=1.1,1.0 "$B" -b --factory-startup --python $S/recomp.py -- $D $D 11 0.3 $D/g$m.png 1.15 r6 0 $DN 0.8 2>&1 | grep -A5 Traceback
"$B" -b --factory-startup --python tools/blockout/contour/combine_la.py -- $D/g$m.png $S/la35/la_kit.png $S/la35/geo_kit.exr $D/c$m.png >/dev/null 2>&1; done
ls $D
