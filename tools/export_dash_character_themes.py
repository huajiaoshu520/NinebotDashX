"""Compile the three Dash character cockpits into playable DashX theme packages."""
from __future__ import annotations

import argparse
import base64
from math import cos, radians, sin
from pathlib import Path
import random

from .export_asuka_theme import REVISION
from .export_dash_v3_theme import caption, dial_segments, linear, polygon, value
from .theme_store import MAX_VECTOR_BYTES, encode, validate_bundle


THEMES = {
    "bigfish": ("BigFish", "蓝色大肥鱼", "深海鲸鱼娘", "DEEPSEEK", (91, 180, 245), (15, 27, 51)),
    "claudenoble": ("ClaudeNoble", "傲娇大小姐", "暖橘贵族风", "CLAUDE", (255, 175, 81), (39, 25, 14)),
    "hajimiao": ("Hajimiao", "哈吉喵", "异色瞳猫娘", "GEMINI", (201, 144, 247), (31, 17, 53)),
}


def build(theme_id, sheets, modified):
    filename, title, subtitle, header, accent_rgb, deep_rgb = THEMES[theme_id]
    accent, deep = [*accent_rgb, 1], [*deep_rgb, 1]
    cream, gold, mint = [250, 247, 235, 1], [255, 216, 113, 1], [99, 242, 196, 1]
    paths = []
    screen = polygon(paths, [(0, 0), (848, 0), (848, 480), (0, 480)])
    halo = polygon(paths, [(476 + 226*cos(radians(i*6)), 195 + 226*sin(radians(i*6))) for i in range(60)])
    background = [
        linear(screen, (0, 0), (848, 448), [*accent_rgb, .6], deep, [*deep_rgb, .9]),
        ["paintRadial", halo, 476, 195, 220, 242,
         [[0, [[*accent_rgb, .54], [*mint[:3], .34], [255, 146, 55, .66]]],
          [1, [[*deep_rgb, 0]] * 3]]],
    ]
    light_sash = polygon(paths, [(447, 89), (602, 89), (534, 419), (373, 419)])
    background.append(linear(light_sash, (490, 89), (450, 419),
                             [*gold[:3], .30], [*accent_rgb, .24], [*accent_rgb, .04]))
    for i in range(3):
        x = 430 + 50*i
        beam = polygon(paths, [(x, 0), (x + 23, 0), (x - 105, 420), (x - 180, 420)])
        background.append(linear(beam, (x, 0), (x - 135, 420), [*gold[:3], .13], [*gold[:3], 0]))
    for radius in (106, 124):
        ring = polygon(paths, [(479 + radius*cos(radians(i*6)), 181 + radius*sin(radians(i*6)))
                               for i in range(60)])
        background.append(["stroke", ring, [*gold[:3], .52], 1.2])
    rng = random.Random(theme_id)
    for _ in range(20):
        x, y, r = rng.uniform(25, 831), rng.uniform(54, 414), rng.uniform(1.3, 4.8)
        point = polygon(paths, [(x, y-r*1.7), (x+r*.23, y-r*.23), (x+r, y),
                                (x+r*.23, y+r*.23), (x, y+r*1.7), (x-r*.23, y+r*.23),
                                (x-r, y), (x-r*.23, y-r*.23)])
        background.append(["path", point, [*gold[:3], .49]])
    layers = []
    for index, (minimum, maximum) in enumerate(((0, 25), (25, 50), (50, 4096))):
        encoded = base64.b64encode((sheets / f"{theme_id}-{index}.png").read_bytes()).decode("ascii")
        layers.append(["spriteCycle", [337, 91, 286, 327], 4, 3, 12, 8, encoded, minimum, maximum])
    cx, cy = 185, 227
    layers += [
        ["line", 21, 83, 584, 83, 1, [*accent_rgb, .65]],
        caption(header, 48, 69, 15, cream),
        value("duration", 594, 69, 19, cream, 89, "right"),
        ["circle", cx, cy, 136, [*accent_rgb, .17]],
        ["circle", cx, cy, 125, [*deep_rgb, .76]],
        ["circle", cx, cy, 81, [*deep_rgb, .94]],
    ]
    for index in range(37):
        a = radians(133 + 274 * index / 37)
        b = radians(133 + 274 * (index + .77) / 37)
        segment = polygon(paths, [(cx + r*cos(theta), cy + r*sin(theta))
                                  for r, theta in ((120, a), (131, a), (131, b), (120, b))])
        color = accent if index < 27 else [255, 113, 94, 1]
        layers.append(["path", segment, [*color[:3], .23], ["speedRatio", (index + 1) / 37, color]])
    layers += dial_segments(cx, cy, 86, 139, 248, 18, "drive", [*gold[:3], .16], gold)
    layers += [
        value("speedKph", cx, cy+1, 93, cream, 153, "center"),
        ["text", "km/h", cx, 282, 15, gold, "center", 0],
        ["power", cx, 316, 25, gold, 0],
        ["nosBar", [73, 406, 175, 4], 256, 408, 11, [*accent_rgb, .35], gold],
        ["line", 622, 279, 831, 279, 1, [*gold[:3], .65]],
        caption("电量", 623, 297, 12, cream), value("batteryPercent", 623, 320, 21, mint, 105),
        ["text", "电压", 831, 297, 12, cream, "right", 0], value("voltage", 831, 320, 19, accent, 102, "right"),
        ["batteryBar", [622, 338, 208, 6], [*accent_rgb, .2], mint],
        ["rect", [0, 422, 848, 58], [*deep_rgb, .91]],
        ["line", 18, 423, 830, 423, 1, [*accent_rgb, .67]],
        ["tires", [18, 435, 261, 37], accent],
        ["text", "里程", 371, 438, 12, accent, "center", 0],
        ["text", "极速", 549, 438, 12, accent, "center", 0],
        ["text", "续航", 733, 438, 12, accent, "center", 0],
        value("distance", 371, 464, 20, cream, 125, "center"),
        value("peakKm", 549, 464, 20, gold, 145, "center"),
        value("range", 733, 464, 20, mint, 124, "center"),
    ]
    return {
        "schema": 3, "id": theme_id, "title": title, "subtitle": subtitle,
        "paths": paths, "background": background, "layers": layers, "navigation": True,
        "navigationFrame": [628, 159, 204, 103],
        "attribution": {"author": "@JZSTAR01", "authorUrl": "https://github.com/JZSTAR01",
                        "sourceUrl": f"https://github.com/zyfzsi/NinebotDash/blob/{REVISION}/Sources/NinebotDashCore/Themes/Community/{filename}Theme.swift",
                        "modified": modified},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sheets", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--modified", required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    for theme_id in THEMES:
        bundle = validate_bundle(build(theme_id, args.sheets, args.modified), theme_id)
        (args.output / f"{theme_id}.json").write_bytes(encode(bundle, theme_id, maximum=MAX_VECTOR_BYTES))


if __name__ == "__main__":
    main()
