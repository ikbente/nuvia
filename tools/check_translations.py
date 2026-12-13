#!/usr/bin/env python3
"""Fails when a text shown by the app has no French translation.

Usage: python3 tools/check_translations.py <DerivedData folder>

The Swift compiler writes every localizable text it finds to .stringsdata files. This compares
them with Nuvia/Resources/Localizable.xcstrings.
"""
import json
import pathlib
import sys

CATALOG = pathlib.Path(__file__).resolve().parent.parent / "Nuvia/Resources/Localizable.xcstrings"


def has_text(localization):
    """True when a plain text or every plural form is filled in and marked as translated."""
    if "stringUnit" in localization:
        unit = localization["stringUnit"]
        return unit["state"] == "translated" and bool(unit["value"])
    forms = localization.get("variations", {}).get("plural", {})
    return "other" in forms and all(has_text(form) for form in forms.values())


def main():
    used = {}
    for file in pathlib.Path(sys.argv[1]).rglob("*.stringsdata"):
        data = json.loads(file.read_text())
        for entry in data.get("tables", {}).get("Localizable", []):
            used.setdefault(entry["key"], pathlib.Path(data.get("source", file.name)).name)
    if not used:
        raise SystemExit("No texts found: is SWIFT_EMIT_LOC_STRINGS on, and was the app built?")

    strings = json.loads(CATALOG.read_text())["strings"]
    missing = sorted(
        (source, key) for key, source in used.items()
        if key.strip() and strings.get(key, {}).get("shouldTranslate", True)
        and not has_text(strings.get(key, {}).get("localizations", {}).get("fr", {})))
    for source, key in missing:
        print("MISSING", source, json.dumps(key, ensure_ascii=False))
    for key in sorted(set(strings) - set(used)):
        print("UNUSED", json.dumps(key, ensure_ascii=False))
    print(f"{len(used)} texts, {len(missing)} without French")
    sys.exit(1 if missing else 0)


if __name__ == "__main__":
    main()
