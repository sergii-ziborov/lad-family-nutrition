#!/usr/bin/env python3
"""Build an optional cuisine pack (LPK1) from prepared recipes and photos.

  python3 scripts/build_cuisine_pack.py packs/ua-home/pack-meta.json <work dir>

<work dir>/recipes.json holds {"recipes": [...], "strings": {"en": {...}, "uk": {...}}}
in the app's public recipe format; <work dir>/photos/<imageId>.png are the photos.
pack-meta.json describes the course and the store card (titles, summary,
credit). The pack holds pack.json ({"course", "recipes", "strings"}) and one
HEIC photo per imageId; index.json in ~/dev/Lad-private/packs gets its entry.
The adapted recipe texts are CC BY-SA, so a copy is kept in packs/<id>/ in
this (public) repository.
"""
import hashlib
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.environ.get("LAD_PACK_OUT") or os.path.expanduser("~/dev/Lad-private/packs")
ID = re.compile(r"^[A-Za-z0-9_-]{1,80}$")


def heic(src, dst):
    subprocess.run(["sips", "-Z", "1080", "-s", "format", "heic", "-s", "formatOptions", "55", src, "--out", dst],
                   check=True, capture_output=True)


def main():
    meta_path, work = sys.argv[1], sys.argv[2]
    meta = json.load(open(meta_path))
    data = json.load(open(os.path.join(work, "recipes.json")))
    recipes, strings = data["recipes"], data.get("strings", {})
    pack_id = meta["id"]
    ids = [r["id"] for r in recipes]
    assert len(ids) == len(set(ids)) and all(ID.match(i) for i in ids), "bad recipe ids"
    for r in recipes:
        assert ID.match(r["imageId"]), r["id"]
        # The app drops the whole pack if one recipe breaks its rules.
        assert r.get("difficulty") in (None, "easy", "moderate", "involved"), r["id"]
        assert all(k in (0, 1, 2) for k in r.get("mealKinds") or []), r["id"]
        assert r.get("courseRole") in (None, "main", "side"), r["id"]
        assert r["minutes"] > 0 and 1 <= (r.get("estimatedServings") or 1) <= 12, r["id"]
        assert all(1 <= m <= 600 for m in r.get("stepMinutes") or []), r["id"]
        assert all(i["unit"] and (i.get("amount") or 0) >= 0 for i in r["ingredients"]), r["id"]
        # A recipe without "source" is our own text; an adapted one names its page.
        assert "source" not in r or (isinstance(r["source"].get("revision"), int) and r["source"]["url"].startswith("https://")), r["id"]
        assert len(r["steps"]) == len(r.get("stepMinutes") or r["steps"]), r["id"]
        for text in [r["title"], r["caption"], *r["steps"]]:
            for lang in ("en", "uk"):
                assert text in strings.get(lang, {}), f"{lang} missing: {text[:60]}"

    course = {
        "id": pack_id, "titleRu": meta["title"]["ru"], "titleEn": meta["title"]["en"],
        "summaryRu": meta["summary"]["ru"], "summaryEn": meta["summary"]["en"], "summaryUk": meta["summary"]["uk"],
        "category": "cuisine", "access": "free", "status": "published",
        "recipeIDs": ids, "days": None, "suggestedPairs": None,
        "breakfastRecipeIDs": [r["id"] for r in recipes if 0 in (r.get("mealKinds") or [])],
    }
    for lang in ("en", "uk"):
        strings.setdefault(lang, {})[meta["title"]["ru"]] = meta["title"][lang]
        strings[lang][meta["summary"]["ru"]] = meta["summary"][lang]

    pack_json = json.dumps({"course": course, "recipes": recipes, "strings": strings},
                           ensure_ascii=False, separators=(",", ":")).encode()
    files, blobs, offset = {"pack.json": [0, len(pack_json)]}, [pack_json], len(pack_json)
    with tempfile.TemporaryDirectory() as tmp:
        for r in recipes:
            name = r["imageId"]
            src = next((os.path.join(work, "photos", name + ext) for ext in (".png", ".jpg", ".jpeg", ".heic")
                        if os.path.exists(os.path.join(work, "photos", name + ext))), None)
            if not src:
                sys.exit(f"missing photo {name}")
            dst = os.path.join(tmp, name + ".heic")
            heic(src, dst)
            blob = open(dst, "rb").read()
            files[name] = [offset, len(blob)]
            blobs.append(blob)
            offset += len(blob)
    header = json.dumps({"files": files}, separators=(",", ":")).encode()
    version = meta.get("version", 1)
    file_name = f"{pack_id}-{version}.lpk"
    os.makedirs(OUT, exist_ok=True)
    pack_path = os.path.join(OUT, file_name)
    with open(pack_path, "wb") as handle:
        handle.write(b"LPK1" + struct.pack("<I", len(header)) + header)
        for blob in blobs:
            handle.write(blob)
    digest = hashlib.sha256(open(pack_path, "rb").read()).hexdigest()
    index_path = os.path.join(OUT, "index.json")
    index = json.load(open(index_path)) if os.path.exists(index_path) else {"packs": []}
    index["packs"] = [p for p in index["packs"] if p["id"] != pack_id] + [{
        "id": pack_id, "version": version, "file": file_name, "bytes": os.path.getsize(pack_path),
        "sha256": digest, "count": len(files), "kind": "cuisine", "recipes": len(recipes),
        "title": meta["title"], "summary": meta["summary"], "credit": meta["credit"], "creditURL": meta["creditURL"]}]
    json.dump(index, open(index_path, "w"), ensure_ascii=False, indent=2)

    if "--no-public" not in sys.argv:
        public = os.path.join(ROOT, "packs", pack_id)
        os.makedirs(public, exist_ok=True)
        shutil.copy(os.path.join(work, "recipes.json"), os.path.join(public, "recipes.json"))
    print(f"{pack_path}: {os.path.getsize(pack_path) / 1e6:.1f} MB, {len(recipes)} recipes")


if __name__ == "__main__":
    main()
