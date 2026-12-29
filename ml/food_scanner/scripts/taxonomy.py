"""Daftar makanan PureFit untuk pemindai foto + pemetaan nama kelas semua dataset ke daftar ini.

Setiap kelas terhubung ke `food_id` di database makanan aplikasi
(lib/features/food_database/data/indonesian_food_data.dart) untuk gizi per 100 g.

Nama kelas dataset dinormalkan (huruf kecil, `_`/`-` -> spasi) lalu dicari di ALIASES.
Hasil pemetaan sebuah box:
- nama kelas PureFit -> box dipakai;
- IGNORE -> box dibuang (hiasan/bumbu/makanan langka yang tidak jadi kelas);
- ("mask", grup) -> box dibuang DAN kelas di grup itu tidak diberi sinyal "tidak ada" di foto
  tersebut (label ambigu, mis. "telur" tanpa jenis: bisa ceplok/dadar/rebus).
Nama yang tidak ada di ALIASES juga dibuang (dilaporkan build_coco.py supaya bisa ditambahkan).
"""
from __future__ import annotations

import re

# (nama tampil, food_id database, alias dari dataset)
CLASSES: list[tuple[str, str, list[str]]] = [
    ("Nasi putih", "nasi_putih", ["nasi putih", "nasi", "rice"]),
    ("Nasi goreng", "nasi_goreng", ["nasi goreng", "fried rice"]),
    ("Nasi kuning", "nasi_kuning", ["nasi kuning"]),
    ("Nasi padang", "nasi_padang", ["nasi padang"]),
    ("Lontong", "lontong", ["lontong", "ketupat"]),
    ("Bubur ayam", "bubur_ayam", ["bubur ayam"]),
    ("Mi goreng", "mie_goreng", ["mie goreng", "mi goreng", "fried noodles"]),
    ("Mi ayam", "mie_ayam", ["mie ayam"]),
    ("Bihun", "bihun", ["bihun", "mie bihun"]),
    ("Roti", "roti_tawar", ["roti", "roti tawar"]),
    ("Kentang goreng", "kentang_goreng", ["kentang goreng", "french fries"]),
    ("Spaghetti", "spaghetti", ["spaghetti"]),
    ("Burger", "burger", ["burger", "hamburger"]),
    ("Pizza", "pizza", ["pizza"]),
    ("Ayam goreng", "ayam_goreng", [
        "ayam goreng", "fried chicken", "paha ayam", "dada ayam", "ayam goreng paha", "ayam goreng dada",
        "ayam goreng sayap", "ayam goreng utuh", "ayam goreng kepala", "ayam goreng tepung", "ayam goreng kremes",
        "ayam kremes", "ayam goreng ungkep", "ayam goreng katsu", "ayam goreng teriyaki", "ayam goreng balado",
        "ayam penyet", "ayam geprek", "ayam serundeng", "katsu", "chicken katsu", "ayam goreng lengkuas",
        "ayam goreng mentega"]),
    ("Ayam bakar", "ayam_bakar", [
        "ayam bakar", "ayam bakar paha", "ayam bakar dada", "ayam bakar sayap", "ayam bakar utuh", "ayam panggang",
        "ayam panggang paha"]),
    ("Opor ayam", "opor_ayam", ["opor ayam", "ayam opor paha", "ayam opor dada", "ayam opor sayap", "opor ayam dan telur"]),
    ("Rendang", "rendang", ["rendang", "rendang sapi"]),
    ("Steak", "steak_sapi", ["steak"]),
    ("Sate", "sate_ayam", ["sate", "sate ayam", "sate padang", "sate jeroan", "sate lilit"]),
    ("Bakso", "bakso", [
        "bakso", "bakso kecil", "bakso daging", "bakso besar", "bakso goreng", "bakso ikan", "bakso udang",
        "bakso daging isi telur", "bakso daging isi keju", "bakso sapi saus padang", "bakso ayam"]),
    ("Soto", "soto_ayam", ["soto", "soto ayam", "soto betawi", "soto mie", "soto lamongan", "soto ayam ambengan"]),
    ("Rawon", "rawon", ["rawon", "rawon surabaya"]),
    ("Gudeg", "gudeg", ["gudeg", "nasi gudeg", "gudeg jogja"]),
    ("Ikan goreng", "ikan_kembung_goreng", ["ikan goreng", "fried fish", "lele goreng", "mujair goreng", "gurame goreng"]),
    ("Ikan bakar", "ikan_nila_bakar", ["ikan bakar", "gurame bakar"]),
    ("Udang", "udang_goreng_tepung", ["udang"]),
    ("Telur ceplok", "telur_ceplok", ["telur ceplok", "telur goreng", "telurgoreng", "sunny side egg"]),
    ("Telur dadar", "telur_dadar", ["telur dadar", "telur dadar setengah"]),
    ("Telur rebus", "telur_rebus", [
        "telur rebus", "telur rebus setengah", "telur rebus seperempat", "telur rebus cacah", "telur rebus gulai",
        "telur rebus opor", "telur bacem", "telur bacem setengah", "telur bacem seperempat", "telur asin",
        "telur asin setengah", "opor telur"]),
    ("Telur balado", "telur_balado", ["telur balado", "telur rebus balado", "telur rebus balado setengah"]),
    ("Tempe goreng", "tempe_goreng", ["tempe goreng", "tempe", "tempe dadu", "mendoan"]),
    ("Tempe orek", "tempe_orek", ["kering tempe", "tempe orek", "sambal goreng tempe"]),
    ("Tahu goreng", "tahu_goreng", ["tahu goreng", "tahu", "tahu dadu"]),
    ("Perkedel", "perkedel", ["perkedel"]),
    ("Bakwan", "bakwan", ["bakwan", "bakwan jagung"]),
    ("Nugget", "nugget_ayam", ["nugget", "nugget goreng"]),
    ("Sosis", "sosis_ayam", ["sosis", "sausage"]),
    ("Pempek", "pempek", [
        "pempek", "pempek kapal selam", "pempek adaan", "pempek lenjer", "pempek kulit", "pempek pastel",
        "pempek kriting", "pempek tahu", "pempek palembang"]),
    ("Siomay", "siomay", ["siomay", "siomay bulat", "siomay pare", "siomay isian", "siomay goreng"]),
    ("Batagor", "batagor", ["batagor"]),
    ("Martabak telur", "martabak_telur", ["martabak telur"]),
    ("Martabak manis", "martabak_manis", ["martabak manis"]),
    ("Donat", "donat", ["donat", "donut"]),
    ("Biskuit", "biskuit", ["chocolate chip cookie"]),
    ("Kerupuk", "kerupuk", ["kerupuk", "kerupuk udang", "krupuk udang", "kerupuk ikan", "emping", "rambak"]),
    ("Gado-gado", "gado_gado", ["gado gado", "gado-gado"]),
    ("Capcay", "capcay", ["capcay", "cap cay kuah"]),
    ("Tumis kangkung", "tumis_kangkung", ["tumis kangkung", "kangkung"]),
    ("Terong balado", "terong_balado", ["terong balado"]),
    ("Lalapan", "lalapan", ["lalapan", "timun", "mentimun", "selada", "kol", "kubis", "kemangi", "daun kemangi",
                            "cucumber", "lettuce"]),
    ("Brokoli", "brokoli_rebus", ["brokoli", "brokoli potong"]),
    ("Buncis", "tumis_buncis", ["buncis", "sayur buncis"]),
    ("Bayam", "sayur_bening", ["bayam"]),
    ("Sambal", "sambal", ["sambal", "sambal hijau", "sambal terasi", "saus sambal", "sambal balado", "sambal matah",
                          "sambal kecap", "sambal dabu dabu"]),
    ("Apel", "apel", ["apel", "apple"]),
    ("Pisang", "pisang", ["pisang", "banana"]),
    ("Jeruk", "jeruk", ["jeruk", "fresh oranges", "good orange", "bad orange"]),
    ("Stroberi", "stroberi", ["stroberi", "stoberi", "strawberry"]),
    ("Nanas", "nanas", ["nanas", "pineapples"]),
    ("Kiwi", "kiwi", ["kiwi"]),
    ("Alpukat", "alpukat", ["alpukat"]),
    # Bukan makanan: skala untuk menaksir gram (dideteksi Grounding DINO di semua foto).
    ("Piring", "", ["piring", "plate"]),
    ("Mangkuk", "", ["mangkuk", "bowl"]),
]
SCALE_CLASSES = {"Piring", "Mangkuk"}

