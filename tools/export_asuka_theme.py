"""Compile the Asuka cockpit portrait and telemetry layout for the sprite-capable runtime."""
from __future__ import annotations

import argparse
import base64
from hashlib import sha256
from math import cos, pi, sin
from pathlib import Path
import tempfile

from .export_asuka_art import export, write_atlas
from .export_dash_v3_theme import caption, dial_segments, linear, polygon, value
from .theme_store import MAX_VECTOR_BYTES, encode, validate_bundle


REVISION = "b0044cc011259a944f7d490f93c77542aedfb5b4"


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
    background.append(["paintRadial", field, 420, 232, 412, 302, [
        [0, [[116, 41, 32, 1], [54, 75, 44, 1], [157, 45, 30, 1]]],
        [1, [[15, 10, 15, 1]] * 3],
    ]])
    for radius, width, ink in ((184, 12, [255, 104, 40, .20]),
                               (184, 3, amber), (168, 8, [255, 151, 64, .22]),
                               (168, 2, [255, 211, 152, 1])):
        points = [(422 + radius*cos(pi * (i + .5) / 4), 227 + radius*sin(pi * (i + .5) / 4))
                  for i in range(8)]
        background.append(["stroke", polygon(paths, points), ink, width])
    layers = [["spriteCycle", [247, 51, 350, 360], 4, 4, 16, 6, sprite]]
    for index in range(24):
        x = 22 + 12.1 * index
        path = polygon(paths, [(x + 7, 66), (x + 18, 66), (x + 10, 85), (x, 85)])
        color = [round(104 + 151 * index / 23), round(244 - 118 * index / 23), 101, 1]
        layers.append(["path", path, [86, 45, 38, 1], ["speedRatio", (index + 1) / 24, color]])
    layers += dial_segments(257, 244, 216, 149, 211, 24, "drive", [98, 45, 37, .9], amber)
    readout = polygon(paths, [(22, 414), (830, 414), (830, 477), (22, 477)])
    layers += [
        caption("EVA-02 // SYNC", 24, 101, 15, cream),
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
    if sha256(source).hexdigest() != "e60b4f53547c883948bffbc6ab5ba5aaa9de1328fb5117b1fa63878e2000e53d":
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
