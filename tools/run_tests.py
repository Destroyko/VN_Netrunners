"""Тесты по группам и весь набор параллельно (docs/tech/testing.md, «Группы»).

  python tools/run_tests.py                  список групп
  python tools/run_tests.py pc dialogue      одна или несколько групп
  python tools/run_tests.py test_save        отдельный файл
  python tools/run_tests.py all              всё, перед пушем и слиянием

Группы — в test/groups.json. С каждым прогоном идёт валидатор данных. Код возврата 1, если что-то упало,
не запустилось или тест не записан ни в одну группу.

GODOT=путь к exe, если `godot` не находится.
"""
import argparse
import concurrent.futures
import glob
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
TEST = ROOT / "test"
# Шесть частей на шесть ядер: рядом может гонять тесты другой агент.
JOBS = 6
# Файлы группы делятся на части примерно такой длины: короче — больше времени уходит на запуск Godot.
PART_SECONDS = 15.0
DEFAULT_SECONDS = 0.3
TIMEOUT = 20 * 60


def find_godot():
    if os.environ.get("GODOT"):
        return os.environ["GODOT"]
    found = shutil.which("godot")
    local = pathlib.Path(os.environ.get("LOCALAPPDATA", "")) / "Microsoft/WinGet/Packages"
    folders = [str(pathlib.Path(found).parent)] if found else []
    folders += glob.glob(str(local / "GodotEngine.GodotEngine_*"))
    for folder in folders:
        # Сам exe, а не обёртка godot.cmd: иначе по таймауту остановится только обёртка.
        exe = sorted(glob.glob(os.path.join(folder, "Godot_v*_console.exe")))
        if exe:
            return exe[-1]
    if found:
        return found
    sys.exit("Godot не найден: укажи путь в переменной GODOT.")


def test_names(file):
    return re.findall(r"^func (test_\w+)", (TEST / f"{file}.gd").read_text(encoding="utf-8"), re.M)


def pick(args, groups, on_disk):
    """[(группа, файлы)]: файл из двух групп запускается один раз, в первой."""
    if "all" in args:
        wanted = [(name, group["files"]) for name, group in groups.items()]
        wanted.append(("без группы", on_disk))
    else:
        wanted = []
        for arg in args:
            if arg in groups:
                wanted.append((arg, groups[arg]["files"]))
                continue
            files = [f for f in on_disk if arg.removesuffix(".gd") in (f, f.split("/")[-1])]
            if not files:
                sys.exit(f"Нет ни группы, ни теста «{arg}». Группы: all, {', '.join(groups)}")
            wanted.append((arg, files))
    seen, result = set(), []
    for name, files in wanted:
        fresh = [f for f in on_disk if f in files and f not in seen]
        seen.update(fresh)
        if fresh:
            result.append((name, fresh))
    return result


def make_parts(picked, config):
    """Части прогона: что запускает один процесс Godot. Делятся внутри группы, чтобы падение в `all`
    повторялось прогоном группы. Разбивка зависит только от groups.json."""
    parts = []
    for group, files in picked:
        whole = []
        for file in files:
            if file not in config["split"]:
                whole.append(file)
                continue
            seconds = config["split"][file]
            for name in test_names(file):
                parts.append({"name": f"{group}: {file} {name}", "files": [file], "only": name,
                              "seconds": seconds.get(name, 8.0)})
        cost = {f: config["seconds"].get(f, DEFAULT_SECONDS) for f in whole}
        # Долгий файл занимает часть целиком, остальные делятся между собой.
        long = [c for c in cost.values() if c >= PART_SECONDS]
        count = min(len(whole), len(long) + round((sum(cost.values()) - sum(long)) / PART_SECONDS + 0.5))
        bins = [[] for _ in range(count)]
        for file in sorted(whole, key=lambda f: -cost[f]):
            min(bins, key=lambda b: sum(cost[f] for f in b)).append(file)
        for i, files_in_part in enumerate(bins, 1):
            parts.append({"name": group if count == 1 else f"{group} {i}/{count}",
                          "files": sorted(files_in_part, key=files.index), "only": "",
                          "seconds": sum(cost[f] for f in files_in_part)})
    return sorted(parts, key=lambda p: -p["seconds"])


