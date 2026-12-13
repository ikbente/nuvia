#!/usr/bin/env python3
"""Copies the values used by foods.tsv out of the two public food tables into values.tsv.

Usage: extract_food_values.py <folder with the USDA "SR Legacy" CSV files> <Ciqual 2020 English .xls>
Needs the `xlrd` package. Only necessary after adding a food or changing a source number.

USDA FoodData Central, SR Legacy, April 2018 (public domain):
  https://fdc.nal.usda.gov/download-datasets
ANSES-Ciqual food composition table 2020 (CC BY 4.0):
  https://zenodo.org/records/4770202

Carbohydrates are stored without fibre, as on European labels. USDA lists them with fibre, Ciqual
without. An empty fibre column means the table has no value.
"""
import csv
import pathlib
import sys

import xlrd

DATA = pathlib.Path(__file__).parent / "food_data"
# Foods whose own record lacks fibre, with a closely related record that has it.
FIBRE_FROM = {"169760": "169756", "168930": "169757"}  # medium-grain rice from long-grain rice
ENERGY, PROTEIN, CARBS, FAT, FIBRE = "1008", "1003", "1005", "1004", "1079"


def wanted():
    rows = [line.split("\t") for line in (DATA / "foods.tsv").read_text(encoding="utf-8").splitlines()
            if line and not line.startswith("#")]
    return {row[1] for row in rows}


def read_usda(folder, ids):
    ids = ids | set(FIBRE_FROM.values())
    with open(folder / "food.csv", encoding="utf-8") as f:
        names = {r["fdc_id"]: r["description"] for r in csv.DictReader(f) if r["fdc_id"] in ids}
    values = {i: {} for i in ids}
    with open(folder / "food_nutrient.csv", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            if r["fdc_id"] in ids and r["nutrient_id"] in (ENERGY, PROTEIN, CARBS, FAT, FIBRE):
                values[r["fdc_id"]][r["nutrient_id"]] = float(r["amount"])
    for i in ids - set(FIBRE_FROM.values()):
        n = values[i]
        fibre = values[FIBRE_FROM[i]][FIBRE] if i in FIBRE_FROM else n.get(FIBRE)
        yield (f"usda:{i}", names[i].split(" (Includes")[0], n[ENERGY], n[PROTEIN],
               max(n[CARBS] - (fibre or 0), 0), n[FAT], fibre)


def read_ciqual(path, ids):
    sheet = xlrd.open_workbook(path).sheet_by_index(0)
    column = {str(cell.value): i for i, cell in enumerate(sheet.row(0))}

    def number(row, name):
        text = str(sheet.cell_value(row, column[name])).strip()
        if text in ("", "-"):
            return None
        # "traces" and "< 0.5" mean too little to measure.
        return 0.0 if text == "traces" or text.startswith("<") else float(text.replace(",", "."))

    for row in range(1, sheet.nrows):
        key = str(int(float(sheet.cell_value(row, column["alim_code"]))))
        if key in ids:
            yield (f"ciqual:{key}", sheet.cell_value(row, column["alim_nom_eng"]),
                   number(row, "Energy, Regulation EU No 1169/2011 (kcal/100g)"), number(row, "Protein (g/100g)"),
                   number(row, "Carbohydrate (g/100g)"), number(row, "Fat (g/100g)"), number(row, "Fibres (g/100g)"))


def main():
    sources = wanted()
    ids = {kind: {s.split(":")[1] for s in sources if s.startswith(kind)} for kind in ("usda", "ciqual")}
    rows = [*read_usda(pathlib.Path(sys.argv[1]), ids["usda"]), *read_ciqual(sys.argv[2], ids["ciqual"])]
    problems = sources - {r[0] for r in rows} | {r[0] for r in rows if None in r[2:6]}
    if problems:
        sys.exit(f"Missing or incomplete: {sorted(problems)}")
    lines = ["# Written by extract_food_values.py. Per 100 g: kcal, protein, carbs without fibre, fat, fibre."]
    for row in sorted(rows):
        lines.append("\t".join([*row[:2], *("" if v is None else f"{round(v, 2):g}" for v in row[2:])]))
    (DATA / "values.tsv").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"{len(rows)} foods")


main()
