"""Unduh semua sumber data mentah ke data/raw (tanpa akun/login).

    .venv/Scripts/python -I scripts/fetch_sources.py --raw data/raw

Yang diunduh (lisensi: lihat build_dataset.LICENSES dan README):
    indofood-yolo  git clone (MIT)
    mbg            ekspor Roboflow deteksi_mbg v8 dari repo GitHub (CC BY 4.0), commit dikunci
    foodbd, idfood, bangka, lefood   arsip zip Mendeley Data (CC BY 4.0)
    cafsd          Central Asian Food Scenes (CC BY 4.0). Arsipnya 3,1 GB dan servernya
                   lambat, jadi hanya label + foto yang dipilih build_dataset.cafsd_selection
                   yang diambil, lewat HTTP Range (±1.000 foto, ±150 MB).
Folder yang sudah ada dilewati; jalankan ulang aman.

Satu sumber TIDAK bisa diunduh otomatis karena Roboflow butuh login:
    rf-indofood    https://universe.roboflow.com/yolo-obopn/indonesia-food-tjvly (versi 1, CC BY 4.0).
                   Login, Download Dataset -> format YOLOv8 -> "Download zip to computer",
                   lalu ekstrak isinya (data.yaml, train/, valid/, test/) ke data/raw/rf-indofood.
                   Tanpa folder ini build_dataset.py tetap jalan, hanya tanpa sumber tersebut.
"""
from __future__ import annotations

import argparse
import io
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import urllib.request
import zipfile
import zlib
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

USER_AGENT = "purefit-dataset-fetch"
INDOFOOD_REPO = "https://github.com/justwriteandtest/indonesian-food-detection-dataset-YOLO-.git"
MBG_REPO = "https://github.com/Adammalzx/Deteksi-Gizi-MBG-CNN.git"
MBG_COMMIT = "d471173bfbe13fb0cff5d8d45916cd52e85e8dea"
CAFSD_URL = "https://issai.nu.edu.kz/wp-content/themes/issai-new/data/models/CAFSD/CAFSD.zip"
# (id, versi, folder di dalam zip -> folder tujuan di data/raw)
MENDELEY = {
    "foodbd": ("xh3ghf3jbg", 2, "FoodBD A Polygon-Annotated Meal Image Dataset of B/root/FoodBD"),
    "idfood": ("vtjd68bmwt", 1, "Indonesian Food Image/Original"),
    "bangka": ("mxcd27nh33", 1, "Dataset Makanan Khas Daerah Kep. Bangka Belitung/10_JENIS_MAKANAN"),
    "lefood": ("cchsk79jkt", 1, "LeFood-Set Leftovers Food Dataset/LeFood-Set"),
}


def http_get(url: str, byte_range: tuple[int, int] | None = None, timeout: int = 600) -> bytes:
    headers = {"User-Agent": USER_AGENT}
    if byte_range:
        headers["Range"] = f"bytes={byte_range[0]}-{byte_range[1]}"
    for attempt in range(6):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=timeout) as r:
                return r.read()
        except Exception:  # noqa: BLE001 - jaringan; coba lagi
            if attempt == 5:
                raise
            time.sleep(2 + 3 * attempt)
    raise RuntimeError("tidak tercapai")


def git_clone(repo: str, dest: Path, commit: str | None = None, sparse: str | None = None) -> Path:
    args = ["git", "clone", "-q", "--filter=blob:none"]
    if sparse:
        args.append("--sparse")
    if not commit:
        args += ["--depth", "1"]
    subprocess.run([*args, repo, str(dest)], check=True)
    if sparse:
        subprocess.run(["git", "-C", str(dest), "sparse-checkout", "set", sparse], check=True)
    if commit:
        subprocess.run(["git", "-C", str(dest), "checkout", "-q", commit], check=True)
    return dest


def fetch_indofood(raw: Path) -> None:
    dest = raw / "indofood-yolo"
    if not dest.exists():
        git_clone(INDOFOOD_REPO, dest)


def fetch_mbg(raw: Path) -> None:
    dest = raw / "mbg"
    if dest.exists():
        return
    with tempfile.TemporaryDirectory() as tmp:
        repo = git_clone(MBG_REPO, Path(tmp) / "repo", commit=MBG_COMMIT, sparse="dataset")
        shutil.copytree(repo / "dataset", dest)


