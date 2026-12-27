#!/usr/bin/env python3
"""Adds the four card suits to the Android app's font (Nunito, SIL Open Font License 1.1, no reserved font name).

Nunito has no ♠ ♥ ♦ ♣. Without them a phone takes the signs from another font, and many show a coloured emoji in the
middle of a sentence such as "7♥ kartını at". The outlines are the ones of android/.../ui/Glyph.kt (a square of 1, y down).

    pip install fonttools
    python3 Tools/add_suits_to_font.py            # after replacing the font files
    python3 Tools/add_suits_to_font.py --check
"""
import glob
import os
import sys

from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

FONTS = os.path.join(os.path.dirname(__file__), "..", "android/app/src/main/res/font/nunito_*.ttf")
SIDE, SHIFT_UP, SPACE = 760, -28, 34         # size of the square, how far it hangs below the line, space on both sides
K = 0.5523                                    # a quarter of a circle as a curve


def circle(pen, x, y, r):
    pen.moveTo((x, y - r))
    pen.curveTo((x + K * r, y - r), (x + r, y - K * r), (x + r, y))
    pen.curveTo((x + r, y + K * r), (x + K * r, y + r), (x, y + r))
    pen.curveTo((x - K * r, y + r), (x - r, y + K * r), (x - r, y))
    pen.curveTo((x - r, y - K * r), (x - K * r, y - r), (x, y - r))
    pen.closePath()


def spades(p):
    p.moveTo((.5, .02))
    p.curveTo((.60, .16), (.97, .38), (.97, .62)); p.curveTo((.97, .77), (.86, .85), (.74, .85))
    p.curveTo((.65, .85), (.58, .81), (.54, .74)); p.curveTo((.55, .84), (.59, .92), (.67, .98))
    p.lineTo((.33, .98)); p.curveTo((.41, .92), (.45, .84), (.46, .74))
    p.curveTo((.42, .81), (.35, .85), (.26, .85)); p.curveTo((.14, .85), (.03, .77), (.03, .62))
    p.curveTo((.03, .38), (.40, .16), (.5, .02)); p.closePath()


def hearts(p):
    p.moveTo((.5, .96))
    p.curveTo((.40, .84), (.03, .62), (.03, .32)); p.curveTo((.03, .15), (.15, .05), (.28, .05))
    p.curveTo((.39, .05), (.47, .12), (.5, .22)); p.curveTo((.53, .12), (.61, .05), (.72, .05))
    p.curveTo((.85, .05), (.97, .15), (.97, .32)); p.curveTo((.97, .62), (.60, .84), (.5, .96)); p.closePath()


def diamonds(p):
    p.moveTo((.5, .02))
    p.qCurveTo((.66, .30), (.88, .5)); p.qCurveTo((.66, .70), (.5, .98))
    p.qCurveTo((.34, .70), (.12, .5)); p.qCurveTo((.34, .30), (.5, .02)); p.closePath()


def clubs(p):
    for x, y in ((.5, .25), (.245, .59), (.755, .59)):
        circle(p, x, y, .225)
    p.moveTo((.40, .38)); p.lineTo((.60, .38)); p.lineTo((.68, .58)); p.lineTo((.54, .62))
    p.curveTo((.55, .80), (.59, .91), (.67, .98)); p.lineTo((.33, .98)); p.curveTo((.41, .91), (.45, .80), (.46, .62))
    p.lineTo((.32, .58)); p.closePath()


SUITS = {0x2660: ("spade", spades, .03, .97), 0x2665: ("heart", hearts, .03, .97),
         0x2666: ("diamond", diamonds, .12, .88), 0x2663: ("club", clubs, .02, .98)}


def add(path):
    font = TTFont(path)
    glyphs, order = font["glyf"], font.getGlyphOrder()
    for code, (name, draw, left, right) in SUITS.items():
        out = TTGlyphPen(None)
        # The square is turned upside down on the way (fonts count upwards), which also turns the contours the right way round.
        draw(TransformPen(Cu2QuPen(out, max_err=0.8), (SIDE, 0, 0, -SIDE, SPACE - left * SIDE, SIDE + SHIFT_UP)))
        if name not in order:
            order = order + [name]
            font.setGlyphOrder(order)
        glyph = out.glyph()
        glyph.recalcBounds(glyphs)
        glyphs[name] = glyph
        font["hmtx"][name] = (round((right - left) * SIDE) + 2 * SPACE, glyph.xMin)
        for table in font["cmap"].tables:
            if table.isUnicode():
                table.cmap[code] = name
    font.save(path)


def main():
    files = sorted(glob.glob(FONTS))
    missing = [os.path.basename(f) for f in files if any(code not in TTFont(f).getBestCmap() for code in SUITS)]
    if "--check" in sys.argv:
        if missing or not files:
            sys.exit("no card suits in: " + ", ".join(missing or ["(no font files)"]))
        print(f"{len(files)} font files have the card suits")
        return
    for f in files:
        add(f)
        print("ok", os.path.basename(f), os.path.getsize(f), "bytes")


if __name__ == "__main__":
    main()
