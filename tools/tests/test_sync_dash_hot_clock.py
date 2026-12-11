from hashlib import sha256
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from urllib.parse import unquote, urlsplit

from tools.sync_dash_hot_registry import DESTINATION, UPSTREAM, finalize_clock_catalog, sync


STANDARD = "snapshotClockText(s)"
SYSTEM_CLOCK = "Date().formatted(date: .omitted, time: .shortened)"
UNKNOWN_CLOCK = 'Date().formatted(.iso8601)'
FIRST_REVISION = "a" * 40
SECOND_REVISION = "b" * 40


class DashHotClockPublishTest(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.repository = Path(directory.name)
        self.output = self.repository / "dist/index.v1.json"
        self.plan = self.repository / "plan.json"
        self.adapted_root = self.repository / "theme-store/flux-clock"
        self.sources = {}
        self.upstream = {
            "schemaVersion": 1,
            "registryRepo": UPSTREAM,
            "generatedAt": "2026-12-11T01:59:00Z",
            "themes": [],
        }

    def make_theme(self, theme_id, expression, revision="f" * 40, *, artwork=False, artwork_license=None):
        manifest = {
            "schemaVersion": 1,
            "id": theme_id,
            "version": "1.0.0",
            "license": "GPL-3.0-only",
            "entryFile": "Example.swift",
            "entry": "drawExample",
            "name": "Example",
            "author": "Example Author",
            "authorUrl": "https://github.com/example",
        }
        source = f'''// SPDX-License-Identifier: GPL-3.0-only
func drawExample(_ canvas: DashCanvas, _ powerFX: PowerFXState,
                 _ reactiveFX: ReactiveThemeState, _ s: TelemetrySnapshot) {{
    let phase = snapshotClockSec(s)
    canvas.drawText(text: {expression}, x: 32, y: 48, size: 20,
                    weight: DashFontWeight.bold, color: rgba(255, 255, 255, 1),
                    align: DashTextAlign.left)
    canvas.drawText(text: "TIME", x: 0, y: 5, size: 6,
                    weight: DashFontWeight.bold, color: rgba(255, 255, 255, 1),
                    align: DashTextAlign.left)
}}
'''
        files = {
            "theme.json": json.dumps(manifest).encode(),
            "Example.swift": source.encode(),
            "LICENSE": b"GNU General Public License v3.0",
        }
        if artwork:
            asset = "assets/backdrop.png"
            manifest["assets"] = [asset]
            if artwork_license:
                manifest["assetsLicense"] = artwork_license
            files["theme.json"] = json.dumps(manifest).encode()
            files[asset] = b"artwork fixture"
        subpath = f"themes/{theme_id}"
        for name, data in files.items():
            self.sources[f"/example/themes/{revision}/{subpath}/{name}"] = data
        return {
            **manifest,
            "installId": f"hot.example.{theme_id}",
            "repo": "https://github.com/example/themes",
            "ref": "main",
            "subpath": subpath,
            "commitSha": revision,
            "previewPath": None,
            "mirrors": [],
            "packageSizeBytes": sum(map(len, files.values())),
            "files": [
                {"path": name, "size": len(data), "sha256": sha256(data).hexdigest()}
                for name, data in files.items()
            ],
        }

    def download(self, url, limit):
        path = unquote(urlsplit(url).path)
        if path == f"/{UPSTREAM}/registry-dist/dist/index.v1.json":
            data = json.dumps(self.upstream).encode()
        elif path.startswith(f"/{DESTINATION}/"):
            _, _, relative = path.removeprefix(f"/{DESTINATION}/").partition("/")
            data = (self.repository / relative).read_bytes()
        else:
            data = self.sources[path]
        self.assertLessEqual(len(data), limit)
        return data

    def prepare(self):
        sync(self.output, download=self.download, prepare=self.plan, adapted_root=self.adapted_root)

    def finalize(self, revision):
        def read_committed(ref, path):
            self.assertEqual(ref, revision)
            return (self.repository / path).read_bytes()

        finalize_clock_catalog(self.plan, self.output, revision, read_committed)

    def published(self):
        return {row["installId"]: row for row in json.loads(self.output.read_bytes())["themes"]}

    def test_changed_clock_bundle_is_pinned_only_after_committed_files_are_verified(self):
        native = self.make_theme("native", STANDARD)
        converted = self.make_theme("wallclock", SYSTEM_CLOCK)
        self.upstream["themes"] = [native, converted]
        self.prepare()

        self.assertFalse(self.output.exists())
        sources = list(self.adapted_root.rglob("Example.swift"))
        self.assertEqual(len(sources), 1)
        source = sources[0].read_text()
        self.assertIn("text: snapshotClockText(s)", source)
        self.assertIn("let phase = snapshotClockSec(s)", source)
        self.assertIn('text: "TIME"', source)
        self.assertNotIn(SYSTEM_CLOCK, source)

        self.finalize(FIRST_REVISION)
        published = self.published()
        self.assertEqual(published[native["installId"]], native)
        row = published[converted["installId"]]
        self.assertEqual(row["repo"], f"https://github.com/{DESTINATION}")
        self.assertEqual(row["commitSha"], FIRST_REVISION)
        for field in ("id", "entry", "author", "authorUrl", "version", "license"):
            self.assertEqual(row[field], converted[field])
        for item in row["files"]:
            content = (self.repository / row["subpath"] / item["path"]).read_bytes()
            self.assertEqual(item["sha256"], sha256(content).hexdigest())
            self.assertEqual(item["size"], len(content))

    def test_unchanged_converted_theme_reuses_the_same_commit(self):
        theme = self.make_theme("wallclock", SYSTEM_CLOCK)
        self.upstream["themes"] = [theme]
        self.prepare()
        self.finalize(FIRST_REVISION)
        previous = self.output.read_bytes()

        self.upstream["generatedAt"] = "2026-12-12T01:59:00Z"
        self.prepare()
        self.finalize(SECOND_REVISION)

        self.assertEqual(self.output.read_bytes(), previous)
        self.assertEqual(self.published()[theme["installId"]]["commitSha"], FIRST_REVISION)

    def test_unsupported_clock_keeps_previous_theme_and_allows_other_updates(self):
        previous = self.make_theme("unchanged", SYSTEM_CLOCK)
        self.upstream["themes"] = [previous]
        self.prepare()
        self.finalize(FIRST_REVISION)
        previous_row = self.published()[previous["installId"]]

        changed = self.make_theme("unchanged", UNKNOWN_CLOCK, revision="e" * 40)
        unsupported = self.make_theme("unknown", UNKNOWN_CLOCK)
        added = self.make_theme("standard", STANDARD)
        self.upstream["themes"] = [changed, unsupported, added]
        self.prepare()
        self.finalize(SECOND_REVISION)

        self.assertEqual(self.published(), {previous["installId"]: previous_row, added["installId"]: added})

    def test_corrupt_committed_source_leaves_previous_catalog(self):
        stable = self.make_theme("stable", STANDARD)
        self.upstream["themes"] = [stable]
        self.prepare()
        self.finalize(FIRST_REVISION)
        previous = self.output.read_bytes()

        self.upstream["themes"].append(self.make_theme("wallclock", SYSTEM_CLOCK))
        self.prepare()
        staged = next(self.adapted_root.rglob("Example.swift"))
        staged.write_bytes(staged.read_bytes() + b"\n// mismatch\n")
        with self.assertRaises(ValueError):
            self.finalize(SECOND_REVISION)

        self.assertEqual(self.output.read_bytes(), previous)

    def test_clock_adaptation_requires_a_separate_license_for_artwork(self):
        restricted = self.make_theme("restricted", SYSTEM_CLOCK, artwork=True)
        shareable = self.make_theme("shareable", SYSTEM_CLOCK, artwork=True, artwork_license="CC0-1.0")
        self.upstream["themes"] = [restricted, shareable]
        self.prepare()
        self.finalize(FIRST_REVISION)

        published = self.published()
        self.assertNotIn(restricted["installId"], published)
        row = published[shareable["installId"]]
        self.assertEqual((self.repository / row["subpath"] / "assets/backdrop.png").read_bytes(), b"artwork fixture")


if __name__ == "__main__":
    unittest.main()