def launch(command, folder):
    """Своя папка данных на процесс: с общей части портят друг другу настройки и сейвы."""
    data = folder / "data"
    data.mkdir(parents=True)
    env = {**os.environ, "APPDATA": str(data), "XDG_DATA_HOME": str(data)}
    started = time.monotonic()
    with open(folder / "log.txt", "wb") as log:
        process = subprocess.Popen(command, cwd=ROOT, env=env, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
        try:
            code = process.wait(TIMEOUT)
        except subprocess.TimeoutExpired:
            if os.name == "nt":
                # Консольный exe держит дочерний процесс игры: останавливаем оба.
                subprocess.run(["taskkill", "/F", "/T", "/PID", str(process.pid)], capture_output=True)
            process.kill()
            code = "таймаут"
    return code, time.monotonic() - started


def run_part(godot, part, folder):
    report = folder / "report.xml"
    # Пустой -gconfig= обязателен: с .gutconfig.json часть запускает весь набор.
    command = [godot, "--headless", "--path", str(ROOT), "-s", "addons/gut/gut_cmdln.gd", "-gconfig=", "-gexit",
               "-gtest=" + ",".join(f"res://test/{f}.gd" for f in part["files"]), f"-gjunit_xml_file={report}"]
    if part["only"]:
        command.append("-gunit_test_name=" + part["only"])
    code, seconds = launch(command, folder)
    problems, times, count = [], {}, 0
    ran = set()
    if report.exists():
        for suite in ET.parse(report).getroot().iter("testsuite"):
            file = suite.get("name").removeprefix("test/").removesuffix(".gd")
            times[file] = float(suite.get("time"))
            for case in suite.iter("testcase"):
                count += 1
                ran.add((file, case.get("name")))
                failure = case.find("failure")
                if failure is not None:
                    problems.append(f"{file} {case.get('name')}: {(failure.text or '').strip()}")
    # GUT молча пропускает скрипт, который не парсится: сверяем с тем, что написано в файлах.
    for file in part["files"]:
        for name in test_names(file):
            if part["only"] in ("", name) and (file, name) not in ran:
                problems.append(f"{file} {name}: не запустился")
    if code != 0 and not problems:
        problems.append(f"Godot завершился с кодом {code}")
    return {"part": part, "problems": problems, "times": times, "count": count, "seconds": seconds, "log": folder / "log.txt"}


def run_validator(godot, folder):
    code, seconds = launch([godot, "--headless", "--path", str(ROOT), "-s", "tools/validate_data.gd"], folder)
    problems = [] if code == 0 else [(folder / "log.txt").read_text(encoding="utf-8", errors="replace").strip()]
    return {"part": {"name": "валидатор данных"}, "problems": problems, "times": {}, "count": 0, "seconds": seconds,
            "log": folder / "log.txt"}


def main():
    sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("what", nargs="*", help="группы, файлы тестов или all")
    parser.add_argument("--jobs", type=int, default=JOBS, help=f"сколько процессов сразу (по умолчанию {JOBS})")
    parser.add_argument("--times", action="store_true", help="время каждого файла: для чисел в groups.json")
    args = parser.parse_args()

    config = json.loads((TEST / "groups.json").read_text(encoding="utf-8"))
    groups = config["groups"]
    on_disk = [p.relative_to(TEST).with_suffix("").as_posix()
               for d in ("unit", "integration", "invariants") for p in sorted((TEST / d).rglob("test_*.gd"))]
    listed = {f for group in groups.values() for f in group["files"]}
    lost = [f"{f}: нет ни в одной группе, впиши в test/groups.json" for f in on_disk if f not in listed]
    lost += [f"{f}: есть в test/groups.json, а файла нет" for f in sorted(listed - set(on_disk))]

    if not args.what:
        for name, group in groups.items():
            print(f"{name:10} {len(group['files']):3}  {group['about']}")
        print(f"{'all':10} {len(on_disk):3}  весь набор: перед пушем и слиянием")
        print("\n".join(lost))
        return 1 if lost else 0

    godot = find_godot()
    parts = make_parts(pick(args.what, groups, on_disk), config)
    folder = pathlib.Path(tempfile.mkdtemp(prefix="vn_tests_"))
    started = time.monotonic()
    results = []
    with concurrent.futures.ThreadPoolExecutor(max(1, args.jobs)) as pool:
        jobs = [pool.submit(run_validator, godot, folder / "validator")]
        jobs += [pool.submit(run_part, godot, part, folder / str(i)) for i, part in enumerate(parts)]
        for job in concurrent.futures.as_completed(jobs):
            result = job.result()
            results.append(result)
            print(f"{'УПАЛО' if result['problems'] else 'ок':5} {result['seconds']:6.1f} с  {result['part']['name']}")

    if args.times:
        times = {f: t for r in results for f, t in r["times"].items() if not r["part"].get("only")}
        for file, seconds in sorted(times.items(), key=lambda pair: -pair[1])[:25]:
            print(f"{seconds:7.1f}  {file}")
    bad = [r for r in results if r["problems"]]
    for result in bad:
        print(f"\n=== {result['part']['name']}, журнал: {result['log']}")
        print("\n".join(result["problems"]))
    if lost:
        print("\n=== Группы\n" + "\n".join(lost))
    if not bad:
        shutil.rmtree(folder, ignore_errors=True)
    total = sum(r["count"] for r in results)
    print(f"\n{'КРАСНЫЙ' if bad or lost else 'ЗЕЛЁНЫЙ'}: тестов {total}, {time.monotonic() - started:.0f} с")
    return 1 if bad or lost else 0


if __name__ == "__main__":
    sys.exit(main())
