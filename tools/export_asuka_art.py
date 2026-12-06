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
    for red, green, blue, raw in eyes:
        ET.SubElement(root, 'path', d=outline(contours(raw)), fill=color(red, green, blue, False))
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


def write_atlas(root, output):
    # Four columns, four rows, sampled evenly from the 64 upstream poses.
    with tempfile.TemporaryDirectory() as scratch:
        directory = Path(scratch)
        paths = []
        for path in root.iter("path"):
            animation = path.find("animate")
            if animation is not None:
                paths.append((path, animation.get("values").split(";")))
                path.remove(animation)
        for index in range(16):
            for path, frames in paths:
                path.set("d", frames[index * 4])
            ET.ElementTree(root).write(directory / f"{index}.svg", encoding="utf-8")
        rasterizer = directory / "rasterize.swift"
        rasterizer.write_text(r"""
import AppKit

let input = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let output = URL(fileURLWithPath: CommandLine.arguments[2])
let width = 224, height = 228
let context = CGContext(data: nil, width: 4 * width, height: 4 * height, bitsPerComponent: 8,
                        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
for index in 0..<16 {
    let image = NSImage(contentsOf: input.appendingPathComponent("\(index).svg"))!
    let frame = NSRect(x: (index % 4) * width, y: (3 - index / 4) * height, width: width, height: height)
    image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1)
}
NSGraphicsContext.restoreGraphicsState()
let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
try png.write(to: output)
""")
        subprocess.run(["swift", str(rasterizer), scratch, str(output.resolve())], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--atlas', action='store_true', help='Render a 4×4 PNG sheet on macOS')
    args = parser.parse_args()
    root = export(args.source.read_text())
    if args.atlas:
        write_atlas(root, args.output)
    else:
        ET.ElementTree(root).write(args.output, encoding='utf-8', xml_declaration=True)


if __name__ == '__main__':
    main()
