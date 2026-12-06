"""Compile the Dash GearShift cockpit using real gear and shift telemetry."""
from math import cos, sin, tau

from .export_asuka_theme import REVISION
from .export_dash_v3_theme import caption, dial_segments, linear, polygon, value

GEAR_COLORS = (
    (0, "A", (87, 172, 234)),
    (1, "E", (90, 231, 173)),
    (2, "D", (84, 185, 255)),
    (3, "S", (253, 74, 41)),
    (5, "X1", (246, 150, 47)),
    (6, "X2", (202, 121, 255)),
)


def build(modified):
    white, dim = [255, 248, 239, 1], [173, 155, 150, .38]
    ember, gold, mint = [255, 83, 52, 1], [255, 184, 86, 1], [78, 237, 179, 1]
    paths = []
    field = polygon(paths, [(0, 0), (848, 0), (848, 480), (0, 480)])
    background = [
        linear(field, (44, 75), (825, 443), [20, 17, 23, 1], [13, 10, 16, 1], [39, 24, 19, 1]),
        ["paintRadial", field, 305, 161, 483, 349, [
            [0, [[159, 55, 28, .62], [32, 115, 98, .58], [230, 74, 31, .74]]],
            [1, [[45, 23, 20, 0]] * 3],
        ]],
    ]
    layers = []
    for radius, opacity in ((186, .023), (150, .034), (114, .047)):
        tint = polygon(paths, [(305 + radius*cos(tau*i/48), 166 + radius*sin(tau*i/48)*.58)
                               for i in range(48)])
        for gear, _, rgb in GEAR_COLORS:
            layers.append(["path", tint, [*rgb, 0], ["gearMatch", gear / 15, [*rgb, opacity]]])
    for radius, opacity in ((181, .04), (143, .045), (105, .052), (72, .048)):
        shape = polygon(paths, [(305 + radius*cos(tau*i/48), 161 + radius*sin(tau*i/48)*.75)
                                for i in range(48)])
        layers.append(["path", shape, [*ember[:3], 0], ["gearFlash", 0, [*gold[:3], opacity]]])
    layers.append(["line", 193.6, 72, 422.4, 72, 1.4, [164, 186, 212, .12]])
    for index, (gear, label, rgb) in enumerate(GEAR_COLORS):
        x = 208 + index * 40
        layers.append(["text", label, x, 63, 12, dim, "center", 0])
        layers.append(["line", x-13.6, 72, x+13.6, 72, 2.8, [*rgb, 0], ["gearMatch", gear / 15, [*rgb, 1]]])
    layers += dial_segments(306, 163, 161, 160, 202, 14, "regen", [118, 55, 46, .42], [106, 231, 159, .57])
    layers += dial_segments(306, 163, 155, 160, 202, 14, "regen", [240, 96, 70, .86], mint)
    layers += dial_segments(306, 163, 161, 21, -21, 14, "drive", [122, 79, 25, .52], [244, 133, 68, .56])
    layers += dial_segments(306, 163, 155, 21, -21, 14, "drive", [228, 133, 72, .88], gold)
    layers += [
        value("speedKph", 306, 169, 193, white, 306, "center"),
        ["text", "km/h", 307, 266, 15, ember, "center", 0],
        ["power", 89, 310, 35, white, 0],
    ]
    for offset, height, ink in ((0, 28, [204, 91, 44, .36]), (9, 17, [170, 57, 33, .38])):
        points = [(i*17.65, 322+offset+height*sin(tau * (i/48*.94 + .33))) for i in range(49)]
        wave_fill = polygon(paths, [*points, (847.2, 383), (0, 383)])
        layers.append(linear(wave_fill, (0, 298), (0, 383), [*ink[:3], .29], [*ink[:3], 0]))
        paths.append([["M", *points[0]], *[["L", *point] for point in points[1:]]])
        layers.append(["stroke", len(paths)-1, ink, 1])
    bar_left, bar_right = 20, 829
    zero = bar_left + (bar_right-bar_left) * .22
    track = [164, 186, 214, .15]
    for count, left, right, signal, bright in (
        (7, bar_left, zero-5, "regen", mint),
        (24, zero+5, bar_right, "drive", ember),
    ):
        pitch = (right-left)/count
        for index in range(count):
            x = left + index*pitch
            width = pitch - 2.6
            blade = polygon(paths, [(x+3.2, 352.25), (x+width+3.2, 352.25), (x+width, 361.75), (x, 361.75)])
            threshold = (count-index-.5)/count if signal == "regen" else (index+.5)/count
            segment_color = bright
            if signal == "drive":
                warmth = min(1, index / 15)
                segment_color = [round(base + (tip - base) * warmth) for base, tip in zip(ember, gold)]
            layers.append(["path", blade, track, [signal, threshold, segment_color]])
    layers.append(["line", zero+1.5, 350, zero, 363, 1.6, [255, 248, 237, .76]])
    layers += [
        ["line", 18, 385, 829, 385, 1, [143, 75, 56, .7]],
        value("duration", 19, 414, 20, white, 62),
        value("distance", 89, 414, 19, white, 133),
        value("vehicleGear", 382, 414, 18, ember, 65, "center"),
        caption("电量", 443, 413, 14, mint),
        value("batteryPercent", 477, 413, 20, mint, 87),
        value("voltage", 758, 413, 18, white, 111, "right"),
        value("range", 830, 413, 18, white, 72, "right"),
        ["batteryBar", [442, 451.16, 388, 3.2], mint, [164, 186, 214, .14]],
        ["tires", [15, 446, 392, 31], ember],
        ["nosBar", [704, 466, 77, 4], 790, 468, 10, [112, 56, 48, .9], gold],
    ]
    # The cabin LEDs are part of the full-screen backdrop, including the cluster keepouts.
    for edge, inward, color in ((0, 34, (255, 72, 42)), (848, 814, (255, 152, 36))):
        left, right = sorted((edge, inward))
        wash = polygon(paths, [(left, 0), (right, 0), (right, 480), (left, 480)])
        background.append(linear(wash, (edge, 240), (inward, 240), [*color, .19], [*color, 0]))
        background.append(["rect", [0 if edge == 0 else 846, 0, 2, 480], [*color, .36]])
    return {
        "schema": 3, "id": "gearshift", "title": "脉冲档域", "subtitle": "换挡光晕变色",
        "paths": paths, "background": background, "layers": layers, "navigation": True,
        "navigationFrame": [620, 269, 207, 69],
        "attribution": {"author": "@Fancy", "authorUrl": "https://github.com/zyfzsi",
                        "sourceUrl": f"https://github.com/zyfzsi/NinebotDash/blob/{REVISION}/Sources/NinebotDashCore/Themes/GearShiftTheme.swift",
                        "modified": modified},
    }
