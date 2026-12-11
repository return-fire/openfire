"""Title lettering: faceted block letters -> assets/logo.svg (the menu title; tools/render_splash.gd turns it into the
boot splash).

    python godot/tools/make_logo.py                      # OPEN / FIRE
    python godot/tools/make_logo.py WORD WORD --out x.svg  # other lines, from the letters in LETTERS

Each letter is a few flat pieces: bars, chamfered bars and slanted strokes. Every piece is drawn as a bevelled block:
four offset dark copies as the drop shadow (all shadows first, so none covers a face), a facet pair along each edge
coloured by the edge's direction (light from the upper left), and a top face split corner to corner into a lighter
and a darker half.
"""

from __future__ import annotations

import argparse
import math
from pathlib import Path

H = 130.0  # letter height
W = 28.6  # stroke width
GAP = 14.3  # between letters
LINE_GAP = 20.0
CENTER_X = 360.0
TOP_Y = 30.0
BEVEL = 8.06
SHADOW_STEP = (1.56, 2.08)
SHADOW_STEPS = 4
MARGIN = 6.0
SHADOW = "#3a1c36"
TOP_FACE = ("#f4783e", "#e4543a")  # upper-right half, lower-left half

# Facet colours (light triangle, dark triangle) by the edge's outward normal in degrees, screen space (0 = right,
# -90 = up). Other directions come from a two-harmonic fit of this table, which matches every entry within 5 levels.
EDGE_COLOURS = {
    -180.0: ("#f78f47", "#ea864a"),
    -90.0: ("#fca84e", "#ee9d51"),
    -45.0: ("#f16e3f", "#e46843"),
    -25.6: ("#dd5740", "#d25344"),
    -21.5: ("#d45444", "#ca5147"),
    0.0: ("#a94653", "#a34455"),
    45.0: ("#733567", "#733567"),
    90.0: ("#853b60", "#833a61"),
    135.0: ("#d55443", "#cb5147"),
    154.4: ("#f0693d", "#e36342"),
    158.5: ("#f26f3f", "#e56943"),
}


def _rect(x0: float, y0: float, x1: float, y1: float) -> list[tuple[float, float]]:
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


# Pieces per letter, clockwise from the corner where the top face's split starts; x from the letter's left edge,
# y down from its top. Later pieces are drawn over earlier ones where they meet.
STEM = _rect(0, 0, W, H)
R_TOP = [STEM, _rect(W, 0, 72.8, W), _rect(W, 54.6, 72.8, 80.6), [(72.8, 0), (88.4, 0), (104, 15.6), (104, 65), (88.4, 80.6), (72.8, 80.6)]]
E_ARMS = [STEM, _rect(W, 0, 91, W), _rect(W, 50.7, 78, 79.3)]
U_BOTTOM = [(0, 96.2), (104, 96.2), (104, 111.8), (85.8, H), (18.2, H), (0, 111.8)]
LETTERS = {
    "E": E_ARMS + [_rect(W, 101.4, 91, H)],
    "F": E_ARMS,
    "I": [STEM],
    "N": [[(5.2, 0), (36.4, 0), (98.8, H), (67.6, H)], STEM, _rect(75.4, 0, 104, H)],
    "O": [_rect(0, 33.8, W, 96.2), _rect(75.4, 33.8, 104, 96.2), [(18.2, 0), (85.8, 0), (104, 18.2), (104, 33.8), (0, 33.8), (0, 18.2)], U_BOTTOM],
    "P": R_TOP,
    "R": R_TOP + [[(57.2, 80.6), (87.1, 80.6), (106.6, H), (76.7, H)]],
    "T": [_rect(0, 0, 98.8, W), _rect(35.1, W, 63.7, H)],
    "U": [_rect(0, 0, W, 96.2), _rect(75.4, 0, 104, 96.2), U_BOTTOM],
}


def _fit() -> list[list[float]]:
    """Least-squares coefficients per channel for c(a) = k0 + k1 cos a + k2 sin a + k3 cos 2a + k4 sin 2a."""
    basis = lambda a: [1.0, math.cos(a), math.sin(a), math.cos(2 * a), math.sin(2 * a)]
    rows = []
    for angle, pair in EDGE_COLOURS.items():
        rows.append((basis(math.radians(angle)), [_rgb(c) for c in pair]))
    coefs = []
    for which in range(2):
        per_channel = []
        for ch in range(3):
            # Normal equations, solved by Gaussian elimination (5 unknowns).
            m = [[sum(r[0][i] * r[0][j] for r in rows) for j in range(5)] + [sum(r[0][i] * r[1][which][ch] for r in rows)] for i in range(5)]
            for i in range(5):
                p = max(range(i, 5), key=lambda k: abs(m[k][i]))
                m[i], m[p] = m[p], m[i]
                for k in range(5):
                    if k != i:
                        f = m[k][i] / m[i][i]
                        m[k] = [a - f * b for a, b in zip(m[k], m[i])]
            per_channel.append([m[i][5] / m[i][i] for i in range(5)])
        coefs.append(per_channel)
    return coefs


