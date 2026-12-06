"""Compile the three Dash character cockpits into playable DashX theme packages."""
from __future__ import annotations

import argparse
import base64
from math import cos, pi, radians, sin
from pathlib import Path

from .export_asuka_theme import REVISION
from .export_dash_v3_theme import caption, dial_segments, ramp, linear, polygon, value
from .theme_store import MAX_VECTOR_BYTES, encode, validate_bundle


THEMES = {
    "bigfish": ("BigFish", "蓝色大肥鱼", "深海鲸鱼娘", "DEEPSEEK", (91, 180, 245), (15, 27, 51)),
    "claudenoble": ("ClaudeNoble", "傲娇大小姐", "暖橘贵族风", "CLAUDE", (255, 175, 81), (39, 25, 14)),
    "hajimiao": ("Hajimiao", "哈吉喵", "异色瞳猫娘", "GEMINI", (201, 144, 247), (31, 17, 53)),
}


# Anchor the portable scene to one phase of the original 5-inch review frame.
# The authored decorations animate about that layout without changing HUD positions.
REFERENCE_TIME = 818244371.045
REFERENCE_WARP = .84916
REFERENCE_STAR = .51429


def source_hash(index, salt):
    value = (index * 374761393 + salt * 668265263) & 0xffffffff
    value = ((value ^ (value >> 13)) * 1274126177) & 0xffffffff
    return ((value ^ (value >> 16)) & 0xffff) / 65536


def sparkle(paths, x, y, rx, ry):
    ix, iy = rx * .22, ry * .22
    return polygon(paths, [(x, y-ry), (x+ix, y-iy), (x+rx, y), (x+ix, y+iy),
                           (x, y+ry), (x-ix, y+iy), (x-rx, y), (x-ix, y-iy)])


def seeded_sky(paths, theme_id):
    pearl, gold, secondary = {
        "bigfish": ([246, 252, 255], [255, 216, 106], [214, 235, 199]),
        "claudenoble": ([255, 250, 242], [255, 224, 122], [255, 232, 170]),
        "hajimiao": ([252, 249, 255], [255, 214, 102], [241, 221, 187]),
    }[theme_id]
    layers = []
    for index in range(8):
        seed = source_hash(index, 89)
        travel = (source_hash(index, 23) + REFERENCE_STAR * (.55 + .55 * seed)) % 1
        x = (travel * 1.3 - .15) * 848
        y = (.04 + .72 * source_hash(index, 53)) * 480
        length = (30 + 68 * seed) * 1.02
        width = 1.1 + 1.6 * seed
        dx, dy = .9205 * length, -.3907 * length
        if x + dx < 0 or x - dx > 848:
            continue
        shape = polygon(paths, [(x-dx, y-dy), (x+.3907*width, y+.9205*width),
                                (x+dx, y+dy), (x-.3907*width, y-.9205*width)])
        color = [143, 207, 244] if index == 6 and theme_id == "hajimiao" else (pearl, gold, secondary)[index % 3]
        opacity = .45 if index == 6 else .23
        layers.append(linear(shape, (x-dx, y-dy), (x+dx, y+dy),
                             [*color, 0], [*color, opacity], [*color, .04]))
    for index in range(20):
        x = (.03 + .94 * source_hash(index, 503)) * 848
        y = (.03 + .92 * source_hash(index, 607)) * 480
        twinkle = .35 + .65 * (.5 + .5 * sin(REFERENCE_TIME * (2.1 + 2.2 * source_hash(index, 709)) + index * 1.7))
        r = (2.5 + 4.8 * source_hash(index, 809)) * (.72 + .38 * twinkle)
        opacity = (.26 + .52 * twinkle) * (.18 if y > 422 else 1)
        point = sparkle(paths, x, y, r, r * 1.16)
        layers.append(["path", point, [*(pearl, secondary, gold)[index % 3], opacity]])
    for index in range(10):
        u, v = source_hash(index, 911), source_hash(index, 977)
        rise = (v + REFERENCE_WARP * (.36 + .30 * u)) % 1
        x = (.08 + .86 * u) * 848 + sin(index) * 8
        y = (1 - rise) * 480
        r = (6.5 + 7.5 * u) * 1.2
        fade = min(1, rise / .15, (1 - rise) / .15)
        point = sparkle(paths, x, y, r * .68, r)
        layers.append(["path", point, [*(gold if index % 2 == 0 else secondary), .62 * fade * (.20 if y > 422 else 1)]])
    return layers


