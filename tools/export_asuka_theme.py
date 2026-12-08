"""Compile the Asuka cockpit portrait and telemetry layout for the sprite-capable runtime."""
from __future__ import annotations

import argparse
import base64
from hashlib import sha256
from math import cos, pi, sin, sqrt
from pathlib import Path
import tempfile

from .export_asuka_art import ATLAS_COLUMNS, ATLAS_FPS, ATLAS_FRAMES, ATLAS_ROWS, export, write_atlas
from .export_dash_v3_theme import caption, linear, polygon, value
from .theme_store import MAX_VECTOR_BYTES, encode, validate_bundle


REVISION = "2de45ec838c373c1806227d4888041cf60fc8836"


def build(source, modified):
    root = export(source)
    with tempfile.TemporaryDirectory() as work:
        atlas = Path(work) / "pilot.png"
        write_atlas(root, atlas)
        sprite = base64.b64encode(atlas.read_bytes()).decode("ascii")
    paths = []
    cream = [255, 242, 220, 1]
    amber = [255, 168, 99, 1]
    background = []
    field = polygon(paths, [(0, 0), (848, 0), (848, 480), (0, 480)])
    background.append(["rect", [0, 0, 848, 480], [15, 10, 15, 1]])
    background.append(["paintRadial", field, 420, 232, 466, 330, [
        [0, [[116, 41, 32, 1], [54, 75, 44, 1], [157, 45, 30, 1]]],
        [1, [[15, 10, 15, 1]] * 3],
    ]])
    cells = []
    edge = 10
    for column in range(25):
        center_x = 235 + 1.5 * edge * column
        for row in range(22):
            center_y = 49 + sqrt(3) * edge * (row + .5 * (column % 2))
            points = [(center_x + edge*cos(i*pi/3), center_y + edge*sin(i*pi/3)) for i in range(6)]
            cells.extend([["M", *points[0]], *[["L", *point] for point in points[1:]], ["Z"]])
    paths.append(cells)
    background.append(["stroke", len(paths)-1, [201, 96, 67, .15], .6])
    for radius, width, ink in ((184, 24, [255, 79, 36, .10]),
                               (184, 12, [255, 104, 40, .24]),
                               (184, 3, amber), (168, 8, [255, 151, 64, .22]),
                               (168, 2, [255, 211, 152, 1])):
        points = [(422 + radius*cos(pi * (i + .5) / 4), 227 + radius*sin(pi * (i + .5) / 4))
                  for i in range(8)]
        background.append(["stroke", polygon(paths, points), ink, width])
    layers = [["spriteCycle", [247, 51, 350, 360], ATLAS_COLUMNS, ATLAS_ROWS, ATLAS_FRAMES, ATLAS_FPS, sprite]]
    for index in range(24):
        x = 22 + 12.1 * index
        path = polygon(paths, [(x + 7, 66), (x + 18, 66), (x + 10, 85), (x, 85)])
        color = [round(104 + 151 * index / 23), round(244 - 118 * index / 23), 101, 1]
        layers.append(["path", path, [111, 49, 36, .85], ["speedRatio", (index + 1) / 24, color]])
    for index in range(24):
        angle = (146 + 68*index/24)*pi/180
        end = (146 + 68*(index+.7)/24)*pi/180
        marker = polygon(paths, [(257+r*cos(a), 243+r*sin(a)*.83) for r,a in
                                 ((215,angle),(227,angle),(227,end),(215,end))])
        layers.append(["path", marker, [150, 59, 34, .73],
                       ["drive", (24-index)/24, [255, 176 + index*2, 82 + index*3, 1]]])
    readout = polygon(paths, [(22, 414), (830, 414), (830, 477), (22, 477)])
    layers += [
        caption("EVA-02", 24, 101, 15, cream),
        value("speedKph", 151, 243, 130, cream, 192, "center"),
        caption("km/h", 88, 312, 20, cream),
        ["power", 182, 312, 20, cream, 0],
        ["nosBar", [111, 366, 89, 4], 208, 366, 10, [101, 48, 40, 1], amber],
        value("batteryPercent", 828, 326, 76, cream, 172, "right"),
        value("voltage", 681, 384, 23, amber, 79),
        value("range", 832, 384, 23, amber, 83, "right"),
        ["line", 18, 411, 830, 411, 1, [218, 126, 91, .7]],
        linear(readout, (22, 414), (22, 477), [25, 13, 19, 1], [16, 10, 15, 1]),
        value("duration", 47, 448, 26, cream, 89),
        value("distance", 167, 448, 26, cream, 115),
        ["tires", [280, 430, 300, 32], amber],
    ]
    return {
        "schema": 3, "id": "asuka", "title": "明日香 · 贰号机", "subtitle": "插入栓座舱",
        "paths": paths, "background": background, "layers": layers, "navigation": True,
        "navigationFrame": [624, 191, 207, 89],
        "attribution": {"author": "SilenceXSJ", "authorUrl": "https://github.com/SilenceXSJ",
                        "sourceUrl": f"https://github.com/zyfzsi/NinebotDash/blob/{REVISION}/Sources/NinebotDashCore/Themes/Community/AsukaTheme.swift",
                        "modified": modified},
    }


def compile_asuka(source: bytes, modified: str) -> dict:
    if sha256(source).hexdigest() != "41ecf53912e7948607babb0f09997a18f75ead4fdfdaca8a2f9519c82eb01983":
        raise ValueError("upstream Asuka source changed; review the cockpit conversion")
    return validate_bundle(build(source.decode(), modified), "asuka")



def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--modified", required=True)
    args = parser.parse_args()
    source = args.source.read_bytes()
    try:
        bundle = compile_asuka(source, args.modified)
    except ValueError as error:
        parser.error(str(error))
    args.output.write_bytes(encode(bundle, str(args.output), maximum=MAX_VECTOR_BYTES))


if __name__ == "__main__":
    main()
