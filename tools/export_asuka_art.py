"""Export the upstream Asuka portrait paths and hair cycle as a portable SVG."""
from __future__ import annotations

import argparse
import math
import re
import subprocess
import tempfile
from pathlib import Path
from xml.etree import ElementTree as ET


INK = re.compile(r'asukaInk\(([\d.]+), ([\d.]+), ([\d.]+), ([0-3]), \[(.*?)\]\)', re.S)
ATLAS_COLUMNS = 6
ATLAS_ROWS = 6
ATLAS_FRAMES = ATLAS_COLUMNS * ATLAS_ROWS
ATLAS_FPS = 6

EYE = re.compile(r'asukaEyeInk\(rgba\(([\d.]+), ([\d.]+), ([\d.]+)\), rgba\([^)]+\), \[(.*?)\]\)', re.S)


def smoothstep(value):
    value = max(0, min(1, value))
    return value * value * (3 - 2 * value)


def hair_point(lock, x, y, phase):
    if lock == 1:
        bend, delay, dx, dy = smoothstep((145 - x) / 131), 0.3, -1.8, 10.5
    elif lock == 2:
        bend, delay, dx, dy = smoothstep((x - 430) / 144), 1.35, -1.4, 12.2
    else:
        root = max(449, 445 + (y - 276) * 0.095)
        bend = smoothstep((y - 300) / 128) * smoothstep((x - root) / 12)
        delay, dx, dy = 2.45, 8, 3.4
    wave = bend * (0.84 * math.sin(phase - 1.3 * bend + delay)
                   + 0.16 * math.sin(2 * phase - 1.9 * bend + delay))
    return x + dx * wave, y + dy * wave


def contours(raw):
    return [[tuple(int(n) / 4 for n in pair.split(',')) for pair in shape.split()]
            for shape in re.findall(r'"([0-9, ]+)"', raw)]


def outline(shapes, lock=0, phase=0):
    commands = []
    for shape in shapes:
        for index, (x, y) in enumerate(shape):
            if lock:
                x, y = hair_point(lock, x, y, phase)
            opcode = "M" if index == 0 else "L"
            commands.append(f"{opcode}{x:.3f},{y:.3f}")
        commands.append("Z")
    return " ".join(commands)


def color(red, green, blue, warm=True):
    r, g, b = map(float, (red, green, blue))
    gain = (1 + 0.018 * max(0, min(1, (r - g - 16) / 92))
            * max(0, min(1, (142 - g) / 100))) if warm else 1
    return "#" + "".join(f"{round(min(255, channel * gain)):02x}" for channel in (r, g, b))


