#!/usr/bin/env python3
"""Builds the bundled food photographs from Wikimedia Commons.

Usage: python3 tools/build_photos.py <download folder>

Reads tools/food_data/photos.tsv (one line per food: id, Commons file name, "exact" or "similar",
and the crop as "x,y,zoom", where x and y are the centre from 0 to 1) and writes one 4:3 WebP per
food plus credits.json to Nuvia/Resources/FoodPhotos. Needs Pillow. Pictures already in the
download folder are not fetched again.

Every photo in the list was looked at before it was added. Only public domain, CC0, CC BY and
CC BY-SA pictures are accepted. The cropped copies stay under the licence of the original.
"""
import csv
import hashlib
import html
import json
import pathlib
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

from PIL import Image, ImageOps

ROOT = pathlib.Path(__file__).resolve().parent.parent
LIST = ROOT / "tools/food_data/photos.tsv"
OUTPUT = ROOT / "Nuvia/Resources/FoodPhotos"
FOODS = ROOT / "NuviaCore/Sources/NuviaCore/Resources/foods.json"
HEADERS = {"User-Agent": "Nuvia/1.0"}
ACCEPTED = re.compile(r"^(cc0|cc[ -]by(-sa)?([ -][0-9.]+.*)?|public domain|pd\b.*|no restrictions)$", re.I)
SIZES = {"dish": (800, 600), "ingredient": (640, 480)}


def fetch(url):
    for attempt in range(6):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=HEADERS), timeout=60) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            if error.code not in (429, 500, 502, 503):
                raise
            time.sleep(int(error.headers.get("Retry-After") or 10 * (attempt + 1)))
    raise SystemExit(f"No answer from {url}")


def text(value):
    """Plain text of an author field, which Commons stores as HTML."""
    value = re.sub(r"<(style|script).*?</\1>", "", value, flags=re.S)
    value = re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", value))).strip()
    value = re.sub(r"No machine-readable author provided\. (.*?) assumed \(based on copyright claims\)\.", r"\1", value)
    value = re.sub(r"\s*\(\s*(talk|T ALK|deed)\s*\)", "", value)
    return value.replace(" ,", ",").replace("( ", "(").replace(" )", ")")[:140]


def describe(files):
    """Licence, author and a 1280-pixel address for every file, 50 at a time."""
    found = {}
    for start in range(0, len(files), 50):
        query = urllib.parse.urlencode({
            "action": "query", "format": "json", "formatversion": 2, "prop": "imageinfo",
            "iiprop": "url|size|extmetadata", "iiurlwidth": 1280,
            "iiextmetadatafilter": "LicenseShortName|LicenseUrl|Artist|Attribution",
            "titles": "|".join(files[start:start + 50]),
        })
        answer = json.loads(fetch("https://commons.wikimedia.org/w/api.php?" + query))["query"]
        names = {entry["to"]: entry["from"] for entry in answer.get("normalized", [])}
        for page in answer["pages"]:
            if "imageinfo" in page:
                found[names.get(page["title"], page["title"])] = page["imageinfo"][0]
        time.sleep(1)
    return found


def crop(picture, size, x, y, zoom):
    width, height = picture.size
    ratio = size[0] / size[1]
    box_width = min(width, height * ratio) / zoom
    box_height = box_width / ratio
    left = min(max(x * width - box_width / 2, 0), width - box_width)
    top = min(max(y * height - box_height / 2, 0), height - box_height)
    return picture.resize(size, Image.LANCZOS, box=(left, top, left + box_width, top + box_height))


def main():
    downloads = pathlib.Path(sys.argv[1])
    downloads.mkdir(parents=True, exist_ok=True)
    OUTPUT.mkdir(parents=True, exist_ok=True)
    foods = {food["id"]: food for food in json.loads(FOODS.read_text())}
    with LIST.open(newline="") as handle:
        rows = [row for row in csv.reader(handle, delimiter="\t") if row and not row[0].startswith("#")]

    unknown = [row[0] for row in rows if row[0] not in foods]
    if unknown or len({row[0] for row in rows}) != len(rows):
        raise SystemExit(f"Unknown or repeated foods: {unknown}")
    facts = describe(sorted({row[1] for row in rows}))

    credits, total = [], 0
    for identifier, name, match, *rest in rows:
        if name not in facts:
            raise SystemExit(f"{identifier}: {name} is not on Commons")
        info = facts[name]
        meta = {key: entry["value"] for key, entry in info["extmetadata"].items()}
        licence = text(meta.get("LicenseShortName", ""))
        if not ACCEPTED.match(licence) or match not in ("exact", "similar"):
            raise SystemExit(f"{identifier}: {licence!r}, {match!r} cannot be used")

        original = downloads / hashlib.sha1(name.encode()).hexdigest()
        if not original.exists():
            original.write_bytes(fetch((info.get("thumburl") or info["url"]).split("?")[0]))
            time.sleep(0.5)
        picture = ImageOps.exif_transpose(Image.open(original))
        if picture.mode != "RGB":
            picture = picture.convert("RGBA")
            picture = Image.alpha_composite(Image.new("RGBA", picture.size, "white"), picture).convert("RGB")
        x, y, zoom = map(float, rest[0].split(",")) if rest and rest[0] else (0.5, 0.5, 1)
        size = SIZES["ingredient" if foods[identifier]["kind"] == "ingredient" else "dish"]
        target = OUTPUT / f"{identifier}.webp"
        crop(picture, size, x, y, zoom).save(target, "WEBP", quality=72, method=6)
        total += target.stat().st_size

        link = meta.get("LicenseUrl")
        credits.append({
            "id": identifier,
            "author": text(meta.get("Attribution") or meta.get("Artist") or "") or "Unknown author",
            "license": licence,
            **({"licenseURL": link if link.startswith("http") else "https:" + link} if link else {}),
            "source": info["descriptionurl"],
            "isExact": match == "exact",
        })

    kept = {f"{row[0]}.webp" for row in rows}
    for file in OUTPUT.glob("*.webp"):
        if file.name not in kept:
            file.unlink()
    credits.sort(key=lambda credit: credit["id"])
    (OUTPUT / "credits.json").write_text(json.dumps(credits, ensure_ascii=False, indent=1) + "\n")
    print(f"{len(rows)} photos, {total / 1e6:.1f} MB; without photo: {sorted(set(foods) - {row[0] for row in rows})}")


if __name__ == "__main__":
    main()
