#!/usr/bin/env python3
"""Builds products.json, the popular packaged products that work without a connection.

Usage (nothing large is stored):
  curl -sSL -A 'Nuvia/1.0' https://static.openfoodfacts.org/data/en.openfoodfacts.org.products.csv.gz \\
    | gzip -dc | python3 tools/build_products.py <export date>

Data: Open Food Facts contributors, https://openfoodfacts.org, Open Database License (ODbL) 1.0,
contents under the Database Contents License. The file stays separate from foods.json because
the ODbL applies to it.

Products are chosen by how often they were scanned in each market, then checked: implausible or
incomplete values and near-duplicates are left out. Names in English and French, which the
export lacks, are then requested for the chosen products only.
"""
import collections
import json
import math
import pathlib
import re
import sys
import time
import unicodedata
import urllib.parse
import urllib.request

OUT = pathlib.Path(__file__).parent.parent / "NuviaCore/Sources/NuviaCore/Resources/products.json"
IMAGES = "https://images.openfoodfacts.org/images/products/"
# Number of products per market. A product popular in several markets counts once.
MARKETS = {"fr": 1000, "ca": 600, "us": 700, "be": 350, "ch": 350}
# People who scan products scan few sweets and soft drinks, so the best-known brands of these
# markets get their most scanned products whatever the rank.
BRANDS = """kitkat|kit kat|twix|snickers|mars|bounty|milka|haribo|toblerone|smarties|m&m's|kinder|raffaello|ferrero rocher
lindt|cote d'or|oreo|lu|pringles|doritos|lay's|cheetos|ritz|tuc|ruffles|fritos|cheez-it|goldfish|reese's|hershey's|skittles
starburst|ben & jerry's|haagen-dazs|magnum|cornetto|fanta|sprite|pepsi|7up|dr pepper|mountain dew|schweppes|lipton|red bull
monster|gatorade|powerade|tropicana|innocent|starbucks|leibniz|bonne maman|st michel|nesquik|kellogg's|cheerios|quaker
danone|activia|la laitiere|yoplait|chobani|fage|president|babybel|la vache qui rit|boursin|philadelphia|kraft|heinz|amora
maille|knorr|maggi|barilla|panzani|buitoni|findus|picard|mccain|fleury michon|herta|president's choice|compliments
no name|selection|coop|migros|m-classic|emmi|zweifel|ovomaltine|rivella|delhaize|vico|tyrrell's|clif|nature valley
quest|kind|skippy|jif|campbell's|stouffer's|digiorno|eggo|pillsbury|nutella|vachon|tim hortons|black diamond|cracker barrel"""
BRANDS = [b.strip() for line in BRANDS.splitlines() for b in line.split("|")]
PER_BRAND = 6
YEARS = ("2026", "2025")
RANK = re.compile(r"top-(\d+)-(" + "|".join(MARKETS) + r")-scans-(" + "|".join(YEARS) + ")")
LIQUID = re.compile(r"\d\s*(ml|cl|dl|l|litres?|liters?|fl\.? ?oz)\b", re.I)
SOLID = re.compile(r"\d\s*(g|gr|grams?|kg|oz|lb)\b", re.I)
COMPANY = re.compile(r"\b(gmbh|s\.?a\.?|nv|srl|s\.r\.l|sas|ltd|inc|llc|co|services|france|belux|belgium)\b\.?", re.I)
# Energy of these does not follow from protein, carbs and fat.
OTHER_ENERGY = re.compile(r"alcohol|beer|wine|spirit|cider|chewing|sweetener|sugar-free|candies|vinegar", re.I)


def number(text):
    try:
        value = float(text)
    except ValueError:
        return None
    return value if math.isfinite(value) and value >= 0 else None


def is_barcode(code):
    if not code.isdigit() or len(code) not in (8, 12, 13):
        return False
    digits = [int(c) for c in code]
    total = sum(d * (3 if i % 2 == 0 else 1) for i, d in enumerate(reversed(digits[:-1])))
    return (10 - total % 10) % 10 == digits[-1]


def tidy(text):
    text = re.sub(r"[\s\u200b]+", " ", text.replace("&quot;", '"').replace("&amp;", "&").replace("&#39;", "'")).strip(" -,.;")
    # Names typed in capitals are hard to read in a list.
    if len(text) > 4 and text.upper() == text:
        text = text.capitalize()
    return text[:1].upper() + text[1:]


def fold(text):
    plain = unicodedata.normalize("NFKD", text.lower().replace("œ", "oe"))
    return " ".join(sorted(re.sub(r"[^a-z0-9]+", " ", plain.encode("ascii", "ignore").decode()).split()))


