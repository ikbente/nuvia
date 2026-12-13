#!/usr/bin/env python3
"""Builds the bundled food library from typical recipes and USDA ingredient values.

Usage: build_food_db.py <folder with the USDA "SR Legacy" CSV files>
Source: https://fdc.nal.usda.gov/download-datasets (public domain, April 2018 release)

Carbohydrates are stored without fibre, as on European labels. USDA lists them with fibre.
"""
import csv
import json
import pathlib
import sys
import tomllib

HERE = pathlib.Path(__file__).parent
DATA = HERE / "food_data"
OUT = HERE.parent / "NuviaCore/Sources/NuviaCore/Resources/foods.json"
ENERGY, PROTEIN, CARBS, FAT, FIBRE = "1008", "1003", "1005", "1004", "1079"


def read_ingredients():
    rows = []
    for line in (DATA / "ingredients.tsv").read_text(encoding="utf-8").splitlines():
        if not line or line.startswith("#"):
            continue
        key, fdc, category, name, aliases, servings = line.split("\t")
        units = [s.split("=") for s in servings.split(";")]
        rows.append(dict(id=key, fdc=fdc, category=category, name=name, aliases=aliases.split(";"),
                         servings=[[label, float(grams)] for label, grams in units]))
    return rows


def read_usda(folder, ids):
    with open(folder / "food.csv", encoding="utf-8") as f:
        names = {r["fdc_id"]: r["description"] for r in csv.DictReader(f) if r["fdc_id"] in ids}
    values = {i: {} for i in ids}
    with open(folder / "food_nutrient.csv", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            if r["fdc_id"] in ids and r["nutrient_id"] in (ENERGY, PROTEIN, CARBS, FAT, FIBRE):
                values[r["fdc_id"]][r["nutrient_id"]] = float(r["amount"])
    for i in ids:
        missing = {ENERGY, PROTEIN, CARBS, FAT} - values[i].keys()
        if i not in names or missing:
            sys.exit(f"USDA food {i} is incomplete: {missing}")
    return names, values


def main():
    folder = pathlib.Path(sys.argv[1])
    ingredients = read_ingredients()
    names, usda = read_usda(folder, {i["fdc"] for i in ingredients})
    facts, foods = {}, []
    for i in ingredients:
        n = usda[i["fdc"]]
        facts[i["id"]] = (n[ENERGY], n[PROTEIN], max(n[CARBS] - n.get(FIBRE, 0), 0), n[FAT])
        foods.append(dict(
            id=i["id"], kind="ingredient", category=i["category"], name=i["name"],
            detail=names[i["fdc"]].split(" (Includes")[0], aliases=i["aliases"],
            per100g=[round(v, 1) for v in facts[i["id"]]], servings=i["servings"]))

    dishes = tomllib.loads((DATA / "dishes.toml").read_text(encoding="utf-8"))["dish"]
    print(f"{'dish':28}{'kcal':>6}{'P':>6}{'C':>6}{'F':>6}   first serving")
    for d in dishes:
        total = [sum(facts[k][n] * g / 100 for k, g in d["ingredients"].items()) for n in range(4)]
        lost = total[3] * d.get("fat_loss", 0)
        total[3] -= lost
        total[0] -= lost * 9
        per100 = [round(v / d["cooked"] * 100, 1) for v in total]
        foods.append(dict(
            id=d["id"], kind="dish", category=d["category"], name=d["name"], detail=d["detail"],
            aliases=d["aliases"], per100g=per100, servings=d["servings"],
            recipe=dict(cookedWeight=d["cooked"], ingredients=list(map(list, d["ingredients"].items())))))
        label, grams = d["servings"][0]
        print(f"{d['id']:28}" + "".join(f"{v:6.1f}" for v in per100)
              + f"   {label} {grams} g = {per100[0] * grams / 100:.0f} kcal")

    ids = [f["id"] for f in foods]
    if len(ids) != len(set(ids)):
        sys.exit("Duplicate ids")
    lines = ",\n".join(json.dumps(f, ensure_ascii=False, separators=(",", ":")) for f in foods)
    OUT.write_text(f"[\n{lines}\n]\n", encoding="utf-8")
    print(f"{len(dishes)} dishes, {len(ingredients)} ingredients, {OUT.stat().st_size // 1024} KB")


main()
