"""Cegah Windows tidur otomatis SELAMA proses latihan/labeling masih berjalan.

    .venv/Scripts/python -I scripts/keep_awake.py train_rfdetr.py

Memakai SetThreadExecutionState (permintaan yang sama dengan pemutar video): tidak mengubah
pengaturan daya apa pun dan otomatis berhenti begitu proses yang cocok dengan argumen selesai.
Menutup laptop atau memilih Sleep tetap membuat komputer tidur.
"""
from __future__ import annotations

import ctypes
import sys
import time

import psutil

ES_CONTINUOUS, ES_SYSTEM_REQUIRED = 0x80000000, 0x00000001


def running(pattern: str) -> bool:
    for p in psutil.process_iter(["cmdline"]):
        try:
            cmd = p.info["cmdline"] or []
            # Lewati proses keep_awake sendiri (python.exe venv = launcher + proses anak dengan argumen sama).
            if any("keep_awake.py" in part for part in cmd):
                continue
            if any(pattern in part for part in cmd):
                return True
        except (psutil.NoSuchProcess, psutil.AccessDenied):
            continue
    return False


def main() -> None:
    pattern = sys.argv[1]
    if not running(pattern):
        raise SystemExit(f"tidak ada proses yang cocok dengan {pattern!r}")
    ctypes.windll.kernel32.SetThreadExecutionState(ES_CONTINUOUS | ES_SYSTEM_REQUIRED)
    print(f"menjaga komputer tetap bangun selama {pattern} berjalan", flush=True)
    try:
        while running(pattern):
            time.sleep(60)
    finally:
        ctypes.windll.kernel32.SetThreadExecutionState(ES_CONTINUOUS)
    print("proses selesai; komputer boleh tidur lagi", flush=True)


if __name__ == "__main__":
    main()