def export(source):
    art = source[source.index('private let asukaLeftLock = ['):]
    root = ET.Element('svg', xmlns='http://www.w3.org/2000/svg', viewBox='0 0 583 592')
    ET.SubElement(root, 'title').text = 'Asuka cockpit portrait · SilenceXSJ'
    inks = INK.findall(art)
    eyes = EYE.findall(art)
    if not inks or not eyes or {lock for _, _, _, lock, _ in inks} != {'0', '1', '2', '3'}:
        raise ValueError('Upstream portrait layout changed')
    silhouette = None
    for red, green, blue, lock, raw in inks:
        shapes = contours(raw)
        if not shapes:
            raise ValueError('Empty upstream ink')
        lock = int(lock)
        path = ET.SubElement(root, 'path', d=outline(shapes, lock), fill=color(red, green, blue))
        if lock:
            frames = [outline(shapes, lock, math.tau * i / 64) for i in range(64)]
            ET.SubElement(path, 'animate', attributeName='d', dur='2.666667s',
                          repeatCount='indefinite', calcMode='discrete',
                          values=';'.join(frames))
        elif silhouette is None:
            silhouette = path.attrib['d']
    skin = re.search(r'private let asukaSkinShape = asukaOutlines\(0, \[(.*?)\]\)\[0\]', source, re.S)
    if not skin or silhouette is None:
        raise ValueError('Upstream complexion mask changed')
    defs = ET.SubElement(root, 'defs')
    clip = ET.SubElement(defs, 'clipPath', id='skin')
    ET.SubElement(clip, 'path', d=outline(contours(skin[1])))
    complexion = ET.SubElement(root, 'g', {'clip-path': 'url(#skin)'})
    ET.SubElement(complexion, 'rect', x='190', y='125', width='175', height='145', fill='#fcd7c5')
    for i, (x, y, radius, red, green, blue) in enumerate(re.findall(
            r'AsukaSkinTint\(x: ([\d.]+), y: ([\d.]+), radius: ([\d.]+), color: rgba\(([\d.]+), ([\d.]+), ([\d.]+)\)\)', source)):
        gradient = ET.SubElement(defs, 'radialGradient', id=f'tint-{i}', cx=x, cy=y, r=radius,
                                 gradientUnits='userSpaceOnUse')
        fill = color(red, green, blue, False)
        ET.SubElement(gradient, 'stop', {'offset': '0', 'stop-color': fill})
        ET.SubElement(gradient, 'stop', {'offset': '1', 'stop-color': fill, 'stop-opacity': '0'})
        ET.SubElement(complexion, 'circle', cx=x, cy=y, r=radius, fill=f'url(#tint-{i})')
    sockets = ET.SubElement(root, 'path', id='blink-sockets', d=outline(contours(eyes[0][3])),
                            fill='#fcd7c5', stroke='#fcd7c5', **{'stroke-width': '3.4', 'display': 'none'})
    aperture = ET.SubElement(defs, 'clipPath', id='blink-aperture')
    ET.SubElement(aperture, 'path', id='blink-opening')
    pigments = ET.SubElement(root, 'g', id='eye-pigments')
    for red, green, blue, raw in eyes:
        ET.SubElement(pigments, 'path', d=outline(contours(raw)), fill=color(red, green, blue, False))
    ET.SubElement(root, 'path', id='blink-lashes', fill='#201215', display=sockets.get('display'))
    mouth = source.split('private func asukaMouthOutline()', 1)[1].split('return path', 1)[0]
    commands = {'moveTo': 'M', 'quadTo': 'Q', 'close': 'Z'}
    ET.SubElement(root, 'path', fill='#1a0c09', d=' '.join(
        commands[opcode] + args for opcode, args in
        re.findall(r'path\.(moveTo|quadTo|close)\(([\d., ]*)\)', mouth)
    ))
    fade_clip = ET.SubElement(defs, 'clipPath', id='suit')
    ET.SubElement(fade_clip, 'path', d=silhouette)
    fade = ET.SubElement(defs, 'linearGradient', id='footer', x1='0', x2='0', y1='0', y2='1')
    for offset, opacity in (('0', '0'), ('1', '.88')):
        ET.SubElement(fade, 'stop', {'offset': offset, 'stop-color': '#100a0e', 'stop-opacity': opacity})
    ET.SubElement(root, 'rect', {'x': '0', 'y': '562.4', 'width': '583', 'height': '29.6',
                                'fill': 'url(#footer)', 'clip-path': 'url(#suit)'})
    return root


def draw_blink(root, seconds):
    start = 1 if seconds < 4.9 else 4.9
    release = .30 if seconds < 4.9 else .24
    elapsed = seconds - start
    blink = smoothstep(elapsed / .105) * (1 - smoothstep((elapsed - release) / .16))
    elements = {el.get('id'): el for el in root.iter() if el.get('id', '').startswith(('blink-', 'eye-'))}
    sockets, lashes = elements['blink-sockets'], elements['blink-lashes']
    pigments = elements['eye-pigments']
    if blink <= .001:
        sockets.set('display', 'none')
        lashes.set('display', 'none')
        pigments.attrib.pop('clip-path', None)
        return
    openings = []
    lid_lines = []
    for x, y, span, slant in ((214.8, 179.6, 40, -1), (342.7, 160.3, -44, 8)):
        outer_y, inner_y = y + blink * 7.4, y + slant + blink * 4.2
        inner_x, mid = x + span, x + span * .46
        upper = y + slant * .46 - 30 + 46 * blink
        lower = y + slant * .46 + 37 - 21 * blink
        openings.append(f'M{x},{outer_y} Q{mid},{upper} {inner_x},{inner_y} Q{mid},{lower} {x},{outer_y} Z')
        lid_lines.append(f'M{x-span*.055},{outer_y+.35} Q{mid},{upper-3.7} {inner_x},{inner_y-.55}'
                         f' Q{mid},{upper+3.8} {x+span*.07},{outer_y+1.4} Z')
    elements['blink-opening'].set('d', ' '.join(openings))
    lashes.set('d', ' '.join(lid_lines))
    sockets.set('display', 'inline')
    lashes.set('display', 'inline')
    pigments.set('clip-path', 'url(#blink-aperture)')


