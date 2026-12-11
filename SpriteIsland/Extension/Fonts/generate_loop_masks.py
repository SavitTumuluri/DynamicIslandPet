"""Rebuild IslandLoops.ttc with fontTools. Run after changing the clock grids."""
from copy import deepcopy
from pathlib import Path

from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTCollection, TTFont

ROOT = Path(__file__).resolve().parent
DIGITS = [f"D{i}" for i in range(10)]


def group(names):
    return "[" + " ".join(names) + "]"


def make_font(grid, ticks, columns, repeats):
    font = TTFont(ROOT / "SecondMask0.ttf", recalcTimestamp=False)
    name = f"IslandLoop{grid}{repeats}"
    for record in font["name"].names:
        if record.nameID in (1, 3, 4, 6):
            record.string = name.encode(record.getEncoding())
    for glyph in DIGITS + ["decimal", "colon"]:
        font["glyf"][glyph] = deepcopy(font["glyf"]["blank"])
        font["hmtx"][glyph] = (1000, 0)
    for table in font["cmap"].tables:
        table.cmap.update({48 + i: digit for i, digit in enumerate(DIGITS)})
        table.cmap.update({44: "decimal", 46: "decimal", 58: "colon"})

    # Each substituted clock digit is ten cells wide. One cell is painted.
    # All pose layers read the same clock and clip to their own cell.
    rules = []
    for phase in range(10):
        glyph = f"Pose{phase}"
        left = phase * 1000
        pen = TTGlyphPen(None)
        pen.moveTo((left, 0))
        pen.lineTo((left, 1000))
        pen.lineTo((left + 1000, 1000))
        pen.lineTo((left + 1000, 0))
        pen.closePath()
        font["glyf"][glyph] = pen.glyph()
        font["hmtx"][glyph] = (10000, left)
        for outer in range(ticks // columns):
            inner = [DIGITS[i] for i in range(columns)
                     if ((outer * columns + i) * repeats % ticks) * 10 // ticks == phase]
            if not inner:
                continue
            if grid == "T":
                context = f"{DIGITS[outer]} decimal {group(inner)}'"
            elif grid == "S":
                context = f"colon {DIGITS[outer]} {group(inner)}'"
            else:
                context = f"{DIGITS[outer]} colon {group(inner)} {group(DIGITS)}'"
            rules.append(f"sub {context} by {glyph};")
    features = "languagesystem DFLT dflt; languagesystem latn dflt; feature rlig {"
    addOpenTypeFeaturesFromString(font, features + "\n".join(rules) + "} rlig;")
    return font


collection = TTCollection()
for grid, ticks, columns in [("T", 100, 10), ("S", 60, 10), ("M", 60, 6)]:
    for repeats in range(1, ticks // 5 + 1):
        collection.fonts.append(make_font(grid, ticks, columns, repeats))
collection.save(ROOT / "IslandLoops.ttc")
