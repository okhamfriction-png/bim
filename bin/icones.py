#!/usr/bin/env python3
"""Tire de lib/icones.dart les icônes du bureau et d'Android : mêmes dessins, mêmes couleurs partout.

Écrit bureau/src/lib/icones.js, les pastilles du widget (drawable/ic_*.xml), Icones.kt et la petite
police assets/BimIcones.ttf (ce que Material ne dessine pas). Demande fontTools et le Flutter du Mac.
Material Icons : Google, licence Apache 2.0.
"""
import json, math, os, re, sys
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.recordingPen import RecordingPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FLUTTER = os.environ.get("FLUTTER_ROOT") or os.path.expanduser("~/development/flutter")
A_LA_MAIN = "Fait par bin/icones.py depuis lib/icones.dart : ne pas modifier à la main."

# Les autres icônes du bureau, celles des boutons et des titres : les mêmes qu'au téléphone.
BUREAU = """add add_task alarm archive unarchive auto_awesome autorenew bolt calendar_month campaign child_care confirmation_number contacts copy
delete diamond directions edit edit_calendar edit_note emoji_events event event_busy event_note favorite flag folder forum
filter_alt group groups help history hourglass_top label lightbulb link link_off lock lock_open military_tech notes
notifications_active open_in_full palette pets place push_pin thumb_up thumb_down repeat schedule self_improvement family_restroom
settings shield shopping_cart spa sports_basketball sticky_note_2 subtitles task_alt title tune
vpn_key checklist event_available date_range sync account_circle
visibility warning wb_sunny workspace_premium format_quote mic call close check person
apps donut_large bar_chart calendar_view_week chevron_left chevron_right arrow_upward arrow_downward arrow_forward drag_handle compare_arrows swap_horiz done_all
check_circle timelapse cancel update more_time expand_more expand_less play_circle work theater_comedy local_parking""".split()


def lire(p):
    return open(os.path.join(RACINE, p), encoding="utf-8").read()


def ecrire(p, s):
    os.makedirs(os.path.dirname(os.path.join(RACINE, p)), exist_ok=True)
    open(os.path.join(RACINE, p), "w", encoding="utf-8").write(s)


def story(pen):
    """L'anneau en pointillés d'une story et son « + », comme dans Publier. Repère de 24, y vers le haut."""
    K = 0.5523
    n, R, e = 7, 9.6, 1.15  # segments, rayon, demi-épaisseur
    pas, plein = 2 * math.pi / n, 2 * math.pi / n * 0.52
    pt = lambda a, r: (12 + r * math.cos(a), 12 + r * math.sin(a))
    def arc(a0, a1, r):
        k = 4 / 3 * math.tan((a1 - a0) / 4) * r
        (x0, y0), (x1, y1) = pt(a0, r), pt(a1, r)
        pen.curveTo((x0 - k * math.sin(a0), y0 + k * math.cos(a0)), (x1 + k * math.sin(a1), y1 - k * math.cos(a1)), (x1, y1))
    def bout(a, sens):  # l'extrémité d'un trait, arrondie : un demi-rond en deux quarts
        ux, uy = math.cos(a) * sens, math.sin(a) * sens
        tx, ty = -uy, ux
        (cx, cy), q = pt(a, R), e * K
        p0, m, p1 = (cx + ux * e, cy + uy * e), (cx + tx * e, cy + ty * e), (cx - ux * e, cy - uy * e)
        pen.curveTo((p0[0] + tx * q, p0[1] + ty * q), (m[0] + ux * q, m[1] + uy * q), m)
        pen.curveTo((m[0] - ux * q, m[1] - uy * q), (p1[0] + tx * q, p1[1] + ty * q), p1)
    for i in range(n):
        a0 = math.pi / 2 + i * pas - plein / 2
        a1 = a0 + plein
        pen.moveTo(pt(a0, R + e)); arc(a0, a1, R + e)
        bout(a1, 1)
        arc(a1, a0, R - e)
        bout(a0, -1)
        pen.closePath()
    l, w = 4.3, 1.15  # le « + », d'un seul tenant
    P = [(-w, l), (-w, w), (-l, w), (-l, -w), (-w, -w), (-w, -l), (w, -l), (w, -w), (l, -w), (l, w), (w, w), (w, l)]
    pen.moveTo((12 + P[0][0], 12 + P[0][1]))
    for x, y in P[1:]:
        pen.lineTo((12 + x, 12 + y))
    pen.closePath()