def particle_seeds(theme_id):
    specs = {
        "bigfish": (18, (149, 271, 397, 487), [190, 231, 220, .5]),
        "claudenoble": (16, (157, 283, 401, 509), [246, 201, 111, .59]),
        "hajimiao": (14, (131, 257, 389, 461), [234, 185, 213, .49]),
    }
    count, salts, color = specs[theme_id]
    particles = []
    for index in range(count):
        u, v, size, rate = (source_hash(index, salt) for salt in salts)
        if theme_id == "bigfish":
            rate = .28 + .55 * rate
            rise = (v + REFERENCE_WARP * .35 * rate + REFERENCE_TIME * .055 * rate % 1) % 1
            x = u * 848 + sin(REFERENCE_TIME * 1.8 + index * 1.3) * 8
            y = (1-rise) * 504 - 12
            radius = 3 + 6.4 * size
        elif theme_id == "claudenoble":
            rate = .24 + .48 * rate
            x = (u + REFERENCE_STAR * rate * .55 + REFERENCE_TIME * .038 * rate % 1) % 1 * 848
            y = (v + REFERENCE_TIME * .034 * rate % 1) % 1 * 480
            radius = 3.6 + 4.6 * size
        else:
            rate = .25 + .50 * rate
            x = (u + REFERENCE_STAR * rate * .45 + REFERENCE_TIME * .03 * rate % 1) % 1 * 848
            y = (1 - (v + REFERENCE_TIME * .042 * rate % 1) % 1) * 480
            radius = 3.8 + 4.4 * size
        if y <= 427:
            particles.append((x, y, radius, (REFERENCE_TIME * (.8 + size) + index) % (2*pi), rate))
    return particles, color


def ambient_particles(paths, theme_id):
    particles, color = particle_seeds(theme_id)
    frames = []
    for frame in range(24):
        phase = frame * pi / 12
        shapes = []
        for sx, sy, size, offset, rate in particles:
            x = sx + 6 * rate * sin(phase + offset)
            y = sy + 8 * rate * cos(phase + offset)
            size *= min(1, max(.18, (434 - y) / 14))
            if theme_id == "bigfish":
                for direction, radius in ((1, size), (-1, size * .82)):
                    ring = [(x + radius*cos(i*pi/6), y + direction*radius*sin(i*pi/6)) for i in range(12)]
                    shapes += [["M", *ring[0]], *[["L", *point] for point in ring[1:]], ["Z"]]
                shapes += [["M", x-size*.31, y-size*.60], ["L", x-size*.57, y-size*.40],
                           ["L", x-size*.39, y-size*.24], ["L", x-size*.16, y-size*.43], ["Z"]]
            elif theme_id == "hajimiao":
                for r, direction in ((size, -1), (size * .76, 1)):
                    shapes += [["M", x, y+.84*r],
                               ["Q", x+1.24*r*direction, y+.08*r, x+.90*r*direction, y-.56*r],
                               ["Q", x+.54*r*direction, y-1.04*r, x, y-.34*r],
                               ["Q", x-.54*r*direction, y-1.04*r, x-.90*r*direction, y-.56*r],
                               ["Q", x-1.24*r*direction, y+.08*r, x, y+.84*r], ["Z"]]
            else:
                angle = offset + .42 * sin(phase)
                dx, dy = size * cos(angle), size * sin(angle)
                shapes += [["M", x-dx, y-dy], ["Q", x-.52*dy, y+.52*dx, x+dx, y+dy],
                           ["Q", x+.52*dy, y-.52*dx, x-dx, y-dy], ["Z"]]
        paths.append([[opcode, *(round(value, 1) for value in coords)] for opcode, *coords in shapes])
        frames.append(len(paths) - 1)
    return ["pathCycle", frames, 5, color]


