#!/usr/bin/env python3
"""Pack StarterPhotos/*.heic (starter dishes and ingredient photos) into
Lad/starter-photos.lpk, the one photo file that ships inside the app.

Asset catalogs keep an uncompressed copy next to every HEIC image, so the
photos live in our own LPK1 file instead ("LPK1" | uint32 LE header length |
header JSON {"files": {name: [offset, length]}} | bytes).
"""
import json
import os
import struct

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "StarterPhotos")
OUT = os.path.join(ROOT, "Lad", "starter-photos.lpk")

files, blobs, offset = {}, [], 0
for name in sorted(os.listdir(SRC)):
    if not name.endswith(".heic"):
        continue
    blob = open(os.path.join(SRC, name), "rb").read()
    files[name[:-5]] = [offset, len(blob)]
    blobs.append(blob)
    offset += len(blob)
header = json.dumps({"files": files}, separators=(",", ":")).encode()
with open(OUT, "wb") as handle:
    handle.write(b"LPK1" + struct.pack("<I", len(header)) + header)
    for blob in blobs:
        handle.write(blob)
print(f"{OUT}: {os.path.getsize(OUT) / 1e6:.1f} MB, {len(files)} photos")
