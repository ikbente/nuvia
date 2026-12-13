#!/usr/bin/env python3
"""Builds the bundled food library from public table values and typical recipes.

Reads tools/food_data: foods.tsv (what is offered), values.tsv (copied from USDA and Ciqual by
extract_food_values.py) and dishes.toml (typical recipes). Writes foods.json. No downloads needed.

Carbohydrates are stored without fibre, as on European labels.
"""
import json
import pathlib
import sys
import tomllib

HERE = pathlib.Path(__file__).parent
DATA = HERE / "food_data"
OUT = HERE.parent / "NuviaCore/Sources/NuviaCore/Resources/foods.json"
SERVINGS = HERE.parent / "Nuvia/Resources/Servings.xcstrings"
DISHES = {"main", "dough", "sandwich", "soup", "side", "dessert"}


def read_table(name):
    for line in (DATA / name).read_text(encoding="utf-8").splitlines():
        if line and not line.startswith("#"):
            yield line.split("\t")


def tidy(values):
    return [None if v is None else round(v, 1) for v in values]


def main():
    values = {key: (name, [float(n) if n else None for n in numbers])
              for key, name, *numbers in read_table("values.tsv")}
    facts, foods = {}, []
    for key, source, category, name, french, aliases, servings in read_table("foods.tsv"):
        if source not in values:
            sys.exit(f"{key}: no values for {source}, run extract_food_values.py")
        record, facts[key] = values[source]
        foods.append(dict(
            id=key, kind="prepared" if category in DISHES else "ingredient", category=category,
            name=name, nameFR=french, aliases=list(dict.fromkeys(aliases.split(";"))),
            per100g=tidy(facts[key]), source=source.split(":")[0], record=record,
            servings=[[label, float(amount)] for label, amount in (s.split("=") for s in servings.split(";"))]))

    dishes = tomllib.loads((DATA / "dishes.toml").read_text(encoding="utf-8"))["dish"]
    print(f"{'dish':28}{'kcal':>6}{'P':>6}{'C':>6}{'F':>6}{'fibre':>6}   first serving")
    for d in dishes:
        parts = [(facts[k], g) for k, g in d["ingredients"].items()]
        # Fibre is only known when it is known for every ingredient.
        total = [None if any(f[n] is None for f, _ in parts) else sum(f[n] * g / 100 for f, g in parts)
                 for n in range(5)]
        lost = total[3] * d.get("fat_loss", 0)
        total[3] -= lost
        total[0] -= lost * 9
        per100 = tidy([None if v is None else v / d["cooked"] * 100 for v in total])
        foods.append(dict(
            id=d["id"], kind="dish", category=d["category"], name=d["name"],
            nameFR=d.get("name_fr", d["name"]), detail=d["detail"], detailFR=d["detail_fr"],
            aliases=d["aliases"], per100g=per100, servings=d["servings"],
            recipe=dict(cookedWeight=d["cooked"], ingredients=list(map(list, d["ingredients"].items())))))
        label, grams = d["servings"][0]
        print(f"{d['id']:28}" + "".join("     ?" if v is None else f"{v:6.1f}" for v in per100)
              + f"   {label} {grams} g = {per100[0] * grams / 100:.0f} kcal")

    ids = [f["id"] for f in foods]
    if len(ids) != len(set(ids)):
        sys.exit("Duplicate ids")
    translated = json.loads(SERVINGS.read_text(encoding="utf-8"))["strings"]
    missing = {label for f in foods for label, _ in f["servings"]} - translated.keys()
    if missing:
        sys.exit(f"Add these serving names to {SERVINGS.name}: {sorted(missing)}")
    lines = ",\n".join(json.dumps(f, ensure_ascii=False, separators=(",", ":")) for f in foods)
    OUT.write_text(f"[\n{lines}\n]\n", encoding="utf-8")
    print(f"{len(dishes)} dishes, {len(foods) - len(dishes)} table foods, {OUT.stat().st_size // 1024} KB")


main()
