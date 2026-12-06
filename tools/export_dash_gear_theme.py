"""Compile the Dash GearShift cockpit using real gear and shift telemetry."""
from math import sin, tau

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
    white, dim = [255, 248, 239, 1], [173, 155, 150, 1]
    ember, gold, mint = [255, 83, 52, 1], [255, 184, 86, 1], [78, 237, 179, 1]
    paths = []
    field = polygon(paths, [(0, 0), (848, 0), (848, 480), (0, 480)])
    background = [linear(field, (44, 75), (825, 443), [30, 24, 34, 1], [13, 12, 16, 1], [34, 23, 25, 1])]
    layers = []
    for gear, _, rgb in GEAR_COLORS:
        layers.append(["path", field, [*rgb, 0], ["gearMatch", gear / 15, [*rgb, .16]]])
    shape = polygon(paths, [(146, 76), (457, 76), (534, 238), (229, 238)])
    layers.append(["path", shape, [*ember[:3], 0], ["gearFlash", 0, [*gold[:3], .24]]])
    for index, (gear, label, rgb) in enumerate(GEAR_COLORS):
        x = 208 + index * 40
        layers.append(["text", label, x, 63, 12, dim, "center", 0])
        layers.append(["line", x-13, 72, x+13, 72, 2, [*rgb, 0], ["gearMatch", gear / 15, [*rgb, 1]]])
    layers += dial_segments(306, 163, 155, 160, 202, 14, "regen", [81, 45, 40, .5], mint)
    layers += dial_segments(306, 163, 155, 21, -21, 14, "drive", [91, 67, 41, .5], gold)
    layers += [
        value("speedKph", 306, 169, 193, white, 306, "center"),
        ["text", "km/h", 307, 266, 15, ember, "center", 0],
        ["power", 89, 310, 35, white, 0],
    ]
    for offset, height, ink in ((0, 28, [204, 91, 44, .36]), (9, 17, [170, 57, 33, .38])):
        points = [(i*17.65, 322+offset+height*sin(tau * (i/48*.94 + .33))) for i in range(49)]
        layers.append(["stroke", polygon(paths, [*points, (847.2, 383), (0, 383)]), ink, 1])
    for i in range(32):
        x = 20 + i*25.3
        path = polygon(paths, [(x+5, 352), (x+25, 352), (x+20, 362), (x, 362)])
        is_regen = i < 7
        threshold = ((7-i)/7) if is_regen else ((i-6)/25)
        layers.append(["path", path, [88, 56, 51, .65], ["regen" if is_regen else "drive", threshold,
                                                         mint if is_regen else ember]])
    layers += [
        ["line", 18, 385, 829, 385, 1, [143, 75, 56, .7]],
        value("duration", 19, 414, 20, white, 62),
        value("distance", 89, 414, 19, white, 133),
        value("vehicleGear", 382, 414, 18, ember, 65, "center"),
        caption("电量", 443, 413, 14, mint),
        value("batteryPercent", 477, 413, 20, mint, 87),
        value("voltage", 758, 413, 18, white, 111, "right"),
        value("range", 830, 413, 18, white, 72, "right"),
        ["batteryBar", [441, 451, 235, 4], [75, 49, 45, .8], mint],
        ["tires", [18, 440, 357, 31], ember],
        ["nosBar", [704, 450, 77, 4], 790, 451, 10, [112, 56, 48, .9], gold],
    ]
    return {
        "schema": 3, "id": "gearshift", "title": "脉冲档域", "subtitle": "全屏换挡变色",
        "paths": paths, "background": background, "layers": layers, "navigation": True,
        "navigationFrame": [620, 269, 207, 69],
        "attribution": {"author": "@Fancy", "authorUrl": "https://github.com/zyfzsi",
                        "sourceUrl": f"https://github.com/zyfzsi/NinebotDash/blob/{REVISION}/Sources/NinebotDashCore/Themes/GearShiftTheme.swift",
                        "modified": modified},
    }
