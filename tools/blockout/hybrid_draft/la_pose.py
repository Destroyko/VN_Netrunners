"""la_apartment с пробными позами из POSEDIR (вне репозитория)."""
import os, sys
sys.path.append("C:/PROJECTS/VN-netrunners/tools/blockout")
import character as CH
CH.POSES_DIR = os.environ["POSEDIR"]
if os.environ.get("CLOSECAM"):
    # пробная камера на персонажа вместо камеры кадра
    import bpy, mathutils, living_frames as LF
    def _close(name="kitchen"):
        ob = bpy.data.objects.get("exp_close")
        if ob is None:
            v = [float(x) for x in os.environ["CLOSECAM"].split(",")]
            cd = bpy.data.cameras.new("exp_close"); cd.lens = v[6]
            ob = bpy.data.objects.new("exp_close", cd); bpy.context.scene.collection.objects.link(ob)
            ob.location = v[:3]
            ob.rotation_euler = (mathutils.Vector(v[3:6]) - mathutils.Vector(v[:3])).to_track_quat("-Z", "Y").to_euler()
        return ob
    LF.ensure_camera = _close
p = "C:/PROJECTS/VN-netrunners/tools/blockout/contour/la_apartment.py"
exec(compile(open(p, encoding="utf-8").read(), p, "exec"), {"__file__": p, "__name__": "__main__"})