def _rgb(hex_colour: str) -> tuple[int, int, int]:
    return int(hex_colour[1:3], 16), int(hex_colour[3:5], 16), int(hex_colour[5:7], 16)


_FIT = _fit()


def edge_colours(angle: float) -> tuple[str, str]:
    if angle in EDGE_COLOURS:
        return EDGE_COLOURS[angle]
    a = math.radians(angle)
    basis = [1.0, math.cos(a), math.sin(a), math.cos(2 * a), math.sin(2 * a)]
    out = []
    for which in range(2):
        rgb = [max(0, min(255, round(sum(k * b for k, b in zip(_FIT[which][ch], basis))))) for ch in range(3)]
        out.append("#%02x%02x%02x" % tuple(rgb))
    return out[0], out[1]


def _normal(a: tuple[float, float], b: tuple[float, float]) -> tuple[float, float]:
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dy)
    return dy / length, -dx / length


def _inset(poly: list[tuple[float, float]], d: float) -> list[tuple[float, float]]:
    out = []
    for i in range(len(poly)):
        n1, n2 = _normal(poly[i - 1], poly[i]), _normal(poly[i], poly[(i + 1) % len(poly)])
        k = 1 + n1[0] * n2[0] + n1[1] * n2[1]
        out.append((poly[i][0] - d * (n1[0] + n2[0]) / k, poly[i][1] - d * (n1[1] + n2[1]) / k))
    return out


def _polygon(points: list[tuple[float, float]], colour: str) -> str:
    pts = " ".join("%.2f,%.2f" % p for p in points)
    return f'<polygon points="{pts}" fill="{colour}" stroke="{colour}" stroke-width="0.4" stroke-linejoin="round"/>'


def layout(lines: list[str]) -> list[list[tuple[float, float]]]:
    pieces = []
    for li, text in enumerate(lines):
        widths = [max(x for piece in LETTERS[c] for x, _ in piece) for c in text]
        x = CENTER_X - (sum(widths) + GAP * (len(text) - 1)) / 2
        y = TOP_Y + li * (H + LINE_GAP)
        for c, width in zip(text, widths):
            pieces += [[(x + px, y + py) for px, py in piece] for piece in LETTERS[c]]
            x += width + GAP
    return pieces


def svg(lines: list[str]) -> str:
    pieces = layout(lines)
    out = []
    for piece in pieces:
        for k in range(1, SHADOW_STEPS + 1):
            out.append(_polygon([(x + SHADOW_STEP[0] * k, y + SHADOW_STEP[1] * k) for x, y in piece], SHADOW))
    for v in pieces:
        u = _inset(v, BEVEL)
        n = len(v)
        for i in range(n):
            nx, ny = _normal(v[i], v[(i + 1) % n])
            angle = round(math.degrees(math.atan2(ny, nx)), 1)
            light, dark = edge_colours(-180.0 if angle == 180.0 else angle)
            out.append(_polygon([v[i], v[(i + 1) % n], u[(i + 1) % n]], light))
            out.append(_polygon([v[i], u[(i + 1) % n], u[i]], dark))
        out.append(_polygon(u[: n // 2 + 1], TOP_FACE[0]))
        out.append(_polygon(u[n // 2 :] + [u[0]], TOP_FACE[1]))
    xs = [p[0] for piece in pieces for p in piece]
    ys = [p[1] for piece in pieces for p in piece]
    x0, y0 = min(xs) - MARGIN, min(ys) - MARGIN
    x1 = max(xs) + SHADOW_STEP[0] * SHADOW_STEPS + MARGIN
    y1 = max(ys) + SHADOW_STEP[1] * SHADOW_STEPS + MARGIN
    head = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{x0:.1f} {y0:.1f} {x1 - x0:.1f} {y1 - y0:.1f}" width="{round(x1 - x0)}" height="{round(y1 - y0)}">'
    return "\n".join([head] + out + ["</svg>"]) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("lines", nargs="*", default=["OPEN", "FIRE"], help="one word per line")
    parser.add_argument("--out", type=Path, default=Path(__file__).resolve().parent.parent / "assets" / "logo.svg")
    args = parser.parse_args()
    lines = [s.upper() for s in args.lines]
    missing = sorted({c for s in lines for c in s if c not in LETTERS})
    if missing:
        parser.error("no pieces for letter(s) %s; add them to LETTERS" % ", ".join(missing))
    args.out.write_text(svg(lines), encoding="utf-8", newline="\n")
    print("wrote %s (%s)" % (args.out, " / ".join(lines)))


if __name__ == "__main__":
    main()
