"""Vector recipes for reviewed Dash themes on the existing DashX V3 runtime."""


from __future__ import annotations
from hashlib import sha256

from .dash_theme_source import UpstreamTheme


SOURCES = {
    "aurorachord": ("AuroraChordTheme.swift", "a3bb20cbe836425ec50c44d04aac10678f1b67528fd4d2348c2f55c94838ac4a"),
    "puremap": ("PureMapTheme.swift", "4b830e38400e72e9f1883dd67b4ce4cdd94cb81e69bde38e865287a1ae38be02"),
}


def polygon(paths, points):
    paths.append([["M", *points[0]], *[["L", *point] for point in points[1:]], ["Z"]])
    return len(paths) - 1


def speed_glyphs(paths):
    rectangles = (
        (8, 0, 44, 10), (52, 7, 11, 34), (52, 48, 11, 34), (8, 79, 44, 10),
        (0, 48, 11, 34), (0, 7, 11, 34), (8, 39, 44, 10),
    )
    digits = []
    for segments in ("012345", "12", "01643", "01623", "5612", "05623", "056423", "012", "0123456", "015623"):
        glyph = []
        for segment in segments:
            x, y, w, h = rectangles[int(segment)]
            glyph.extend([["M", x, y], ["L", x+w, y], ["L", x+w, y+h], ["L", x, y+h], ["Z"]])
        paths.append(glyph)
        digits.append(len(paths) - 1)
    return digits


def value(key, x, y, size, color, width, align="left"):
    return ["value", key, x, y, size, color, align, 0, width, 0.65, 0]


def caption(label, x, y, size, color):
    return ["text", label, x, y, size, color, "left", 0]


def aurora(paths, digits):
    white = [232, 251, 255, 1]
    muted = [140, 184, 211, 1]
    mint = [71, 230, 194, 1]
    background = [["rect", [0, 48, 848, 432], [6, 13, 27, 1]]]
    # Each veil has a soft body and a brighter edge, using the same state
    # palette for both so the layers change color together.
    veils = (
        (170, 212, 104, 184, 58, 0.45, ([75, 91, 239], [35, 184, 127], [231, 68, 143])),
        (223, 111, 244, 163, 74, 0.52, ([34, 180, 230], [69, 220, 154], [249, 101, 82])),
        (281, 311, 167, 245, 91, 0.60, ([90, 129, 255], [44, 200, 169], [255, 58, 105])),
    )
    for start, first, second, end, thickness, opacity, colors in veils:
        paths.append([
            ["M", 0, start], ["Q", 180, first, 400, (first + second) / 2],
            ["Q", 620, second, 848, end],
            ["L", 848, end + thickness], ["Q", 620, second + thickness, 400, (first + second) / 2 + thickness],
            ["Q", 180, first + thickness, 0, start + thickness], ["Z"],
        ])
        body = len(paths) - 1
        background.append(["paintLinear", body, 0, min(start, first, second, end), 848, end + thickness, [
            [0, [[*color, opacity] for color in colors]],
            [0.58, [[*color, opacity * 0.65] for color in colors]],
            [1, [[*color, 0.05] for color in colors]],
        ]])
        paths.append([
            ["M", 0, start], ["Q", 180, first, 400, (first + second) / 2],
            ["Q", 620, second, 848, end],
        ])
        background.append(["paintStroke", len(paths) - 1, 2,
                           [[*color, opacity * 0.85] for color in colors]])
    layers = [
        value("duration", 32, 91, 22, white, 120),
        ["speed", [56, 119, 270, 132], white, digits, 63, 89, 1, 7, 8],
        caption("km/h", 151, 274, 17, muted),
        ["line", 47, 300, 542, 300, 1, muted],
        ["power", 493, 326, 33, white, 0],
        caption("单程", 36, 363, 14, muted), value("distance", 86, 365, 24, white, 127),
        caption("续航", 237, 363, 14, muted), value("range", 283, 365, 23, white, 130),
        value("batteryPercent", 443, 365, 23, mint, 93),
        ["batteryBar", [443, 380, 141, 4], mint, [51, 74, 95, 1]],
        ["tires", [32, 407, 308, 20], muted],
        ["nosBar", [368, 408, 177, 5], 563, 411, 12, mint, muted],
    ]
    return background, layers, [610, 274, 210, 179]


