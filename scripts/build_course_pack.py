#!/usr/bin/env python3
"""Split dish photos into a small starter set that ships with the app and a
downloadable photo pack for the rest of the course.

  python3 scripts/build_course_pack.py            # convert + build the pack
  python3 scripts/build_course_pack.py --dry-run  # only print the plan

Steps:
1. The starter menu (first breakfasts and lunch/dinner pairs of the course) is
   written to the course as `starterRecipeIDs`.
2. Starter photos stay in Assets.xcassets, re-encoded as HEIC (1080 px).
   Ingredient photos stay too, re-encoded as HEIC at their own size.
3. All other dish photos move to CoursePhotos/<name>.jpg (sources, not in the
   app target) and are packed into one LPK1 file:
       "LPK1" | uint32 LE header length | header JSON | file bytes
   header: {"files": {"<image name>": [offset, length], ...}} with offsets
   counted from the first byte after the header.
4. index.json describes every pack for the app (id, version, file, size, sha256).

Since 1.0.2 the HEIC starter and ingredient photos live in StarterPhotos/ and
ship as Lad/starter-photos.lpk (scripts/build_starter_photos.py): asset
catalogs store an uncompressed copy next to every HEIC image.
"""
import hashlib
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Assets.xcassets")
SOURCES = os.path.join(ROOT, "CoursePhotos")
RECIPES = os.path.join(ROOT, "Lad", "public-recipes.json")
OUT = os.path.expanduser("~/dev/Lad-private/packs")
PACK_ID = "course-photos"
PACK_VERSION = 1
BREAKFASTS, PAIRS = 8, 10
DRY = "--dry-run" in sys.argv


def starter_ids(program):
    ids = list(program["breakfastRecipeIDs"][:BREAKFASTS])
    for pair in program["suggestedPairs"][:PAIRS]:
        for rid in ([pair["lunchRecipeID"], pair.get("dinnerRecipeID")] +
                    (pair.get("lunchExtraRecipeIDs") or []) + (pair.get("dinnerExtraRecipeIDs") or []) +
                    (pair.get("breakfastRecipeIDs") or [])):
            if rid and rid not in ids:
                ids.append(rid)
    return ids


def images_of(recipe):
    names = {recipe["imageId"]}
    names.update(x for x in (recipe.get("stepImageIDs") or []) if x)
    return names


def imageset_file(name):
    folder = os.path.join(ASSETS, name + ".imageset")
    if not os.path.isdir(folder):
        return None
    for entry in json.load(open(os.path.join(folder, "Contents.json")))["images"]:
        if entry.get("filename"):
            return os.path.join(folder, entry["filename"])
    return None


def heic(src, dst, size):
    subprocess.run(["sips", "-Z", str(size), "-s", "format", "heic", "-s", "formatOptions", "55",
                    src, "--out", dst], check=True, capture_output=True)


def to_heic_in_place(name, size):
    path = imageset_file(name)
    if not path or path.endswith(".heic"):
        return
    folder = os.path.dirname(path)
    out = os.path.join(folder, "photo.heic")
    if not DRY:
        heic(path, out, size)
        os.remove(path)
        json.dump({"images": [{"filename": "photo.heic", "idiom": "universal"}],
                   "info": {"author": "xcode", "version": 1}},
                  open(os.path.join(folder, "Contents.json"), "w"), indent=2)


def main():
    data = json.load(open(RECIPES))
    program = data["programs"][0]
    recipes = {r["id"]: r for r in data["recipes"]}
    starter = starter_ids(program)
    starter_images = set().union(*(images_of(recipes[i]) for i in starter))
    course_images = set().union(*(images_of(r) for r in data["recipes"]))
    sets = sorted(n[:-9] for n in os.listdir(ASSETS) if n.endswith(".imageset"))
    dish_sets = [n for n in sets if not n.startswith("Ingredient-") and n != "SplashPot"]
    moving = [n for n in dish_sets if n not in starter_images]
    packed = sorted(course_images - starter_images)
    print(f"starter: {len(starter)} dishes, {len(starter_images)} photos; "
          f"moving {len(moving)} photo sets out of the app; pack: {len(packed)} photos")
    if DRY:
        return

    program["starterRecipeIDs"] = starter
    with open(RECIPES, "w") as handle:
        json.dump(data, handle, ensure_ascii=False, indent=2)
        handle.write("\n")

    os.makedirs(SOURCES, exist_ok=True)
    for name in moving:
        path = imageset_file(name)
        if path:
            shutil.move(path, os.path.join(SOURCES, name + os.path.splitext(path)[1]))
            shutil.rmtree(os.path.dirname(path))
    for name in starter_images:
        to_heic_in_place(name, 1080)
    for name in sets:
        if name.startswith("Ingredient-"):
            to_heic_in_place(name, 512)

    os.makedirs(OUT, exist_ok=True)
    files, blobs, offset = {}, [], 0
    with tempfile.TemporaryDirectory() as tmp:
        for name in packed:
            candidates = [os.path.join(SOURCES, name + ext) for ext in (".jpg", ".jpeg", ".png", ".heic")]
            src = next((c for c in candidates if os.path.exists(c)), None)
            if not src:
                sys.exit(f"missing source photo for {name}")
            dst = os.path.join(tmp, name + ".heic")
            heic(src, dst, 1080)
            blob = open(dst, "rb").read()
            files[name] = [offset, len(blob)]
            blobs.append(blob)
            offset += len(blob)
    header = json.dumps({"files": files}, separators=(",", ":")).encode()
    file_name = f"{PACK_ID}-{PACK_VERSION}.lpk"
    pack_path = os.path.join(OUT, file_name)
    with open(pack_path, "wb") as handle:
        handle.write(b"LPK1" + struct.pack("<I", len(header)) + header)
        for blob in blobs:
            handle.write(blob)
    digest = hashlib.sha256(open(pack_path, "rb").read()).hexdigest()
    index_path = os.path.join(OUT, "index.json")
    index = json.load(open(index_path)) if os.path.exists(index_path) else {"packs": []}
    index["packs"] = [p for p in index["packs"] if p["id"] != PACK_ID] + [{
        "id": PACK_ID, "version": PACK_VERSION, "file": file_name,
        "bytes": os.path.getsize(pack_path), "sha256": digest, "count": len(files)}]
    json.dump(index, open(index_path, "w"), ensure_ascii=False, indent=2)
    print(f"{pack_path}: {os.path.getsize(pack_path) / 1e6:.1f} MB, {len(files)} photos")


if __name__ == "__main__":
    main()
