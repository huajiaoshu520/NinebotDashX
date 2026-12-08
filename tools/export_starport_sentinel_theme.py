"""Build the original Starport Sentinel V3 theme from its dashboard background."""

from __future__ import annotations

import argparse
import base64
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

from .export_dash_v3_theme import caption, polygon, value
from .theme_store import MAX_VECTOR_BYTES, encode, validate_bundle


THEME_ID = "starport-sentinel"
LAYOUT = [0, 0, 848, 480]
ARTWORK = Path("theme-store-src/artwork/starport-sentinel.png")
PROJECT = "https://github.com/huajiaoshu520/NinebotDashX"


def rasterize(source: Path) -> str:
    """Resize the single static background to the reference dashboard pixels."""
    with TemporaryDirectory() as work:
        raster = Path(work) / "sentinel.png"
        subprocess.run(
            ["sips", "-s", "format", "png", "-z", "480", "848", str(source), "--out", str(raster)],
            check=True,
            stdout=subprocess.DEVNULL,
        )
        return base64.b64encode(raster.read_bytes()).decode("ascii")


def build(sprite: str, modified: str) -> dict:
    paths = []
    white = [239, 250, 249, 1]
    silver = [170, 200, 199, 1]
    teal = [111, 234, 220, 1]
    amber = [242, 173, 118, 1]
    frame = [105, 164, 159, .42]
    track = [95, 141, 143, .24]
    panel = [8, 19, 23, .75]
    left = polygon(paths, [(20, 57), (303, 57), (322, 76), (322, 381),
                           (308, 396), (20, 396)])
    dock = polygon(paths, [(20, 414), (828, 414), (828, 465), (817, 475), (20, 475)])

    layers = [
        ["spriteCycle", LAYOUT, 1, 1, 1, 1, sprite],
        ["path", left, panel], ["stroke", left, frame, 1.35],
        ["path", dock, [7, 18, 22, .92]], ["stroke", dock, frame, 1.35],
        ["line", 21, 75, 21, 107, 2.5, teal],
        caption("星港哨兵", 35, 77, 18, white),
        value("duration", 298, 77, 19, silver, 95, "right"),
        ["line", 30, 97, 310, 97, 1.1, track],
        value("speedKph", 32, 157, 134, white, 216),
        caption("km/h", 248, 182, 18, silver),
    ]
    for index in range(24):
        x = 32 + index * 11.35
        tick = polygon(paths, [(x + 2, 220), (x + 10, 220),
                               (x + 8, 233), (x, 233)])
        layers.append(["path", tick, [110, 149, 149, .22],
                       ["speedRatio", index / 24, amber if index >= 19 else teal]])
    for label, x in (("0", 32), ("1/2", 165), ("MAX", 280)):
        layers.append(caption(label, x, 247, 10, silver))

    layers += [
        ["line", 30, 263, 310, 263, 1.1, track],
        value("loadLabel", 33, 287, 15, silver, 101),
        ["power", 225, 288, 32, white, 0],
        ["line", 33, 320, 303, 320, 1.3, track],
        ["line", 115, 313, 115, 327, 1.3, frame],
    ]
    for index in range(20):
        x = 119 + index * 9.1
        layers.append(["line", x, 320, x + 6.1, 320, 2.8, track, ["drive", index / 20, teal]])
    for index in range(8):
        x = 105 - index * 9.9
        layers.append(["line", x, 320, x + 6.1, 320, 2.8, track, ["regen", index / 8, amber]])

    layers += [
        ["nosBar", [79, 356, 221, 7], 33, 360, 14, teal, [166, 255, 221, 1]],
        caption("电量", 34, 429, 13, silver),
        value("batteryPercent", 34, 451, 22, white, 107),
        ["batteryBar", [105, 449, 54, 5], teal, track],
        caption("续航", 192, 429, 13, silver),
        value("range", 192, 451, 22, white, 115),
        caption("里程", 349, 429, 13, silver),
        value("distance", 349, 451, 22, white, 116),
        ["line", 174, 427, 174, 463, 1.0, frame],
        ["line", 330, 427, 330, 463, 1.0, frame],
        ["line", 499, 427, 499, 463, 1.0, frame],
        ["tires", [522, 424, 283, 40], amber],
    ]
    return validate_bundle({
        "schema": 3,
        "id": THEME_ID,
        "title": "星港哨兵",
        "subtitle": "工业机甲座舱 · 动态推进光翼",
        "paths": paths,
        "background": [["rect", LAYOUT, [6, 14, 18, 1]]],
        "layers": layers,
        "navigation": True,
        "navigationFrame": [608, 278, 218, 124],
        "attribution": {
            "author": "NinebotDashX",
            "authorUrl": "https://github.com/huajiaoshu520",
            "sourceUrl": PROJECT,
            "modified": modified,
        },
    }, THEME_ID)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--artwork", type=Path, default=ARTWORK)
    parser.add_argument("--modified", required=True)
    args = parser.parse_args()
    theme = build(rasterize(args.artwork), args.modified)
    data = encode(theme, THEME_ID, maximum=MAX_VECTOR_BYTES)
    for platform in ("ios", "android"):
        Path(f"theme-store-src/{platform}/vector-v3/{THEME_ID}.json").write_bytes(data)


if __name__ == "__main__":
    main()
