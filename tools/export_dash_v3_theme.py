"""Vector recipes for reviewed Dash themes on the existing DashX V3 runtime."""

# Papaya720 artwork algorithm: Copyright (c) 2026 @chang797, GPL-3.0-only.
# Adapted for NinebotDashX on 2026-12-08 from NinebotDash 2de45ec.


from __future__ import annotations
from hashlib import sha256
from math import atan2, cos, pi, radians, sin
import re

from .dash_theme_source import UpstreamTheme


SOURCES = {
    "aurorachord": ("AuroraChordTheme.swift", "a3bb20cbe836425ec50c44d04aac10678f1b67528fd4d2348c2f55c94838ac4a"),
    "puremap": ("PureMapTheme.swift", "4b830e38400e72e9f1883dd67b4ce4cdd94cb81e69bde38e865287a1ae38be02"),
    "chromaflux": ("Community/ChromaFluxTheme.swift", "7f554284b8f72b1ded023d8eec8891b00a22b4637a1e9e6dd1e37ad7aeadb35c"),
    "studio4580012345": ("Community/Studio4580012345Theme.swift", "c3e8f0da8060eb45a8f9d58b03e423e5c95c8b00f7256aa7d01a925cbebfd755"),
    "papaya720": ("Community/Papaya720Theme.swift", "4807977ce46104a4a09bf534da4ab712e61205be4d9faa31d97a85e97d01af3a"),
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


def aurora(paths):
    white = [246, 250, 255, 1]
    muted = [114, 138, 168, 1]
    cyan = [76, 206, 255, 1]
    mint = [56, 234, 168, 1]
    field = polygon(paths, [(0, 0), (848, 0), (848, 480), (0, 480)])
    background = [linear(field, (65, 0), (530, 470),
                         [17, 45, 62, 1], [13, 24, 41, 1], [6, 11, 20, 1])]
    paths.append([["M", 0, 42], ["Q", 200, 26, 424, 42], ["Q", 660, 55, 848, 54],
                  ["L", 848, 252], ["L", 0, 252], ["Z"]])
    background.append(linear(len(paths) - 1, (0, 39), (0, 239),
                             [65, 100, 148, .40], [36, 53, 93, .22], [17, 33, 58, 0]))

    # The reference uses two overlapping veils with shallow, soft rims.
    veils = (
        (277, ((173, 291, 334, 259), (481, 228, 648, 252), (760, 264, 848, 266)),
         139, .20, ([104, 126, 191], [62, 131, 117], [198, 63, 109])),
        (277, ((140, 247, 217, 266), (425, 308, 511, 299), (710, 271, 848, 269)),
         146, .23, ([65, 156, 207], [57, 178, 137], [242, 84, 116])),
    )
    for start, segments, depth, opacity, colors in veils:
        rim = [["M", 0, start], *[["Q", *segment] for segment in segments]]
        paths.append(rim + [["L", 848, segments[-1][-1] + depth], ["L", 0, start + depth], ["Z"]])
        body = len(paths) - 1
        background.append(["paintLinear", body, 0, 249, 0, 249 + depth, [
            [0, [[*color, opacity] for color in colors]],
            [0.52, [[*color, opacity * 0.58] for color in colors]],
            [1, [[*color, 0] for color in colors]],
        ]])
        paths.append(rim)
        background.append(["paintStroke", len(paths) - 1, 1.6,
                           [[*color, opacity * 1.8] for color in colors]])

    trace = [["M", 175, 332], ["Q", 196, 332, 223, 318],
             ["Q", 268, 298, 292, 319], ["Q", 310, 332, 326, 332]]
    trace_colors = ([118, 212, 242], [89, 234, 181], [255, 132, 162])
    paths.append(trace + [["Z"]])
    layers = [
        ["paintLinear", len(paths) - 1, 0, 308, 0, 332, [
            [0, [[*color, .36] for color in trace_colors]],
            [1, [[*color, .04] for color in trace_colors]],
        ]],
    ]
    paths.append(trace)
    rail = [148, 176, 210, .14]
    layers += [
        value("duration", 598, 76, 21, white, 94, "right"),
        value("speedKph", 308, 165, 154, white, 324, "center"),
        ["text", "km/h", 308, 245, 14, [180, 200, 224, 1], "center", 0],
        ["line", 99, 245, 275, 245, 1.6, rail],
        ["line", 341, 245, 517, 245, 1.6, rail],
        ["line", 158, 245, 275, 245, 2.4, [76, 206, 255, .88]],
        ["line", 341, 245, 458, 245, 2.4, [76, 206, 255, .88]],
        ["line", 18, 332, 582, 332, 1.5, [156, 184, 218, .20]],
        ["paintStroke", len(paths) - 1, 2.2, [[*color, .92] for color in trace_colors]],
        ["circle", 175, 332, 2.5, [226, 238, 252, .72]],
    ]
    for x, y, radius, colors in (
        (158, 245, 10, ([76, 206, 255],) * 3),
        (458, 245, 10, ([76, 206, 255],) * 3),
        (326, 332, 11, trace_colors),
    ):
        layers.append(["paintRadial", field, x, y, radius, radius, [
            [0, [[*color, .60] for color in colors]],
            [1, [[*color, 0] for color in colors]],
        ]])
    layers += [
        ["circle", 326, 332, 2.8, [255, 220, 143, .95]],
        value("powerSign", 699, 320, 19, muted, 24, "right"),
        value("powerNumber", 807, 319, 38, white, 105, "right"),
        value("powerUnit", 830, 326, 17, [180, 200, 224, 1], 23, "right"),
        value("loadLabel", 830, 377, 12, muted, 110, "right"),
        caption("里程", 18, 413, 12, muted), value("distance", 50, 410, 21, white, 97),
        caption("续航", 301, 413, 12, muted), value("range", 406, 410, 21, white, 79, "right"),
        caption("电量", 442, 413, 12, muted), value("batteryPercent", 473, 410, 21, mint, 93),
        caption("电压", 739, 413, 12, muted), value("voltage", 831, 410, 21, cyan, 66, "right"),
        ["batteryBar", [441, 452.4, 390, 3.2], mint, [140, 168, 204, .16]],
        ["tires", [16, 443, 392, 20], muted],
        ["nosBar", [670, 470, 118, 3], 796, 471, 10, mint, muted],
    ]
    return background, layers, [608, 345, 223, 56]


def pure_map(paths, digits):
    ink = [20, 36, 59, 1]
    green = [15, 133, 94, 1]
    blue = [28, 112, 223, 1]
    background = [["rect", [0, 0, 848, 480], [228, 230, 218, 1]]]
    park = polygon(paths, [(327, 97), (398, 49), (510, 140), (442, 206)])
    river = polygon(paths, [(545.24, 0), (573.35, 0), (848, 184), (848, 221)])
    background.extend([["path", park, [178, 217, 174, 1]], ["path", river, [148, 202, 235, 1]]])
    for x in range(252, 852, 91):
        background.append(["line", x - 184.44, 0, x + 260, 480, 12, [250, 249, 243, 1]])
    for y in range(96, 541, 72):
        background.append(["line", 252, y, 827, y - 218, 12, [250, 249, 243, 1]])
    # FullMap renders this feather before the firmware keepouts, over the active map.
    fade = polygon(paths, [(0, 0), (350, 0), (350, 480), (0, 480)])
    tint = [
        [0, [[250, 251, 253, 0.94]] * 3],
        [0.55, [[250, 251, 253, 0.84]] * 3],
        [0.80, [[250, 251, 253, 0.42]] * 3],
        [1, [[250, 251, 253, 0]] * 3],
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


def ramp(stops, fraction):
    for (left, first), (right, second) in zip(stops, stops[1:]):
        if fraction <= right:
            blend = (fraction - left) / (right - left)
            return [round(a + (b - a) * blend) for a, b in zip(first, second)] + [1]
    return [*stops[-1][1], 1]


def progress_tip(x, y, dx, dy, width, start, end, highlight, underlying):
    return [
        ["line", x, y, x+dx, y+dy, width, [0, 0, 0, 0], ["speedRatio", start, highlight]],
        ["line", x, y, x+dx, y+dy, width, [0, 0, 0, 0], ["speedRatio", end, underlying]],
    ]


def chroma_flux(paths, digits):
    cyan, pink = [78, 237, 255, 1], [247, 74, 229, 1]
    white, muted = [242, 251, 255, 1], [148, 178, 204, 1]
    field = polygon(paths, [(0, 0), (848, 0), (848, 480), (0, 480)])
    background = [
        linear(field, (424, 0), (424, 420),
               [17, 77, 111, 1], [105, 39, 111, 1], [16, 52, 83, 1]),
        ["paintRadial", field, 317, 230, 438, 200, [
            [0, [[233, 47, 146, .4], [54, 216, 203, .34], [255, 64, 109, .65]]],
            [1, [[140, 20, 80, 0]] * 3],
        ]],
    ]
    for x in range(-220, 1100, 69):
        ink = cyan if x < 320 else pink
        background.append(["line", 314 + (x - 314) * 0.13, 219, x, 421, 1, [*ink[:3], 0.40]])
    for y in (256, 269, 291, 322, 365, 412):
        background.append(["line", 0, y, 848, y, .9, [*cyan[:3], .31]])
    layers = []
    for index in range(17):
        angle = radians(index * 137.508)
        start = 116 + (index * 19 % 111)
        end = start + 48 + index * 13 % 98
        x1, y1 = 312 + cos(angle)*start, 235 + sin(angle)*start*.65
        x2, y2 = 312 + cos(angle)*end, 235 + sin(angle)*end*.65
        bright = (cyan, pink, [221, 235, 255, 1])[index % 3]
        layers.append(["line", x1, y1, x2, y2, 1.5 + index % 3,
                       [*bright[:3], .07], ["speedRatio", .12 + index % 11 * .057, [*bright[:3], .68]]])
    # Dash authors its 26 blade segments in a 480 × 272 coordinate space.
    blade_scale = 848 / 480
    blade_left = 25
    blade_width = 562
    blade_bottom = 82
    pitch = blade_width / 26
    slant = min(3.28 * blade_scale, pitch * .45)
    tips = []
    for index in range(26):
        x = blade_left + index * pitch
        height = (6 + (16.5 - 6) * index / 25) * blade_scale
        color = ramp(((0, (59, 224, 225)), (.31, (115, 222, 115)), (.51, (255, 174, 96)),
                      (.74, (255, 88, 101)), (1, (235, 53, 109))), index / 25)
        path = polygon(paths, [(x+slant, blade_bottom-height), (x+pitch, blade_bottom-height),
                               (x+pitch-slant, blade_bottom), (x, blade_bottom)])
        layers.append(["path", path, [*color[:3], .36], ["speedRatio", max(0, (index+1)/26-.008), color]])
        if index % 2 == 0:
            tip_x = x + pitch * .5
            tips += progress_tip(tip_x, blade_bottom-height, 0, height, 2.6*blade_scale,
                                 (index+.5)/26, min(1, (index+2.5)/26), white, color)
    layers.append(["line", blade_left, blade_bottom+3, blade_left+blade_width, blade_bottom+3, 1.8, [83, 203, 235, .51]])
    layers += tips
    for start, sweep, signal in ((148, 64, "regen"), (32, -64, "drive")):
        for index in range(16):
            a = radians(start + sweep * index / 16)
            b = radians(start + sweep * (index + .74) / 16)
            segment = polygon(paths, [(312 + radius*cos(angle), 236 + radius*sin(angle)*1.20)
                                      for radius,angle in ((221,a),(231,a),(231,b),(221,b))])
            active = [72, 249, 178, 1] if signal == "regen" else pink
            layers.append(["path", segment, [177, 168, 228, .4], [signal, (index + 1) / 16, active]])
    layers += dial_segments(312, 236, 244, 153, 207, 16, "speedRatio", [42, 111, 137, 0.5], cyan)
    layers += dial_segments(312, 236, 244, 27, -27, 16, "speedRatio", [88, 44, 117, 0.5], pink)
    layers += [
        value("speedKph", 312, 231, 190, white, 365, "center"),
        ["rect", [158, 342, 305, 38], [5, 30, 48, 0.89]],
        caption("km/h", 178, 361, 17, cyan),
        ["power", 366, 361, 24, white, 0],
        value("duration", 652, 319, 31, white, 160),
        ["tires", [647, 355, 171, 50], cyan],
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


def clipped_box(paths, x, y, w, h, r):
    paths.append([["M", x+r, y], ["L", x+w-r, y], ["Q", x+w, y, x+w, y+r],
                  ["L", x+w, y+h-r], ["Q", x+w, y+h, x+w-r, y+h],
                  ["L", x+r, y+h], ["Q", x, y+h, x, y+h-r],
                  ["L", x, y+r], ["Q", x, y, x+r, y], ["Z"]])
    return len(paths) - 1


def giallo_speed_glyphs(paths, source):
    glyphs = {}
    routine = source.split("private func drawStudio4580012345ThemeDigits(", 1)[1]
    blocks = re.findall(r'if character == "(\d)" \{(.*?)(?=        \} else)', routine, re.S)
    for digit, block in blocks:
        contours = []
        previous = None
        for operation, x, y in re.findall(r"glyph\.(moveTo|lineTo)\(([\d.]+), ([\d.]+)\)", block):
            point = (9+82*float(x), 9+82*float(y))
            if operation == "lineTo" and previous is not None:
                direction = atan2(point[1]-previous[1], point[0]-previous[0])
                angles = [direction-pi/2+pi*i/4 for i in range(5)]
                cap = [(point[0]+7*cos(angle), point[1]+7*sin(angle)) for angle in angles]
                cap += [(previous[0]+7*cos(angle+pi), previous[1]+7*sin(angle+pi)) for angle in angles]
                contours.extend([["M", *cap[0]], *[["L", *position] for position in cap[1:]], ["Z"]])
            previous = point
        if not contours:
            raise ValueError(f"empty Giallo speed glyph {digit}")
        glyphs[digit] = len(paths)
        paths.append(contours)
    if set(glyphs) != set("0123456789"):
        raise ValueError("expected ten reviewed Giallo speed glyphs")
    return [glyphs[digit] for digit in "0123456789"]


def ferrari_giallo(paths, source):
    white, gold = [249, 248, 238, 1], [245, 198, 57, 1]
    muted = [166, 180, 169, 1]
    cx, cy = 334, 261
    scale = 1.76
    digits = giallo_speed_glyphs(paths, source)

    def point(x, y):
        return round(cx + (x - 189) * scale, 3), round(cy + (y - 148.5) * scale, 3)

    def dial_point(radius, angle):
        rad = radians(angle)
        return point(189 + radius * cos(rad), 148.5 + radius * sin(rad))

    def dial_ring(radius):
        return polygon(paths, [dial_point(radius, angle) for angle in range(0, 360, 3)])

    def authored_gradient(path, start, end, stops):
        return ["paintLinear", path, *point(*start), *point(*end),
                [[position, [ink] * 3] for position, ink in stops]]

    def radial(path, radius, stops):
        r = round(radius * scale, 3)
        return ["paintRadial", path, cx, cy, r, r, [[position, [ink] * 3] for position, ink in stops]]

    def tone(r, g, b, alpha=1):
        return [r, g, b, alpha]

    def tick_lines(count, start, step, low, high, ink, width):
        commands = []
        for index in range(count):
            angle = start + index * step
            commands.extend([["M", *dial_point(low, angle)], ["L", *dial_point(high, angle)]])
        paths.append(commands)
        return ["stroke", len(paths) - 1, ink, round(width * scale, 3)]

    def annular_strip(radius, width, angle_pairs, ink):
        commands = []
        for start, end in angle_pairs:
            steps = max(2, round((end - start) / 2))
            angles = [start + (end - start) * step / steps for step in range(steps + 1)]
            points = [dial_point(radius + width / 2, angle) for angle in angles]
            points += [dial_point(radius - width / 2, angle) for angle in reversed(angles)]
            commands.extend([["M", *points[0]], *[["L", *p] for p in points[1:]], ["Z"]])
        paths.append(commands)
        return ["path", len(paths) - 1, ink]

    def glass(x, y, width, height, radius, inside_radius, face_stops, glint_inset):
        px, py = point(x, y)
        outer = clipped_box(paths, px, py, width * scale, height * scale, radius * scale)
        ix, iy = point(x + 1, y + 1)
        inside = clipped_box(paths, ix, iy, (width - 2) * scale, (height - 2) * scale, inside_radius * scale)
        # Reverse the inset winding by mirroring this symmetric rounded box. The
        # border only covers the bezel, so the transparent face can show the dial.
        middle = px + width * scale / 2
        paths[outer].extend([
            [command[0], *(round(2 * middle - v, 3) if i % 2 == 0 else v for i, v in enumerate(command[1:]))]
            for command in paths[inside]
        ])
        return [
            authored_gradient(outer, (x, y), (x + width, y + height), [
                (0, tone(247, 239, 220)), (.18, tone(170, 162, 141)),
                (.74, tone(81, 76, 67)), (1, tone(212, 203, 187)),
            ]),
            authored_gradient(inside, (x + 1, y + 1), (x + width - 1, y + height - 1), face_stops),
            ["line", *point(x + glint_inset, y + 1.4), *point(x + width - glint_inset, y + 1.4),
             .6 * scale, tone(252, 244, 215, .341)],
        ]

    outer = dial_ring(113.49)
    metal = dial_ring(111.674)
    face = dial_ring(106.454)
    hub = dial_ring(55.043)
    cap = dial_ring(13.165)
    strip = clipped_box(paths, 0, 145, 848, 28, 0)
    plate = clipped_box(paths, 0, 174, 848, 248, 0)
    background = [
        ["rect", [0, 0, 848, 480], [17, 16, 19, 1]],
        linear(plate, (0, 174), (848, 422), [45, 43, 45, 1], [92, 89, 79, 1]),
        linear(strip, (0, 145), (0, 173), [119, 115, 106, 1], [40, 39, 39, 1], [119, 115, 106, 1]),
        ["rect", [0, 422, 848, 58], [45, 43, 45, 1]],
    ]
    weave = []
    for x in range(-50, 849, 9):
        for y in range(426, 476, 9):
            shift = x + (y-422) * .8
            weave += [["M", shift, y], ["L", shift+4, y+4]]
    paths.append(weave)
    background += [
        ["stroke", len(paths)-1, [80, 77, 70, 1], 3],
        ["line", 0, 422, 848, 422, 1.5, [186, 184, 176, .55]],
        authored_gradient(outer, (189, 35.01), (189, 261.99), [
            (0, tone(171, 168, 158)), (.1, tone(57, 54, 58)), (.47, tone(20, 20, 22)),
            (.83, tone(63, 61, 58)), (1, tone(223, 220, 206)),
        ]),
        radial(metal, 111.674, [
            (0, tone(51, 50, 54)), (.83, tone(28, 27, 32)), (.96, tone(23, 22, 27)), (1, tone(111, 106, 101)),
        ]),
        tick_lines(94, 45, 2.968, 107.135, 109.518, tone(204, 197, 175), 1.021),
        tick_lines(13, 45, 23, 106.454, 112.809, tone(255, 252, 221), 1.589),
        authored_gradient(face, (189, 42.046), (189, 254.954), [
            (0, tone(249, 212, 45)), (.18, tone(243, 193, 5)), (.34, tone(205, 141, 3)),
            (.55, tone(192, 139, 4)), (.73, tone(205, 141, 3)), (.86, tone(243, 193, 5)),
            (1, tone(249, 212, 45)),
        ]),
        radial(face, 106.227, [
            (0, tone(66, 43, 12, 0)), (.5, tone(113, 64, 5, .271)),
            (.85, tone(249, 206, 39, 0)), (1, tone(255, 223, 58, .188)),
        ]),
        ["stroke", dial_ring(105.432), tone(249, 212, 45), .908 * scale],
        annular_strip(96.013, 1.021, [(90, 316)], tone(205, 141, 3)),
        tick_lines(51, 90, 4.5, 98.055, 103.162, tone(205, 141, 3), 1.021),
        tick_lines(11, 90, 22.5, 95.786, 104.978, tone(165, 115, 24), 1.362),
    ]
    for start, count, trim, ink in (
        (112.5, 20, tone(97, 87, 74), tone(255, 249, 237)),
        (225, 8, tone(136, 59, 8), tone(255, 134, 30)),
        (270, 8, tone(160, 34, 11), tone(242, 27, 20)),
    ):
        background.append(annular_strip(100.325, 5.334, [(start, start + count * 5.625)], trim))
        cells = [(start + index * 5.625 + .34, start + index * 5.625 + 5.285) for index in range(count)]
        background.append(annular_strip(100.325, 3.405, cells, ink))
    background += [
        radial(hub, 55.043, [
            (0, tone(52, 40, 23)), (.68, tone(48, 37, 27)), (.96, tone(36, 31, 27)),
            (.983, tone(23, 32, 32)), (1, tone(246, 212, 99)),
        ]),
        tick_lines(109, 0, 3.303, 51.865, 52.886, tone(202, 184, 156), .908),
        ["line", *point(86.859, 148.5), *point(241.773, 148.5), .567 * scale, tone(248, 220, 155, .149)],
        ["line", *point(189, 44.089), *point(189, 200.705), .567 * scale, tone(248, 220, 155, .149)],
    ]
    marks = re.findall(r"let (numeral\d+) = DashPath\(\)(.*?)(?=    let numeral|    canvas.drawText\(text: dialUnitText)", source, re.S)
    if len(marks) != 11:
        raise ValueError("expected eleven reviewed Giallo numeral outlines")
    for _, block in marks:
        points = re.findall(r"numeral\d+\.(moveTo|lineTo)\(([\d.]+), ([\d.]+)\)", block)
        inks = [list(map(float, rgba.split(", "))) for rgba in re.findall(r"strokePath.*?color: rgba\(([\d., ]+)\)", block)]
        if not points or len(inks) != 3:
            raise ValueError("unexpected Giallo numeral outline")
        for i, (offset, width) in enumerate(((1.119, 5.016), (-.617, 4.245), (0, 2.778))):
            paths.append([["M" if op == "moveTo" else "L",
                           cx+(float(x)-189)*scale, cy+(float(y)-148.5+offset)*scale] for op,x,y in points])
            background.append(["stroke", len(paths)-1, [*inks[i][:3], 1], width*scale])
    layers = [
        ["needle", cx, cy, 104.524 * scale, 90, 225, 1000, 5.435 * scale, tone(242, 12, 4)],
        radial(cap, 13.165, [
            (0, tone(99, 84, 64)), (.63, tone(41, 35, 27)), (.9, tone(56, 44, 30)), (1, tone(191, 154, 76)),
        ]),
        *glass(185, 114, 117, 44, 5.6, 4.8, [
            (0, tone(146, 145, 138, .953)), (.25, tone(98, 99, 97, .929)),
            (.58, tone(60, 62, 60, .929)), (1, tone(135, 131, 112, .922)),
        ], 5.6),
        ["speed", [340, 214, 142, 55], white, digits, 114, 100, 1.27, 7, 8],
        ["text", "km/h", *point(297.5, 144.2), 9.6 * scale, white, "right", 0],
        *glass(233, 160, 69, 27, 3.78, 2.98, [
            (0, tone(165, 164, 154, .937)), (.25, tone(131, 131, 123, .949)),
            (.58, tone(112, 110, 103, .949)), (1, tone(130, 124, 102, .89)),
        ], 3.78),
        value("virtualPowerGear", *point(267.5, 174.04), 18.63 * scale, white, 105, "center"),
        ["power", 350, 310, 15, white, 0],
    ]
    for label, key, x, y, width in (("BATTERY","batteryPercent",16,163,126), ("TRIP","distance",16,314,126),
                                    ("VOLTAGE","voltage",554,292,129), ("RIDE TIME","duration",704,292,126)):
        layers += [
            ["line", x, y, x+width, y, 1.3, [48, 64, 57, 1]],
            ["line", x, y, x+20, y, 2.4, gold],
            caption(label, x, y+20, 15, muted),
            value(key, x, y+53, 27, white, width),
        ]
    layers += [
        caption("TIRES", 546, 460, 11, gold),
        ["tires", [614, 448, 218, 25], white],
        ["nosArc", cx, cy, 207, 90, 315, 80, 450],
    ]
    return background, layers, [623, 189, 197, 72]


def papaya_720(paths):
    white = [248, 249, 252, 1]
    soft = [202, 201, 214, 1]
    muted = [163, 163, 183, 1]
    bg = [12, 13, 20, 1]
    outline = [91, 89, 106, 1]
    orange = [255, 148, 36, 1]
    papaya = [248, 104, 35, 1]
    red = [251, 59, 66, 1]
    green = [147, 235, 112, 1]
    cx, cy = 427, 264
    radius = 187
    scale = radius / 100
    start, span = 106, 263

    def path(commands):
        paths.append(commands)
        return len(paths) - 1

    def dial_point(r, degrees):
        theta = radians(degrees)
        return round(cx + r * scale * cos(theta), 3), round(cy + r * scale * sin(theta), 3)

    def dial_arc(r, first, last, ink, width):
        segments = max(2, round((last - first) / 2))
        points = [dial_point(r, first + (last - first) * i / segments) for i in range(segments + 1)]
        return ["stroke", path([["M", *points[0]], *[["L", *point] for point in points[1:]]]), ink, width * scale]

    field = clipped_box(paths, 0, 0, 848, 480, 0)
    disc = polygon(paths, [dial_point(100, angle) for angle in range(0, 360, 4)])
    background = [linear(field, (424, 48), (424, 480), [35, 33, 49, 1], [28, 27, 39, 1], bg)]
    layers = [
        ["paintRadial", disc, cx, cy, radius, radius, [
            [0, [[14, 15, 22, 1]] * 3],
            [.70, [[26, 26, 37, 1]] * 3],
            [.91, [[35, 33, 47, 1]] * 3],
            [1, [[28, 27, 39, 0]] * 3],
        ]],
        dial_arc(95, start, start + span, [8, 8, 14, 1], 9.2),
        dial_arc(97.7, start, start + span, [179, 176, 190, 1], 1.2),
        dial_arc(93.5, start, start + span, [78, 75, 92, 1], 4.8),
        dial_arc(95, 140, 260, [187, 185, 201, 1], 1.4),
        dial_arc(91, start, start + span * .6, soft, 1.3),
        dial_arc(92.2, start + span * .6, start + span * .8, orange, 2),
        dial_arc(92.8, start + span * .8, start + span, red, 4),
    ]
    minor, major, numbers = [], [], []
    for tick in range(51):
        angle = start + span * tick / 50
        minor.extend([["M", *dial_point(60, angle)], ["L", *dial_point(64, angle)]])
        if tick % 5 == 0:
            digit = tick // 5
            major.extend([["M", *dial_point(86, angle)], ["L", *dial_point(100, angle)]])
            numbers.append(["text", str(digit), *dial_point(75, angle), 13.2 * scale, red if digit >= 8 else white, "center", 0])
    major_path = path(major)
    layers += [
        ["stroke", path(minor), [88, 87, 105, 1], .8 * scale],
        ["stroke", major_path, bg, 4.1 * scale],
        ["stroke", major_path, white, 1.65 * scale],
        *numbers,
        ["stroke", path([["M", 378.38, 436.04], ["L", 387.73, 413.6],
                         ["Q", 389.6, 409.86, 395.21, 409.86], ["L", 443.83, 409.86],
                         ["Q", 449.44, 409.86, 451.31, 415.47], ["L", 456.92, 434.17]]), outline, 2.4],
        ["needle", cx, cy, 99 * scale, start, span, 1000, 5, papaya],
        ["power", cx, round(cy - 35 * scale, 3), 10 * scale, soft, 0],
        value("speedKph", cx, cy, 100, white, 213, "center"),
        ["text", "km/h", cx, round(cy + 31 * scale, 3), 23.0, soft, "center", 0],
        value("virtualPowerGear", 519, 363, 30 * scale, orange, 92, "center"),
    ]
    layers += [
        value("vehicleGear", 419, 366, 23.5, white, 52, "center"),
        ["stroke", path([["M", 13, 158], ["L", 192, 158], ["Q", 205, 158, 211, 163],
                         ["L", 228, 172]]), papaya, 2.7],
        caption("TRIP", 14, 184, 18, muted),
        value("distance", 13, 224, 43, white, 126),
        ["text", "km", 214, 229, 21, soft, "right", 0],
        ["line", 12, 252, 214, 252, 1.25, outline],
        caption("AVG SPEED", 14, 278, 18, muted),
        value("averageKph", 13, 315, 41, white, 126),
        ["text", "km/h", 214, 318, 21, soft, "right", 0],
        ["line", 12, 340, 214, 340, 1.25, outline],
        value("duration", 14, 367, 23, soft, 160),
        ["text", "720", 806, 285, 25, white, "right", .16],
        ["text", "S", 829, 285, 25, red, "right", .16],
        ["stroke", path([["M", 624, 312], ["L", 647, 302], ["Q", 657, 297, 671, 297],
                         ["L", 830, 297]]), papaya, 2.45],
        ["tires", [624, 303, 209, 156], soft],
        ["stroke", clipped_box(paths, 628, 453, 26, 13, 3), muted, 1.6],
        ["line", 657, 457, 657, 463, 1.7, muted],
        ["batteryBar", [632, 456, 19, 7], green, [43, 49, 55, 1]],
        value("batteryPercent", 665, 460, 20.5, soft, 85),
        value("voltage", 830, 460, 21, white, 83, "right"),
        ["nosArc", cx, cy, radius + 11, start, start + span, 519, 444],
    ]
    # Keep the route cue above the static trip wing when navigation is active.
    return background, layers, [6, 52, 224, 96]


def export_v3_theme(theme: UpstreamTheme, revision: str, modified: str) -> dict | None:
    approved = SOURCES.get(theme.id)
    if approved is None:
        return None
    filename, digest = approved
    path = f"Sources/NinebotDashCore/Themes/{filename}"
    if theme.relative_path != path or sha256(theme.source.encode("utf-8")).hexdigest() != digest:
        raise ValueError(f"upstream {theme.id} drawing changed and needs export adaptation")
    paths = []
    draw = {
        "aurorachord": aurora, "puremap": pure_map,
        "chromaflux": chroma_flux, "studio4580012345": ferrari_giallo,
        "papaya720": papaya_720,
    }[theme.id]
    if theme.id in {"aurorachord", "papaya720"}:
        background, layers, navigation_frame = draw(paths)
    elif theme.id == "studio4580012345":
        background, layers, navigation_frame = draw(paths, theme.source)
    else:
        background, layers, navigation_frame = draw(paths, speed_glyphs(paths))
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
