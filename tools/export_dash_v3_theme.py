"""Vector recipes for reviewed Dash themes on the existing DashX V3 runtime."""


from __future__ import annotations
from colorsys import hsv_to_rgb
from hashlib import sha256
from math import cos, radians, sin

from .dash_theme_source import UpstreamTheme


SOURCES = {
    "aurorachord": ("AuroraChordTheme.swift", "a3bb20cbe836425ec50c44d04aac10678f1b67528fd4d2348c2f55c94838ac4a"),
    "puremap": ("PureMapTheme.swift", "4b830e38400e72e9f1883dd67b4ce4cdd94cb81e69bde38e865287a1ae38be02"),
    "chromaflux": ("Community/ChromaFluxTheme.swift", "7f554284b8f72b1ded023d8eec8891b00a22b4637a1e9e6dd1e37ad7aeadb35c"),
    "studio4580012345": ("Community/Studio4580012345Theme.swift", "c3e8f0da8060eb45a8f9d58b03e423e5c95c8b00f7256aa7d01a925cbebfd755"),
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



def dial_segments(cx, cy, radius, start, end, count, signal, inactive, active):
    layers = []
    for index in range(count):
        x1, x2 = (radians(start + (end - start) * offset / count) for offset in (index, index + 0.7))
        layers.append(["line", cx + radius * cos(x1), cy + radius * sin(x1),
                       cx + radius * cos(x2), cy + radius * sin(x2),
                       4, inactive, [signal, (index + 1) / count, active]])
    return layers


def linear(path, start, end, *colors):
    return ["paintLinear", path, *start, *end,
            [[i / (len(colors) - 1), [color] * 3] for i, color in enumerate(colors)]]


def chroma_flux(paths, digits):
    cyan, pink = [78, 237, 255, 1], [247, 74, 229, 1]
    white, muted = [242, 251, 255, 1], [148, 178, 204, 1]
    field = polygon(paths, [(0, 0), (848, 0), (848, 480), (0, 480)])
    background = [linear(field, (0, 420), (848, 120),
                         [5, 33, 53, 1], [8, 13, 34, 1], [44, 12, 54, 1])]
    for x in range(-220, 1100, 57):
        ink = cyan if x < 320 else pink
        background.append(["line", 314 + (x - 314) * 0.13, 219, x, 480, 1, [*ink[:3], 0.16]])
    layers = []
    for index in range(26):
        x = 25 + index * 21.5
        color = [round(c * 255) for c in hsv_to_rgb(0.53 + 0.35 * index / 25, 0.77, 1)]
        path = polygon(paths, [(x + 7, 58), (x + 20, 58), (x + 13, 84), (x, 84)])
        layers.append(["path", path, [*color, 0.28], ["speedRatio", (index + 1) / 26, [*color, 1]]])
    inactive = [61, 81, 112, 0.62]
    layers += dial_segments(312, 236, 226, 155, 205, 18, "regen", inactive, [45, 255, 169, 1])
    layers += dial_segments(312, 236, 226, 25, -25, 18, "drive", inactive, pink)
    layers += dial_segments(312, 236, 244, 153, 207, 16, "speedRatio", [42, 111, 137, 0.5], cyan)
    layers += dial_segments(312, 236, 244, 27, -27, 16, "speedRatio", [88, 44, 117, 0.5], pink)
    layers += [
        value("speedKph", 312, 231, 190, white, 365, "center"),
        ["rect", [158, 342, 305, 38], [5, 30, 48, 0.89]],
        caption("km/h", 178, 361, 17, cyan),
        ["power", 366, 361, 24, white, 0],
        value("duration", 652, 319, 31, white, 160),
        ["tires", [645, 376, 185, 24], cyan],
        ["rect", [0, 415, 848, 65], [6, 11, 24, 0.96]],
        ["line", 20, 416, 827, 416, 1, [56, 130, 164, 0.65]],
        caption("里程", 27, 435, 12, muted), value("distance", 27, 457, 19, white, 113),
        caption("均速", 151, 435, 12, muted), value("averageKph", 151, 457, 19, white, 93),
        caption("极速", 245, 435, 12, muted), value("peakKm", 245, 457, 19, white, 95),
        value("range", 350, 455, 19, white, 100),
        value("batteryPercent", 477, 455, 19, cyan, 70),
        value("voltage", 566, 455, 19, white, 94),
        ["nosBar", [674, 451, 85, 4], 768, 453, 10, pink, muted],
    ]
    return background, layers, [628, 178, 199, 104]


def ferrari_giallo(paths, digits):
    white, gold, red = [248, 247, 232, 1], [255, 204, 69, 1], [255, 59, 45, 1]
    muted, dark = [177, 176, 168, 1], [25, 25, 26, 1]
    cx, cy = 334, 257
    dial = polygon(paths, [(cx + 183 * cos(radians(i * 5)), cy + 183 * sin(radians(i * 5)))
                           for i in range(72)])
    strip = polygon(paths, [(3, 379), (845, 379), (845, 425), (3, 425)])
    background = [
        ["rect", [0, 0, 848, 480], [12, 12, 14, 1]],
        ["circle", cx, cy, 194, [101, 100, 95, 1]],
        ["circle", cx, cy, 189, [23, 24, 26, 1]],
        linear(dial, (192, 102), (465, 416),
               [255, 231, 89, 1], [232, 170, 15, 1], [156, 101, 7, 1]),
        ["circle", cx, cy, 106, [86, 62, 20, 1]],
        ["circle", cx, cy, 99, [34, 30, 22, 1]],
        linear(strip, (0, 379), (0, 425),
               [47, 47, 47, 1], [97, 96, 86, 1], [26, 26, 27, 1]),
    ]
    layers = []
    for index in range(51):
        angle = radians(90 + 225 * index / 50)
        dx, dy = cos(angle), sin(angle)
        major = index % 5 == 0
        inner = 158 if major else 170
        ink = red if index >= 43 else dark
        layers.append(["line", cx + inner*dx, cy + inner*dy, cx + 181*dx, cy + 181*dy,
                       3 if major else 1.2, ink])
        if major:
            layers.append(["text", str(index // 5), cx + 140*dx, cy + 140*dy, 20, ink, "center", 0])
    layers += [
        ["needle", cx, cy, 155, 90, 225, 1000, 7, red],
        ["circle", cx, cy, 13, [130, 111, 57, 1]],
        ["circle", cx, cy, 9, dark],
        ["rect", [353, 205, 181, 67], [133, 131, 119, 1]],
        ["rect", [355, 207, 177, 63], [38, 38, 38, 1]],
        ["speed", [367, 215, 118, 48], white, digits, 63, 89, 1, 7, 8],
        caption("km/h", 492, 251, 12, white),
        ["rect", [414, 283, 120, 43], [65, 65, 63, 1]],
        value("virtualPowerGear", 474, 305, 35, gold, 100, "center"),
        caption("电量", 22, 202, 12, muted), value("batteryPercent", 22, 226, 22, gold, 97),
        caption("里程", 22, 272, 12, muted), value("distance", 22, 295, 20, white, 117),
        ["power", 723, 348, 23, gold, 0],
        value("voltage", 647, 401, 19, white, 84),
        value("duration", 745, 401, 19, white, 86),
        ["tires", [566, 443, 267, 24], white],
        ["nosBar", [27, 446, 119, 5], 156, 449, 11, red, muted],
    ]
    return background, layers, [628, 250, 195, 77]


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
    draw = {
        "aurorachord": aurora, "puremap": pure_map,
        "chromaflux": chroma_flux, "studio4580012345": ferrari_giallo,
    }[theme.id]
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
