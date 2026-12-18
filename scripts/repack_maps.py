"""Repack the bundled custom maps into even packs of PACK_SIZE maps, sorted A-Z.

Each map becomes <MapName>/<files>, where <MapName> = the .map file's name
(the game wants Maps/X/X.map). Only game files are kept; duplicates dropped.
Usage: python repack_maps.py <old_maps_dir> <new_maps_dir>
"""
import os
import sys
import zipfile
from pathlib import PurePosixPath

PACK_SIZE = 50
KEEP = {".map", ".tga", ".ini", ".str", ".wak", ".scb", ".w3d", ".dds", ".png", ".jpg", ".csf", ".bik"}

src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)

maps = {}   # lower name -> (name, {arcname: (zip, member)})
for z in sorted(os.listdir(src), key=lambda n: (len(n), n)):
    if not z.endswith(".zip"):
        continue
    zp = os.path.join(src, z)
    with zipfile.ZipFile(zp) as zf:
        names = [n for n in zf.namelist() if not n.endswith("/")]
        for m in names:
            p = PurePosixPath(m.replace("\\", "/"))
            if p.suffix.lower() != ".map":
                continue
            folder, stem = str(p.parent), p.stem
            key = stem.lower()
            if key in maps:
                continue                       # duplicate map: keep the first
            files = {}
            for n in names:
                q = PurePosixPath(n.replace("\\", "/"))
                if str(q.parent) == folder and q.suffix.lower() in KEEP:
                    if q.suffix.lower() == ".map" and q.stem.lower() != key:
                        continue               # another map in the same folder
                    files[f"{stem}/{q.name}"] = (zp, n)
            maps[key] = (stem, files)

ordered = sorted(maps.values(), key=lambda t: t[0].lower())
print(f"{len(ordered)} unique maps")


packs = max(1, round(len(ordered) / PACK_SIZE))
for n in range(1, packs + 1):
    lo, hi = (n - 1) * len(ordered) // packs, n * len(ordered) // packs
    chunk = ordered[lo:hi]
    label = f"Map Pack {n:02d} ({len(chunk)} maps).zip"
    out = os.path.join(dst, label)
    opened = {}
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zout:
        for stem, files in chunk:
            for arc, (zp, member) in files.items():
                zf = opened.get(zp) or opened.setdefault(zp, zipfile.ZipFile(zp))
                zout.writestr(arc, zf.read(member))
    for zf in opened.values():
        zf.close()
    print(label, os.path.getsize(out) // 1048576, "MB")