def read(line, columns):
    """A usable product, or None."""
    row = dict(zip(columns, line))
    ranks = {}
    for size, market, year in RANK.findall(row["popularity_tags"]):
        ranks[market] = min(ranks.get(market, 10**9), int(size) * (1 if year == YEARS[0] else 2))
    if not ranks or not is_barcode(row["code"]):
        return None
    name = tidy(row["product_name"])
    brands = [b for b in map(tidy, row["brands"].split(",")) if b]
    brands = [b for b in brands if not COMPANY.search(b)] or brands
    brand = next((b for b in brands if fold(b) and fold(b) in fold(name)), brands[0] if brands else "")
    if not usable(name) or "�" in brand:
        return None
    kcal = number(row["energy-kcal_100g"])
    if kcal is None and (kj := number(row["energy-kj_100g"])) is not None:
        kcal = kj / 4.184
    protein, carbs, fat = (number(row[f"{n}_100g"]) for n in ("proteins", "carbohydrates", "fat"))
    fibre = number(row["fiber_100g"])
    if None in (kcal, protein, carbs, fat) or kcal > 905 or protein + carbs + fat > 102:
        return None
    if fibre is not None and fibre > 60:
        fibre = None
    category = row.get("main_category", "")
    expected = protein * 4 + carbs * 4 + fat * 9
    # US labels count fibre as carbs, so allow for it in both directions.
    if abs(kcal - expected) > max(25, expected * 0.2) + (fibre or 0) * 4 and not OTHER_ENERGY.search(category):
        return None
    size = row["quantity"] or row["serving_size"]
    liquid = bool(LIQUID.search(size)) and not SOLID.search(size)
    serving = number(row["serving_quantity"])
    image = row["image_small_url"] or row["image_url"]
    return dict(
        code=row["code"], name=name, brand=brand, brands=brands, facts=[kcal, protein, carbs, fat, fibre], liquid=liquid,
        serving=serving if serving and 1 <= serving <= 1000 else None,
        image=image.removeprefix(IMAGES) if image.startswith(IMAGES) else None,
        scans=number(row["unique_scans_n"]) or 0, ranks=ranks)


def add_names(products):
    """English and French names, and whether values are per 100 ml. Ten requests a minute are allowed."""
    codes = [p["code"] for p in products]
    found = {}
    for start in range(0, len(codes), 100):
        query = urllib.parse.urlencode({
            "q": "code:(" + " OR ".join(codes[start:start + 100]) + ")", "page_size": 100, "langs": "fr,en",
            "fields": "code,product_name_en,product_name_fr,nutrition_data_per"})
        request = urllib.request.Request(
            f"https://search.openfoodfacts.org/search?{query}", headers={"User-Agent": "Nuvia/1.0"})
        for attempt in range(5):
            try:
                with urllib.request.urlopen(request, timeout=60) as response:
                    found |= {p["code"]: p for p in json.load(response)["hits"]}
                break
            except (OSError, ValueError) as error:
                print(f"batch {start}: {error}, trying again", file=sys.stderr)
                time.sleep(30)
        time.sleep(7)
    print(f"names for {len(found)} of {len(codes)}")
    for p in products:
        names = found.get(p["code"], {})
        english, french = (tidy(names.get(f"product_name_{l}") or "") for l in ("en", "fr"))
        p["name"] = english if usable(english) else p["name"]
        p["french"] = french if usable(french) and french != p["name"] else None
        if names.get("nutrition_data_per") == "100ml":
            p["liquid"] = True


def usable(name):
    return 2 <= len(name) <= 70 and bool(re.search(r"[A-Za-zÀ-ÿ]{2}", name)) and not re.search(r"https?:|\?\?|�", name)


def main():
    source = (line.decode("utf-8", "replace").rstrip("\n").split("\t") for line in sys.stdin.buffer)
    columns = next(source)
    products = [p for line in source if len(line) == len(columns) and (p := read(line, columns))]
    # Of the many packages of one product, keep the one best known in any of the markets.
    products.sort(key=lambda p: (min(p["ranks"].values()), -p["scans"]))

    unique, seen = [], {}
    for p in products:
        same = seen.setdefault(fold(p["name"]), [])
        double = next((q for q in same if fold(p["brand"]) == fold(q["brand"])
                       or abs(p["facts"][0] - q["facts"][0]) <= 0.05 * q["facts"][0] + 1), None)
        if double:
            double["scans"] = max(double["scans"], p["scans"])
            for market, rank in p["ranks"].items():
                double["ranks"][market] = min(rank, double["ranks"].get(market, rank))
            continue
        same.append(p)
        unique.append(p)

    chosen = {}
    for market, wanted in MARKETS.items():
        ranked = sorted((p for p in unique if market in p["ranks"]), key=lambda p: (p["ranks"][market], -p["scans"]))
        for p in ranked[:wanted]:
            chosen[p["code"]] = p
    by_brand = collections.defaultdict(list)
    for p in sorted(unique, key=lambda p: -p["scans"]):
        for brand in {p["brand"], *p["brands"]}:
            by_brand[fold(brand)].append(p)
    for brand in BRANDS:
        found = by_brand[fold(brand)]
        if not found:
            print(f"nothing from {brand}")
        chosen |= {p["code"]: p for p in found[:PER_BRAND]}
    rows = sorted(chosen.values(), key=lambda p: (-p["scans"], p["code"]))
    add_names(rows)

    def short(value):
        return None if value is None else int(value) if value == int(value) else round(value, 1)

    lines = [json.dumps([
        p["code"], p["name"], p["french"], p["brand"], *(short(round(v, 1)) if v is not None else None for v in p["facts"]),
        p["liquid"], short(p["serving"]), p["image"], round(min(math.log10(max(p["scans"], 1)) / 4, 1), 2),
    ], ensure_ascii=False, separators=(",", ":")) for p in rows]
    OUT.write_text(f'{{"exported":"{sys.argv[1]}","products":[\n' + ",\n".join(lines) + "\n]}\n", encoding="utf-8")
    print(f"{len(products)} usable, {len(unique)} different, {len(rows)} chosen, {OUT.stat().st_size // 1024} KB")
    print(collections.Counter(m for p in rows for m in p["ranks"]))


main()