def main():
    src = lire("lib/icones.dart")
    teintes = {n: int(h, 16) for n, h in re.findall(r"const (_\w+) = Color\(0x([0-9A-F]{8})\)", src)}
    looks = {k: (n, i, teintes[c]) for k, n, i, c in
             re.findall(r"^  '(\w+)': \('([^']+)', (Icons\.\w+|BimIcones\.\w+), (_\w+)\),$", src, re.M)}
    regles = re.findall(r"^  \('(\w+)', r'([^']+)'\),$", src, re.M)
    plain = dict(re.findall(r"'(.)': '(\\?.{1,2}?)'(?=[,}])", src[src.index("const _plain"):src.index("/// Le sujet que dit")]))
    assert len(looks) > 30 and len(regles) > 30 and len(plain) > 12, "lib/icones.dart n'a pas la forme attendue"
    assert all(k in looks for k, _ in regles)

    noms = open(FLUTTER + "/packages/flutter/lib/src/material/icons.dart", encoding="utf-8").read()
    code = {n: int(h, 16) for n, h in re.findall(r"static const IconData (\w+) = IconData\(\s*0x([0-9a-f]+)", noms)}
    police = TTFont(FLUTTER + "/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf")
    cmap, glyphes, em = police.getBestCmap(), police.getGlyphSet(), police["head"].unitsPerEm

    def trace(icone, x=0.0, y=0.0, cote=24.0):
        s = SVGPathPen(None, ntos=lambda v: ("%.2f" % v).rstrip("0").rstrip(".") or "0")
        if icone == "BimIcones.story":
            k = cote / 24
            story(TransformPen(s, (k, 0, 0, -k, x, y + cote)))
        else:
            k = cote / em
            glyphes[cmap[code[icone.removeprefix("Icons.")]]].draw(TransformPen(s, (k, 0, 0, -k, x, y + cote)))
        return s.getCommands()

    # Le bureau
    js = [f"// {A_LA_MAIN}", "// Material Icons : Google, licence Apache 2.0.", "",
          "/** Un sujet : son nom, sa couleur, son dessin (repère de 24). */", "export const LOOKS = {"]
    js += [f"  {k}: {{ name: {json.dumps(n, ensure_ascii=False)}, color: '#{c & 0xFFFFFF:06x}', d: '{trace(i)}' }},"
           for k, (n, i, c) in looks.items()]
    js += ["};", "/** Ce qu'un titre dit de lui-même : la première règle qui prend gagne. */", "export const RULES = ["]
    js += [f"  ['{k}', /{r}/]," for k, r in regles]
    js += ["];", f"export const PLAIN = {json.dumps({a: b[-1] if b[0] == chr(92) else b for a, b in plain.items()}, ensure_ascii=False)};",
           "/** Les icônes des boutons et des titres. */", "export const GLYPHS = {"]
    js += [f"  {n}: '{trace('Icons.' + n + '_rounded')}'," for n in sorted(BUREAU)]
    js += ["};", ""]
    ecrire("bureau/src/lib/icones.js", "\n".join(js))

    # Android : la pastille entière, carré teinté et dessin, telle que dans l'appli
    res = "android/app/src/main/res/drawable"
    for f in os.listdir(os.path.join(RACINE, res)):
        if f.startswith("ic_look_"):
            os.remove(os.path.join(RACINE, res, f))
    for k, (_, i, c) in looks.items():
        ecrire(f"{res}/ic_look_{k}.xml", f"""<?xml version="1.0" encoding="utf-8"?>
<!-- {A_LA_MAIN} -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="28dp" android:height="28dp" android:viewportWidth="28" android:viewportHeight="28">
    <path android:fillColor="#38{c & 0xFFFFFF:06X}"
        android:pathData="M8,0h12a8,8 0 0 1 8,8v12a8,8 0 0 1 -8,8h-12a8,8 0 0 1 -8,-8v-12a8,8 0 0 1 8,-8Z" />
    <path android:fillColor="#FF{c & 0xFFFFFF:06X}" android:pathData="{trace(i, 5.25, 5.25, 17.5)}" />
</vector>
""")
    kt = [f"// {A_LA_MAIN}", "package com.okhamfriction.bim", "", "/** La pastille d'un sujet, la même que dans l'appli. */",
          "fun lookDrawable(k: String): Int = when (k) {"]
    kt += [f'    "{k}" -> R.drawable.ic_look_{k}' for k in looks if k != "admin"]
    kt += ["    else -> R.drawable.ic_look_admin", "}", ""]
    ecrire("android/app/src/main/kotlin/com/okhamfriction/bim/Icones.kt", "\n".join(kt))

    # Ce que Material ne dessine pas
    g = TTGlyphPen(None)
    story(TransformPen(Cu2QuPen(g, 0.6, reverse_direction=True), (1000 / 24, 0, 0, 1000 / 24, 0, 0)))
    vide = TTGlyphPen(None).glyph()
    fb = FontBuilder(1000, isTTF=True)
    fb.setupGlyphOrder([".notdef", "story"])
    fb.setupCharacterMap({0xE900: "story"})
    fb.setupGlyf({".notdef": vide, "story": g.glyph()})
    fb.setupHorizontalMetrics({".notdef": (1000, 0), "story": (1000, 0)})
    fb.setupHorizontalHeader(ascent=1000, descent=0)
    fb.setupNameTable({"familyName": "BimIcones", "styleName": "Regular"})
    fb.setupOS2(sTypoAscender=1000, sTypoDescender=0, usWinAscent=1000, usWinDescent=0)
    fb.setupPost()
    fb.font["head"].created = fb.font["head"].modified = 0  # le même fichier à chaque passage
    fb.font.recalcTimestamp = False
    os.makedirs(os.path.join(RACINE, "assets"), exist_ok=True)
    fb.save(os.path.join(RACINE, "assets/BimIcones.ttf"))
    print(len(looks), "sujets,", len(regles), "règles,", len(BUREAU), "icônes de bouton")


if __name__ == "__main__":
    sys.exit(main())