def pure_map(paths, digits):
    ink = [20, 36, 59, 1]
    green = [15, 133, 94, 1]
    blue = [28, 112, 223, 1]
    background = [["rect", [0, 48, 848, 432], [228, 230, 218, 1]]]
    park = polygon(paths, [(327, 97), (398, 49), (510, 140), (442, 206)])
    river = polygon(paths, [(611, 48), (645, 48), (848, 184), (848, 221)])
    background.extend([["path", park, [178, 217, 174, 1]], ["path", river, [148, 202, 235, 1]]])
    for x in range(252, 852, 91):
        background.append(["line", x-140, 48, x+260, 480, 12, [250, 249, 243, 1]])
    for y in range(96, 541, 72):
        background.append(["line", 252, y, 827, y-218, 12, [250, 249, 243, 1]])
    # Keep dark telemetry readable while letting the road network extend behind it.
    fade = polygon(paths, [(-8, 42), (350, 42), (350, 488), (-8, 488)])
    tint = [
        [0, [[250, 250, 245, 0.79]] * 3],
        [0.53, [[250, 250, 245, 0.53]] * 3],
        [1, [[250, 250, 245, 0]] * 3],
    ]
    layers = [
        ["paintLinear", fade, 0, 0, 350, 0, tint],
        value("duration", 18, 71, 20, ink, 112),
        ["speed", [18, 87, 216, 118], ink, digits, 63, 89, 1, 7, 8],
        ["text", "km/h", 269, 177, 14, ink, "right", 0],
        ["line", 18, 210, 269, 210, 1.5, [135, 150, 164, 0.55]],
        caption("街景巡航", 18, 288, 12, ink),
        value("loadLabel", 18, 347, 14, ink, 105),
        ["power", 232, 345, 28, ink, 0],
        ["line", 18, 372, 269, 372, 1.5, [135, 150, 164, 0.55]],
        ["tires", [18, 395, 251, 22], ink],
        value("distance", 18, 438, 19, ink, 113),
        caption("极速", 191, 438, 12, ink), value("peak", 230, 438, 17, ink, 76),
        value("batteryPercent", 18, 461, 15, green, 83),
        value("range", 93, 461, 15, ink, 132),
        ["nosBar", [184, 460, 56, 4], 246, 461, 9, blue, ink],
    ]
    return background, layers, [285, 64, 316, 374]


def export_v3_theme(theme: UpstreamTheme, revision: str, modified: str) -> dict | None:
    approved = SOURCES.get(theme.id)
    if approved is None:
        return None
    filename, digest = approved
    path = f"Sources/NinebotDashCore/Themes/{filename}"
    if theme.relative_path != path or sha256(theme.source.encode("utf-8")).hexdigest() != digest:
        raise ValueError(f"upstream {theme.id} drawing changed and needs export adaptation")
    paths = []
    digits = speed_glyphs(paths)
    draw = aurora if theme.id == "aurorachord" else pure_map
    background, layers, navigation_frame = draw(paths, digits)
    return {
        "schema": 3, "id": theme.id, "title": theme.name, "subtitle": theme.short_tag or theme.subtitle[:100],
        "paths": paths, "background": background, "layers": layers, "navigation": True,
        "navigationFrame": navigation_frame,
        "attribution": {
            "author": theme.author, "authorUrl": theme.author_url,
            "sourceUrl": f"https://github.com/zyfzsi/NinebotDash/blob/{revision}/{path}",
            "modified": modified,
        },
    }
