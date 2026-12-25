"""Бот-хаос по первой главе: много партий параллельно (docs/tech/testing.md, «Бот-хаос»).

  python tools/chaos.py --seeds 1-40            помехи по правилам, глава обязана доиграться
  python tools/chaos.py --ui --seeds 1-12       клики и клавиши по настоящим окнам
  python tools/chaos.py --seeds 17-17           повторить одну партию

Без окна и звука, папка данных у каждого процесса своя, приоритет низкий: разработчик может играть рядом.
"""
import argparse
import collections
import concurrent.futures
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import time

from run_tests import ROOT, find_godot

LOW = 0x00004000 if os.name == "nt" else 0


def run(godot, seed, options, folder):
    data = folder / str(seed)
    data.mkdir(parents=True)
    env = {**os.environ, "APPDATA": str(data), "XDG_DATA_HOME": str(data), "CHAOS_SEEDS": f"{seed}-{seed}", "VN_QUIET_RUN": "1"}
    if options.ui:
        command = [godot, "--headless", "--path", str(ROOT), "res://tools/chaos_ui.tscn", "--", f"seed={seed}", f"steps={options.steps}"]
    else:
        command = [godot, "--headless", "--path", str(ROOT), "-s", "addons/gut/gut_cmdln.gd", "-gconfig=", "-gexit",
                   "-gtest=res://test/invariants/test_chaos_moves.gd"]
    log = data / "log.txt"
    with open(log, "wb") as out:
        process = subprocess.Popen(command, cwd=ROOT, env=env, stdin=subprocess.DEVNULL, stdout=out, stderr=out, creationflags=LOW)
        try:
            process.wait(options.timeout)
        except subprocess.TimeoutExpired:
            if os.name == "nt":
                subprocess.run(["taskkill", "/F", "/T", "/PID", str(process.pid)], capture_output=True)
            process.kill()
            out.write("\nНАХОДКА таймаут: партия не кончилась\n".encode())
    text = re.sub(r"\x1b\[[0-9;]*m", "", log.read_text(encoding="utf-8", errors="replace"))
    lines = [l.strip() for l in text.splitlines()]
    found = [l for l in lines if "НАХОДКА" in l or l.startswith(("[Failed]", "SCRIPT ERROR", "ERROR:", "USER ERROR"))]
    found = [l for l in found if "still in use at exit" not in l]
    if not any(l.startswith("HITS ") for l in lines):
        found.append("партия не дошла до конца")
    hits = collections.Counter()
    for line in lines:
        if line.startswith("HITS "):
            hits.update({k: int(v) for k, v in json.loads(line[5:]).items()})
    return seed, found, hits, log


def main():
    sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--seeds", default="1-12")
    parser.add_argument("--ui", action="store_true")
    parser.add_argument("--steps", type=int, default=600, help="шагов в партии по окнам")
    parser.add_argument("--jobs", type=int, default=4)
    parser.add_argument("--timeout", type=float, default=300)
    options = parser.parse_args()
    first, last = (int(n) for n in options.seeds.split("-"))
    godot, folder, started = find_godot(), pathlib.Path(tempfile.mkdtemp(prefix="vn_chaos_")), time.monotonic()
    total, bad = collections.Counter(), 0
    with concurrent.futures.ThreadPoolExecutor(options.jobs) as pool:
        for job in concurrent.futures.as_completed([pool.submit(run, godot, s, options, folder) for s in range(first, last + 1)]):
            seed, found, hits, log = job.result()
            total += hits
            if found:
                bad += 1
                print(f"=== сид {seed}: {log}")
                for line in list(dict.fromkeys(found))[:6]:
                    print("   ", line[:1500])
    print("\nДо чего дошёл бот (сколько раз):")
    for name, count in sorted(total.items(), key=lambda p: -p[1]):
        print(f"{count:6}  {name}")
    print(f"\nПартий {last - first + 1}, с находками {bad}, {time.monotonic() - started:.0f} с")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