IGNORE = "ignore"
MASK_GROUPS = {
    "telur": ["Telur ceplok", "Telur dadar", "Telur rebus", "Telur balado"],
    "mie": ["Mi goreng", "Mi ayam", "Bihun"],
    "ayam": ["Ayam goreng", "Ayam bakar", "Opor ayam"],
    "daging": ["Rendang", "Steak", "Sate"],
    "ikan": ["Ikan goreng", "Ikan bakar"],
    "tahu": ["Tahu goreng"],
    "tempe": ["Tempe goreng", "Tempe orek"],
}
AMBIGUOUS = {
    "telur": "telur", "egg": "telur",
    "mie": "mie", "mie kuning": "mie", "mie instan": "mie", "mie instan double": "mie",
    "ramen": "mie", "indomie": "mie", "kwetiau": "mie", "mie aceh": "mie",
    "ayam betutu": "ayam", "ayam bumbu rujak": "ayam", "ayam woku manado": "ayam", "semur ayam": "ayam",
    "semur telur": "telur", "gurame asam manis": "ikan", "ikan asin": "ikan", "gulai ikan mas": "ikan",
    "ayam": "ayam", "ayam potong": "ayam", "ayam suwir": "ayam", "ayam kecap": "ayam", "ayam bacem": "ayam",
    "ayam bacem paha": "ayam", "ayam gulai": "ayam", "ayam gulai paha": "ayam", "ayam gulai dada": "ayam",
    "ayam pop": "ayam", "ayam pop paha": "ayam", "ayam pop dada": "ayam", "ayam cabe hijau": "ayam",
    "ayam asam manis": "ayam", "ayam rendang": "ayam", "ayam paha soto": "ayam", "nasi ayam goreng": "ayam",
    "daging": "daging", "daging sapi": "daging", "daging sapi potong": "daging", "dendeng balado": "daging",
    "ikan": "ikan", "gulai ikan": "ikan", "ikan teri": "ikan", "teri balado": "ikan",
    "tahu bakso": "tahu", "tahu putih": "tahu", "tahu bacem": "tahu", "tahu isi": "tahu",
    "tempe bacem": "tempe",
}


def normalize(name: str) -> str:
    return re.sub(r"\s+", " ", re.sub(r"[_\-]+", " ", name.strip().lower())).strip()


NAMES = [c[0] for c in CLASSES]
FOOD_IDS = {c[0]: c[1] for c in CLASSES}
_ALIAS = {normalize(a): c[0] for c in CLASSES for a in c[2]}


def map_name(raw: str):
    """-> nama kelas PureFit, ("mask", grup), IGNORE, atau None (tidak dikenal)."""
    n = normalize(raw)
    if n in _ALIAS:
        return _ALIAS[n]
    if n in AMBIGUOUS:
        return ("mask", AMBIGUOUS[n])
    return None