def portrait_surround(paths, theme_id, accent, gold):
    layers = []
    cx, cy, radius = 479, 182, 106
    pearl = [246, 252, 255]
    if theme_id == "hajimiao":
        pearl = [252, 249, 255]
    elif theme_id == "claudenoble":
        pearl = [255, 250, 242]

    # Source slanted portrait sash and its narrow white edge.
    sash = polygon(paths, [(443, 84), (577, 84), (515, 417), (381, 417)])
    layers.append(linear(sash, (cx, 84), (cx, 417), [*accent[:3], .34], [*gold[:3], .16], [*accent[:3], 0]))
    tape = polygon(paths, [(437, 90), (441, 90), (379, 417), (375, 417)])
    layers.append(["path", tape, [*pearl, .70]])

    def arc(r, start, end, color, width):
        count = max(2, round((end-start)/5))
        angles = (radians(start+(end-start)*i/count) for i in range(count+1))
        points = [(round(cx+r*cos(a), 2), round(cy+r*sin(a), 2)) for a in angles]
        paths.append([["M", *points[0]], *[["L", *point] for point in points[1:]]])
        layers.append(["stroke", len(paths)-1, color, width])

    arc(radius, 0, 360, [*gold[:3], .62], 2.0)
    if theme_id == "claudenoble":
        arc(radius*.84, 0, 360, [*accent[:3], .55], 1.4)
        arc(radius*1.18, 0, 360, [*pearl, .39], 1.4)
        rotor, base, limits = REFERENCE_TIME*.22, radius, (.84, 1.04, 1.21)
    elif theme_id == "hajimiao":
        arc(radius*.82, 0, 360, [167, 226, 248, .48], 1.4)
        arc(radius*1.16, 0, 360, [*gold[:3], .42], 1.5)
        rotor, base, limits = -REFERENCE_TIME*.32*.75, radius*1.16, (.93, 1.04, 1.12)
        gems = []
        for index in range(8):
            a = REFERENCE_TIME*.32 + index*pi/4
            x, y = cx+radius*cos(a), cy+radius*sin(a)
            gems.extend([["M", x, y-5], ["L", x+4.5, y], ["L", x, y+5], ["L", x-4.5, y], ["Z"]])
        paths.append(gems)
        layers.append(["path", len(paths)-1, [*gold[:3], .86]])
    else:
        for start in (20, 200):
            arc(radius*.78, start, start+140, [184, 228, 248, .57], 1.4)
        arc(radius*1.15, 0, 360, [*gold[:3], .47], 1.5)
        rotor, base, limits = REFERENCE_TIME*.28, radius*1.15, (.92, 1.04, 1.13)
    ticks = []
    for index in range(12):
        angle = rotor + index*pi/6
        inner, outer = base*limits[0], base*limits[2 if index % 3 == 0 else 1]
        ticks.extend([["M", cx+inner*cos(angle), cy+inner*sin(angle)],
                      ["L", cx+outer*cos(angle), cy+outer*sin(angle)]])
    paths.append(ticks)
    layers.append(["stroke", len(paths)-1, [*gold[:3], .66], 1.5])
    return layers


