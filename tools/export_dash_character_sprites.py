"""Render portrait sprite sheets with the original Dash Live2D layer compositor."""
from __future__ import annotations

import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile


THEMES = {
    "BigFish": ("bigfish", "bf", "deepseek"),
    "ClaudeNoble": ("claudenoble", "cn", "claude"),
    "Hajimiao": ("hajimiao", "hm", "gemini"),
}


def make_exporter(upstream: Path, workspace: Path) -> None:
    shutil.copy2(upstream / "Package.swift", workspace / "Package.swift")
    shutil.copytree(upstream / "Sources", workspace / "Sources")
    (workspace / "Tests" / "NinebotDashCoreTests").mkdir(parents=True)
    (workspace / "Tests" / "NinebotDashCoreTests" / "Unused.swift").write_text("import XCTest\n")
    core = workspace / "Sources" / "NinebotDashCore"
    for name, (theme, prefix, _) in THEMES.items():
        file = core / "Themes" / "Community" / f"{name}Theme.swift"
        with file.open("a") as source:
            source.write(f"""
func export{name}Portrait(canvas: DashCanvas, snapshot: TelemetrySnapshot, reactive: ReactiveThemeState, power: PowerFXState, tier: Int) {{
    let ctx = beginReactiveThemeFrame(themeKey: "{theme}", canvas: canvas, state: reactive, powerFX: power, s: snapshot)
    let pal = {prefix}MakePalette(ctx.fx)
    switch tier {{
    case 0: {prefix}DrawLive2DRig(canvas: canvas, drawCx: 96, drawTopY: 4, drawW: 148, drawH: 202, alpha: 1, ctx: ctx, pal: pal)
    case 1: {prefix}DrawT2Live2DRig(canvas: canvas, drawCx: 96, drawTopY: 4, drawW: 148, drawH: 202, alpha: 1, ctx: ctx, pal: pal)
    default: {prefix}DrawT3Live2DRig(canvas: canvas, drawCx: 96, drawTopY: 4, drawW: 148, drawH: 202, alpha: 1, ctx: ctx, pal: pal)
    }}
}}
""")
    with (core / "DashboardRenderer.swift").open("a") as source:
        source.write("""
extension DashboardRenderer {
    public func exportCharacterSheet(_ theme: DashboardTheme, tier: Int) -> CGImage? {
        let cellW = 192, cellH = 210, columns = 4, rows = 3
        let bitmapW = cellW * 4 / 3, bitmapH = cellH * 4 / 3
        let context = CGContext(data: nil, width: columns * bitmapW, height: rows * bitmapH,
                                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let context else { return nil }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let canvas = CoreGraphicsDashCanvas(ctx: context, screen: .fiveInch,
                                           colorSpace: colorSpace, fontProvider: self)
        let reactive = ReactiveThemeState()
        let power = PowerFXState()
        context.translateBy(x: 0, y: CGFloat(rows * bitmapH))
        context.scaleBy(x: CGFloat(bitmapW) / CGFloat(cellW), y: -CGFloat(bitmapH) / CGFloat(cellH))
        for index in 0..<(columns * rows) {
            var snapshot = TelemetrySnapshot(speedKmh: [0.0, 36.0, 56.0][tier])
            snapshot.timestamp = Date(timeIntervalSince1970: 1700000000 + Double(index) / 8)
            context.saveGState()
            context.translateBy(x: CGFloat((index % columns) * cellW), y: CGFloat((index / columns) * cellH))
            context.clip(to: CGRect(x: 0, y: 0, width: cellW, height: cellH))
            switch theme {
            case .bigFish: exportBigFishPortrait(canvas: canvas, snapshot: snapshot, reactive: reactive, power: power, tier: tier)
            case .claudeNoble: exportClaudeNoblePortrait(canvas: canvas, snapshot: snapshot, reactive: reactive, power: power, tier: tier)
            case .hajimiao: exportHajimiaoPortrait(canvas: canvas, snapshot: snapshot, reactive: reactive, power: power, tier: tier)
            default: context.restoreGState(); return nil
            }
            context.restoreGState()
        }
        return context.makeImage()
    }
}
""")
    (workspace / "Sources" / "NinebotDashPreview" / "main.swift").write_text(r"""
import AppKit
import NinebotDashCore

let target = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let renderer = DashboardRenderer()
for theme: DashboardTheme in [.bigFish, .claudeNoble, .hajimiao] {
    for tier in 0..<3 {
        guard let image = renderer.exportCharacterSheet(theme, tier: tier),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            fatalError("Could not render \(theme.rawValue)")
        }
        try png.write(to: target.appendingPathComponent("\(theme.rawValue)-\(tier).png"))
    }
}
""")


def render_sheets(upstream: Path, output: Path) -> None:
    output = output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    resources = upstream / "Sources" / "NinebotDashCore" / "Resources"
    for name, (theme, _, brand) in THEMES.items():
        shutil.copy2(resources / name / f"logo_{brand}.png", output / f"{theme}-logo.png")
    with tempfile.TemporaryDirectory(prefix="dash-character-export-") as scratch:
        workspace = Path(scratch)
        make_exporter(upstream, workspace)
        subprocess.run(["swift", "run", "--package-path", scratch, "NinebotDashPreview", str(output)], check=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    render_sheets(args.upstream, args.output)


if __name__ == "__main__":
    main()
