"""Проверочный запуск игры, который не слышно и не видно (docs/tech/testing.md, «Проверочный запуск»).

  python tools/shot.py res://tools/shot_phone.tscn -- open

Разработчик в это время может играть сам. Окно открывается на отдельном невидимом столе Windows: не ложится поверх
его игры и не забирает фокус. Звук выключен, папка данных своя, журнал сессии в bugreports/ не пишется.
Журнал запуска печатается сюда. Код возврата 1: таймаут (--timeout, секунды) или ошибка в журнале.
"""
import argparse
import ctypes
import os
import pathlib
import subprocess
import sys
import tempfile
from ctypes import wintypes

from run_tests import ROOT, find_godot

DESKTOP = "vn_shots"
GENERIC_ALL = 0x10000000
CREATE_UNICODE_ENVIRONMENT = 0x400
WAIT_TIMEOUT = 0x102


class StartupInfo(ctypes.Structure):
    _fields_ = [("cb", wintypes.DWORD), ("lpReserved", wintypes.LPWSTR), ("lpDesktop", wintypes.LPWSTR),
                ("lpTitle", wintypes.LPWSTR)] + [(n, wintypes.DWORD) for n in (
                    "dwX", "dwY", "dwXSize", "dwYSize", "dwXCountChars", "dwYCountChars", "dwFillAttribute", "dwFlags")] + [
                ("wShowWindow", wintypes.WORD), ("cbReserved2", wintypes.WORD), ("lpReserved2", ctypes.c_void_p),
                ("hStdInput", wintypes.HANDLE), ("hStdOutput", wintypes.HANDLE), ("hStdError", wintypes.HANDLE)]


class ProcessInfo(ctypes.Structure):
    _fields_ = [("hProcess", wintypes.HANDLE), ("hThread", wintypes.HANDLE),
                ("dwProcessId", wintypes.DWORD), ("dwThreadId", wintypes.DWORD)]


def run_hidden(command, env, timeout):
    """True — закончил сам, False — остановлен по таймауту."""
    user32 = ctypes.WinDLL("user32", use_last_error=True)
    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    user32.CreateDesktopW.restype = wintypes.HANDLE
    user32.CreateDesktopW.argtypes = [wintypes.LPCWSTR, ctypes.c_void_p, ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p]
    kernel32.CreateProcessW.argtypes = [wintypes.LPCWSTR, wintypes.LPWSTR, ctypes.c_void_p, ctypes.c_void_p, wintypes.BOOL,
                                        wintypes.DWORD, ctypes.c_void_p, wintypes.LPCWSTR, ctypes.c_void_p, ctypes.c_void_p]
    kernel32.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
    kernel32.TerminateProcess.argtypes = [wintypes.HANDLE, wintypes.UINT]
    desktop = user32.CreateDesktopW(DESKTOP, None, None, 0, GENERIC_ALL, None)
    if not desktop:
        raise ctypes.WinError(ctypes.get_last_error())
    startup = StartupInfo(lpDesktop=DESKTOP)
    startup.cb = ctypes.sizeof(startup)
    process = ProcessInfo()
    block = ctypes.create_unicode_buffer("\0".join(f"{k}={v}" for k, v in sorted(env.items())) + "\0\0")
    line = ctypes.create_unicode_buffer(subprocess.list2cmdline(command))
    if not kernel32.CreateProcessW(None, line, None, None, False, CREATE_UNICODE_ENVIRONMENT, block, str(ROOT),
                                   ctypes.byref(startup), ctypes.byref(process)):
        raise ctypes.WinError(ctypes.get_last_error())
    if kernel32.WaitForSingleObject(process.hProcess, int(timeout * 1000)) == WAIT_TIMEOUT:
        kernel32.TerminateProcess(process.hProcess, 1)
        return False
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("scene")
    parser.add_argument("--timeout", type=float, default=60)
    parser.add_argument("args", nargs="*")
    options = parser.parse_args()
    # Обёртка _console запускает игру отдельным процессом: по таймауту остановилась бы только обёртка.
    godot = find_godot().replace("_console.exe", ".exe")
    with tempfile.TemporaryDirectory(prefix="vn_shot_", ignore_cleanup_errors=True) as folder:
        log = pathlib.Path(folder) / "log.txt"
        env = {**os.environ, "APPDATA": folder, "VN_QUIET_RUN": "1"}
        command = [godot, "--path", str(ROOT), "--audio-driver", "Dummy", "--log-file", str(log), options.scene, "--", *options.args]
        done = run_hidden(command, env, options.timeout)
        text = log.read_text(encoding="utf-8", errors="replace") if log.exists() else ""
    sys.stdout.reconfigure(encoding="utf-8")
    print(text)
    if not done:
        print(f"ТАЙМАУТ {options.timeout:g} с: остановлен")
    sys.exit(0 if done and "SCRIPT ERROR" not in text else 1)


if __name__ == "__main__":
    main()