def write_atlas(root, output):
    from PIL import Image

    # Store the full-resolution artwork under the V3 sprite byte limit.
    # Sampling covers two blinks and a deep/shallow breath.
    with tempfile.TemporaryDirectory() as scratch:
        directory = Path(scratch)
        paths = []
        for path in root.iter("path"):
            animation = path.find("animate")
            if animation is not None:
                paths.append((path, animation.get("values").split(";")))
                path.remove(animation)
        portrait = ET.SubElement(root, 'g')
        for element in list(root):
            if element is not portrait and element.tag not in ('defs', 'title'):
                root.remove(element)
                portrait.append(element)
        for index in range(ATLAS_FRAMES):
            t = index / ATLAS_FPS
            gust = t * 3 / (ATLAS_FRAMES / ATLAS_FPS)
            phase = round((gust + .08 * math.sin(math.tau * gust / 3)) * 64) % 64
            for path, frames in paths:
                path.set("d", frames[phase])
            breath_time = (t - .65) % 7.6
            deep = breath_time < 4.5
            breath_time = breath_time if deep else breath_time - 4.5
            inhale, exhale = (2.1, 2.4) if deep else (1.5, 1.6)
            air = smoothstep(breath_time / inhale) if breath_time < inhale else 1 - smoothstep((breath_time - inhale) / exhale)
            breath = -1 + (2 if deep else 1.24) * air
            expand, stretch = .0036 * breath, .0056 * breath
            portrait.set('transform', f'translate({-291.5*expand-breath} {-592*stretch-1.2*breath}) scale({1+expand} {1+stretch})')
            draw_blink(root, t)
            ET.ElementTree(root).write(directory / f"{index}.svg", encoding="utf-8")
        rasterizer = directory / "rasterize.swift"
        rasterizer.write_text(r"""
import AppKit

let input = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let output = URL(fileURLWithPath: CommandLine.arguments[2])
let columns = Int(CommandLine.arguments[3])!, rows = Int(CommandLine.arguments[4])!
let width = 224, height = 228
let context = CGContext(data: nil, width: columns * width, height: rows * height, bitsPerComponent: 8,
                        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
for index in 0..<(columns * rows) {
    let image = NSImage(contentsOf: input.appendingPathComponent("\(index).svg"))!
    let frame = NSRect(x: (index % columns) * width, y: (rows - 1 - index / columns) * height, width: width, height: height)
    image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1)
}
NSGraphicsContext.restoreGraphicsState()
let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
try png.write(to: output)
""")
        raster = directory / "rgba.png"
        subprocess.run(["swift", str(rasterizer), scratch, str(raster), str(ATLAS_COLUMNS), str(ATLAS_ROWS)], check=True)
        with Image.open(raster) as image:
            palette = image.convert("RGBA").quantize(colors=256, method=Image.Quantize.FASTOCTREE)
            palette.save(output, optimize=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--atlas', action='store_true', help='Render the animation PNG sheet on macOS with Pillow')
    args = parser.parse_args()
    root = export(args.source.read_text())
    if args.atlas:
        write_atlas(root, args.output)
    else:
        ET.ElementTree(root).write(args.output, encoding='utf-8', xml_declaration=True)


if __name__ == '__main__':
    main()