def fetch_mendeley(raw: Path, name: str) -> None:
    dataset_id, version, inner = MENDELEY[name]
    dest = raw / name
    if dest.exists():
        return
    print(f"mengunduh {name} (Mendeley {dataset_id} v{version}) ...", flush=True)
    data = http_get(f"https://data.mendeley.com/public-api/zip/{dataset_id}/download/{version}")
    with tempfile.TemporaryDirectory() as tmp, zipfile.ZipFile(io.BytesIO(data)) as archive:
        for info in archive.infolist():
            if info.filename.startswith(inner + "/") and not info.filename.endswith(".zip"):
                archive.extract(info, tmp)  # zipfile membuang komponen absolut/`..`
        shutil.move(str(Path(tmp) / inner), dest)


class RemoteZip(io.RawIOBase):
    """File zip jarak jauh yang bisa di-seek (HTTP Range) untuk membaca direktori pusatnya."""

    def __init__(self, url: str):
        self.url, self.pos = url, 0
        request = urllib.request.Request(url, method="HEAD", headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(request, timeout=60) as r:
            self.size = int(r.headers["Content-Length"])

    def readable(self) -> bool:
        return True

    def seekable(self) -> bool:
        return True

    def tell(self) -> int:
        return self.pos

    def seek(self, offset: int, whence: int = 0) -> int:
        self.pos = offset if whence == 0 else self.pos + offset if whence == 1 else self.size + offset
        return self.pos

    def readinto(self, buffer) -> int:
        n = min(len(buffer), self.size - self.pos)
        if n <= 0:
            return 0
        data = http_get(self.url, (self.pos, self.pos + n - 1))
        buffer[: len(data)] = data
        self.pos += len(data)
        return len(data)


def read_member(url: str, info: zipfile.ZipInfo) -> bytes:
    """Ambil satu file dari zip jarak jauh dengan satu permintaan Range."""
    raw = http_get(url, (info.header_offset, info.header_offset + 30 + len(info.filename.encode()) + 512
                         + info.compress_size))
    if raw[:4] != b"PK\x03\x04":
        raise ValueError(f"header lokal tidak valid: {info.filename}")
    name_len, extra_len = struct.unpack("<HH", raw[26:30])
    start = 30 + name_len + extra_len
    data = raw[start:start + info.compress_size]
    if info.compress_type == zipfile.ZIP_DEFLATED:
        data = zlib.decompress(data, -15)
    elif info.compress_type != zipfile.ZIP_STORED:
        raise ValueError(f"kompresi tidak didukung: {info.compress_type}")
    if zlib.crc32(data) & 0xFFFFFFFF != info.CRC:
        raise ValueError(f"CRC tidak cocok: {info.filename}")
    return data


def fetch_members(url: str, members: list[zipfile.ZipInfo], dest: Path, strip: str) -> None:
    def one(info: zipfile.ZipInfo) -> None:
        relative = info.filename[len(strip):]
        if ".." in Path(relative).parts:
            raise ValueError(f"path tidak aman: {info.filename}")
        target = dest / relative
        if target.exists():
            return
        target.parent.mkdir(parents=True, exist_ok=True)
        part = target.with_name(target.name + ".part")
        part.write_bytes(read_member(url, info))
        part.replace(target)

    # Server CAFSD lambat per koneksi (±0,2 MB/s); beberapa koneksi paralel jauh lebih cepat.
    with ThreadPoolExecutor(8) as pool:
        for index, _ in enumerate(pool.map(one, members)):
            if index % 500 == 0:
                print(f"  {index}/{len(members)}", flush=True)


def fetch_cafsd(raw: Path) -> None:
    from build_dataset import cafsd_selection

    dest = raw / "cafsd"
    archive = zipfile.ZipFile(io.BufferedReader(RemoteZip(CAFSD_URL), buffer_size=1 << 20))
    members = {i.filename: i for i in archive.infolist() if not i.filename.startswith("__MACOSX") and not i.is_dir()}
    labels = [i for n, i in members.items() if "/labels/" in n or n == "CAFSD/data.yaml"]
    print(f"CAFSD: {len(labels)} file label ...", flush=True)
    fetch_members(CAFSD_URL, labels, dest, "CAFSD/")
    wanted = [members[f"CAFSD/CAFSD/{split}/images/{stem}.jpg"] for split, stem, _ in cafsd_selection(dest)]
    print(f"CAFSD: {len(wanted)} foto terpilih ...", flush=True)
    fetch_members(CAFSD_URL, wanted, dest, "CAFSD/")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--raw", type=Path, default=Path(__file__).resolve().parents[1] / "data" / "raw")
    args = p.parse_args()
    args.raw.mkdir(parents=True, exist_ok=True)
    fetch_indofood(args.raw)
    fetch_mbg(args.raw)
    for name in MENDELEY:
        fetch_mendeley(args.raw, name)
    fetch_cafsd(args.raw)
    print("selesai ->", args.raw)


if __name__ == "__main__":
    main()