def build(theme_id, sheets, modified):
    filename, title, subtitle, header, accent_rgb, deep_rgb = THEMES[theme_id]
    accent, deep = [*accent_rgb, 1], [*deep_rgb, 1]
    cream, gold, mint = [250, 247, 235, 1], [255, 216, 113, 1], [99, 242, 196, 1]
    paths = []
    screen = polygon(paths, [(0, 0), (848, 0), (848, 480), (0, 480)])
    background = [
        linear(screen, (0, 0), (848, 448), [*(channel * 1.29 for channel in deep_rgb), 1],
               deep, [*(channel * .66 for channel in deep_rgb), 1]),
        ["paintRadial", screen, 476, 206, 366, 331,
         [[0, [[*accent_rgb, .48], [*mint[:3], .34], [255, 146, 55, .64]]],
          [.48, [[*accent_rgb, .19], [*mint[:3], .15], [255, 146, 55, .31]]],
          [1, [[*deep_rgb, 0]] * 3]]],
    ]
    background.append(["paintRadial", screen, 157, 236, 327, 265,
                      [[0, [[*accent_rgb, .40]] * 3], [.42, [[*accent_rgb, .28]] * 3],
                       [1, [[*accent_rgb, 0]] * 3]]])
    atmosphere = {
        "bigfish": [211, 199, 145],
        "claudenoble": [255, 191, 109],
        "hajimiao": [222, 172, 205],
    }[theme_id]
    background.append(["paintRadial", screen, 476, 211, 263, 247,
                       [[0, [[*atmosphere, .79]] * 3], [.42, [[*atmosphere, .42]] * 3],
                        [1, [[*atmosphere, 0]] * 3]]])
    for start, end, opacity in (((0, 0), (0, 88), .18), ((0, 418), (0, 335), .16),
                                ((0, 0), (67, 0), .19), ((848, 0), (787, 0), .22)):
        glow = [166, 179, 166] if theme_id == "bigfish" else atmosphere
        background.append(linear(screen, start, end, [*glow, opacity], [*glow, 0]))
    for y in range(80, 421, 80):
        background.append(["line", 0, y, 848, y, 1, [*atmosphere, .055]])
    for index in range(5):
        spread = (index - 2) * 69
        upper = 497 + spread * .39
        lower = 449 + spread * 1.13
        beam = polygon(paths, [(upper - 11, 0), (upper + 11, 0),
                               (lower + 41, 420), (lower - 41, 420)])
        ray = atmosphere if index % 2 == 0 else [255, 238, 205]
        background.append(linear(beam, (upper, 0), (lower, 420),
                                 [*ray, .099], [*ray, .088], [*ray, 0]))
    paths.append([["M", 376, 417], ["Q", 419, 242, 593, 119],
                  ["M", 395, 415], ["Q", 438, 217, 595, 109]])
    background.append(["stroke", len(paths)-1, [*gold[:3], .17], 6.2])
    paths.append([["M", 388, 407], ["Q", 437, 205, 559, 113],
                  ["M", 401, 338], ["Q", 428, 169, 534, 125]])
    background.append(["stroke", len(paths)-1, [255, 245, 208, .27], 1.4])
    background += seeded_sky(paths, theme_id)
    background += portrait_surround(paths, theme_id, accent, gold)
    dock = polygon(paths, [(0, 408), (848, 408), (848, 480), (0, 480)])
    background.append(["paintLinear", dock, 0, 408, 0, 480, [
        [0, [[*deep_rgb, 0]] * 3], [.36, [[*deep_rgb, .76]] * 3],
        [1, [[*deep_rgb, .94]] * 3],
    ]])
    layers = [ambient_particles(paths, theme_id)]
    # The exported tiers have different lower transparent padding. Fit their
    # visible silhouettes to the footer and retain the aspect ratio of a cell.
    tiers = ((0, 25, 339), (25, 50, 341), (50, 4096, 350))
    for index, (minimum, maximum, height) in enumerate(tiers):
        encoded = base64.b64encode((sheets / f"{theme_id}-{index}.png").read_bytes()).decode("ascii")
        width = round(height * 192 / 210)
        layers.append(["spriteCycle", [480 - width / 2, 91, width, height],
                       4, 3, 12, 8, encoded, minimum, maximum])
    cx, cy = 185, 233
    logo = base64.b64encode((sheets / f"{theme_id}-logo.png").read_bytes()).decode("ascii")
    layers += [
        ["line", 21, 83, 584, 83, 1.4, [*accent_rgb, .63]],
        ["paintRadial", screen, 31, 69, 18, 18,
         [[0, [[*accent_rgb, .62]] * 3], [1, [[*accent_rgb, 0]] * 3]]],
        ["spriteCycle", [21.5, 59.5, 19, 19], 1, 1, 1, 1, logo],
        caption(header, 48, 69, 15, cream),
        value("duration", 594, 69, 19, cream, 89, "right"),
        ["paintRadial", screen, cx, cy, 149, 149,
         [[0, [deep] * 3], [.74, [[*deep_rgb, .76]] * 3], [1, [[*deep_rgb, 0]] * 3]]],
    ]
    outer = [(cx + 139*cos(radians(angle)), cy + 139*sin(radians(angle))) for angle in range(132, 409, 4)]
    paths.append([["M", *outer[0]], *[["L", *point] for point in outer[1:]]])
    layers.append(["stroke", len(paths)-1, [*accent_rgb, .36], 1.6])
    for angle in (132, 224, 316, 408):
        points = [(cx + 139*cos(radians(t)), cy + 139*sin(radians(t))) for t in (angle-4.5, angle, angle+4.5)]
        paths.append([["M", *points[0]], *[["L", *point] for point in points[1:]]])
        layers.append(["stroke", len(paths)-1, [*gold[:3], .74], 2.6])
    starts = {"bigfish": (141, 228, 255), "claudenoble": (255, 214, 128), "hajimiao": (115, 211, 255)}
    for index in range(42):
        a = radians(132 + 276 * index / 42 + .9)
        b = radians(132 + 276 * (index + 1) / 42 - .9)
        segment = polygon(paths, [(cx + r*cos(theta), cy + r*sin(theta))
                                  for r, theta in ((118, a), (131, a), (131, b), (118, b))])
        color = ramp(((0, starts[theme_id]), (.56, accent_rgb), (.72, accent_rgb),
                      (.84, (230, 111, 130)), (1, (255, 71, 79))), index/41)
        layers.append(["path", segment, [*color[:3], .24 if index >= 35 else .12],
                       ["speedRatio", (index + .5)/42, color]])
    layers += dial_segments(cx, cy, 86, 139, 248, 18, "drive", [*gold[:3], .16], gold)
    dock_rule = polygon(paths, [(18, 422), (830, 422), (830, 424), (18, 424)])
    layers += [
        ["value", "speedKph", cx, cy-9, 96, cream, "center", .08, 175, .65, 0],
        ["text", "km/h", cx, 282, 15, gold, "center", 0],
        ["power", cx, 314, 27, gold, .06],
        ["nosArc", cx, cy, 148, 48, 132, cx, 393],
        ["line", 622, 279, 831, 279, 1, [*gold[:3], .65]],
        caption("电量", 623, 297, 12, cream), value("batteryPercent", 623, 320, 21, mint, 105),
        ["text", "电压", 831, 297, 12, cream, "right", 0], value("voltage", 831, 320, 19, accent, 102, "right"),
        ["line", 622, 409, 831, 409, 1.4, [*accent_rgb, .20]],
        linear(dock_rule, (18, 423), (830, 423),
               [*accent_rgb, .83], [*gold[:3], .92], [*accent_rgb, .42]),
        ["tires", [18, 433, 261, 37], accent],
        *[["line", x + 4, 435, x - 4, 469, 1.5, [*accent_rgb, .38]] for x in (283, 460, 643)],
        ["text", "里程", 371, 438, 12, accent, "center", 0],
        ["text", "极速", 549, 438, 12, accent, "center", 0],
        ["text", "续航", 733, 438, 12, accent, "center", 0],
        value("distance", 371, 464, 20, cream, 125, "center"),
        value("peakKm", 549, 464, 20, gold, 145, "center"),
        value("range", 733, 464, 20, mint, 124, "center"),
    ]
    for index in range(12):
        x = 623 + index*17.4
        block = polygon(paths, [(x+3, 337), (x+17, 337), (x+14, 344), (x, 344)])
        layers.append(["path", block, [*accent_rgb, .22],
                       ["charge", (index+.5)/12, mint, .01, 0]])
    for index in range(5):
        a = radians(133 + 274*index/4)
        layers.append(["text", str(index*20), cx+101*cos(a), cy+101*sin(a), 11, cream, "center", 0])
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
