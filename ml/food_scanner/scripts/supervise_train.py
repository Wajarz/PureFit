"""Jaga latihan tetap jalan: kalau train_rfdetr.py berhenti sebelum selesai, lanjutkan dari checkpoint terbaru.

    .venv/Scripts/python -u -I scripts/supervise_train.py --run runs/seg-small --epochs 8 -- \
        --data data/coco --out runs/seg-small --size small --epochs 8 --batch 4 --accum 4 --workers 4 --eval-interval 2

- Menunggu dulu proses train_rfdetr.py yang sudah berjalan (jika ada), lalu memeriksa apakah latihan
  selesai (checkpoint_<epochs-1>.ckpt ada). Jika belum: jalankan ulang dengan --resume checkpoint_N.ckpt
  terbaru. Maks. --max-restarts kali (supaya crash yang selalu terulang tidak berputar tanpa akhir).
- Selama berjalan, Windows tidak tidur otomatis (SetThreadExecutionState; tidak mengubah pengaturan).
  Menutup laptop / Sleep / restart tetap menghentikan semuanya; jalankan skrip ini lagi setelahnya.
- Proses yang macet (log tidak bertambah --stall-minutes menit) juga dihentikan lalu dilanjutkan.
- Log: supervise.log, dan train-r<N>.log / train-r<N>.err per percobaan.
"""
from __future__ import annotations

import argparse
import ctypes
import re
import subprocess
import sys
import time
from pathlib import Path

import psutil

ROOT = Path(__file__).resolve().parents[1]
ES_CONTINUOUS, ES_SYSTEM_REQUIRED = 0x80000000, 0x00000001


def log(msg: str) -> None:
    line = f"[{time.strftime('%Y-%m-%d %H:%M:%S')}] {msg}"
    print(line, flush=True)
    with open(ROOT / "supervise.log", "a", encoding="utf-8") as f:
        f.write(line + "\n")


def trainer_running() -> bool:
    me = psutil.Process().pid
    for p in psutil.process_iter(["cmdline"]):
        try:
            cmd = p.info["cmdline"] or []
            if p.pid == me or any("supervise_train.py" in c or "keep_awake.py" in c for c in cmd):
                continue
            if any("train_rfdetr.py" in c for c in cmd):
                return True
        except (psutil.NoSuchProcess, psutil.AccessDenied):
            continue
    return False


def latest_checkpoint(run: Path) -> tuple[int, Path] | None:
    found = [(int(m.group(1)), p) for p in run.glob("checkpoint_*.ckpt") if (m := re.fullmatch(r"checkpoint_(\d+)\.ckpt", p.name))]
    return max(found) if found else None


def kill_tree(pid: int) -> None:
    try:
        root = psutil.Process(pid)
        procs = [*root.children(recursive=True), root]
    except psutil.NoSuchProcess:
        return
    for proc in procs:
        try:
            proc.kill()
        except psutil.NoSuchProcess:
            pass
    psutil.wait_procs(procs, timeout=60)


def run_watched(cmd: list[str], out_path: Path, err_path: Path, stall_minutes: float) -> int | str:
    """Jalankan latihan; hentikan bila log tidak bertambah selama stall_minutes (proses macet, bukan mati)."""
    with open(out_path, "w", encoding="utf-8") as out, open(err_path, "w", encoding="utf-8") as err:
        proc = subprocess.Popen(cmd, cwd=ROOT, stdout=out, stderr=err)
        size, changed = -1, time.monotonic()
        while (code := proc.poll()) is None:
            time.sleep(60)
            now = out_path.stat().st_size + err_path.stat().st_size
            if now != size:
                size, changed = now, time.monotonic()
            elif time.monotonic() - changed > stall_minutes * 60:
                kill_tree(proc.pid)
                proc.wait()
                return f"macet (tidak ada output {stall_minutes:g} menit), dihentikan"
        return code


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--run", type=Path, required=True)
    p.add_argument("--epochs", type=int, required=True)
    p.add_argument("--max-restarts", type=int, default=5)
    p.add_argument("--stall-minutes", type=float, default=25)
    p.add_argument("train_args", nargs=argparse.REMAINDER)
    args = p.parse_args()
    train_args = [a for a in args.train_args if a != "--"]
    run = ROOT / args.run if not args.run.is_absolute() else args.run

    ctypes.windll.kernel32.SetThreadExecutionState(ES_CONTINUOUS | ES_SYSTEM_REQUIRED)
    try:
        if trainer_running():
            log("menunggu latihan yang sedang berjalan")
            while trainer_running():
                time.sleep(60)
        restarts = 0
        while True:
            last = latest_checkpoint(run)
            if last and last[0] >= args.epochs - 1:
                log(f"latihan selesai (checkpoint_{last[0]}.ckpt)")
                return
            if restarts >= args.max_restarts:
                log(f"berhenti: sudah {restarts}x dilanjutkan dan masih gagal")
                return
            restarts += 1
            time.sleep(60)  # beri waktu memori/GPU dilepas
            cmd = [sys.executable, "-u", "-I", "-X", "utf8", str(ROOT / "scripts" / "train_rfdetr.py"), *train_args]
            if last:
                cmd += ["--resume", str(last[1])]
            log(f"percobaan {restarts}: lanjut dari {last[1].name if last else 'awal'}")
            code = run_watched(cmd, ROOT / f"train-r{restarts}.log", ROOT / f"train-r{restarts}.err",
                               args.stall_minutes)
            log(f"percobaan {restarts} selesai: {code}")
    finally:
        ctypes.windll.kernel32.SetThreadExecutionState(ES_CONTINUOUS)


if __name__ == "__main__":
    main()
