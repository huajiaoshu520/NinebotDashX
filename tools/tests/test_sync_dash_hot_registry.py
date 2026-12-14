from hashlib import sha256
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from tools.flux_theme_packages import package, reuse_unchanged_revisions
from tools.sync_dash_hot_registry import DESTINATION, SIX_STARS_ALIVE_SOURCE, UPSTREAM, is_verified_six_stars_alive, sync


class DashHotRegistryTest(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.output = Path(directory.name) / "dist/index.v1.json"
        self.manifest = {
            "schemaVersion": 1,
            "id": "example",
            "version": "1.0.0",
            "license": "GPL-3.0-only",
            "entryFile": "Example.swift",
            "entry": "drawExample",
        }
        self.files = {
            "theme.json": json.dumps(self.manifest).encode(),
            "Example.swift": b"let time = snapshotClockText(s)\nlet phase = snapshotClockSec(s)\n",
            "cover.png": b"preview fixture",
        }
        self.entry = {
            **self.manifest,
            "installId": "hot.author.example",
            "author": "Example author",
            "repo": "https://github.com/author/example",
            "ref": "main",
            "subpath": "themes/example",
            "commitSha": "f" * 40,
            "previewPath": "dist/previews/example.jpg",
            "packageSizeBytes": sum(map(len, self.files.values())),
            "files": [
                {"path": name, "size": len(data), "sha256": sha256(data).hexdigest()}
                for name, data in self.files.items()
            ],
        }
        self.upstream = {
            "schemaVersion": 1, "registryRepo": UPSTREAM, "generatedAt": "2026-12-11T01:59:00Z",
            "themes": [self.entry],
        }

    def download(self, url, limit):
        if url.endswith("/registry-dist/dist/index.v1.json"):
            return json.dumps(self.upstream).encode()
        self.assertIn("/author/example/" + "f" * 40 + "/themes/example/", url)
        return self.files[url.split("/")[-1]]

    def test_retains_author_and_pinned_files_without_republishing_assets(self):
        sync(self.output, download=self.download)
        expected = {**self.upstream, "registryRepo": DESTINATION, "themes": [
            {**self.entry, "previewPath": None}
        ]}
        self.assertEqual(json.loads(self.output.read_bytes()), expected)
        self.assertEqual(list(self.output.parent.iterdir()), [self.output])
        original = self.output.read_bytes()
        self.upstream["generatedAt"] = "2026-12-12T01:59:00Z"
        sync(self.output, download=self.download)
        self.assertEqual(self.output.read_bytes(), original)

    def test_corrupt_download_and_empty_registry_leave_last_good_index(self):
        sync(self.output, download=self.download)
        original = self.output.read_bytes()
        self.files["cover.png"] = b"x" * len(self.files["cover.png"])
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            sync(self.output, download=self.download)
        self.assertEqual(self.output.read_bytes(), original)
        self.upstream["themes"] = []
        with self.assertRaisesRegex(ValueError, "empty"):
            sync(self.output, download=self.download)
        self.assertEqual(self.output.read_bytes(), original)

    def test_rejects_traversal_and_does_not_list_a_higher_runtime_version(self):
        self.entry["subpath"] = "../example"
        with self.assertRaisesRegex(ValueError, "source"):
            sync(self.output, download=self.download)
        self.entry["subpath"] = "themes/example"
        self.entry["minAppVersion"] = "1.8.0"
        with self.assertRaisesRegex(ValueError, "no compatible themes"):
            sync(self.output, download=self.download)
        self.assertFalse(self.output.exists())

    def test_accepts_only_the_verified_six_stars_alive_source(self):
        entry = {
            "installId": "hot.dowevip.sixstars_alive",
            "repo": "https://github.com/dowevip/NinebotDash-Theme-SixStarsAlive",
            "version": "1.1.0",
            "minAppVersion": "1.7.1",
            "entryFile": "SixStarsAliveTheme.swift",
            "files": [{"path": "SixStarsAliveTheme.swift", "sha256": SIX_STARS_ALIVE_SOURCE}],
        }
        self.assertTrue(is_verified_six_stars_alive(entry))
        self.assertFalse(is_verified_six_stars_alive({**entry, "version": "1.1.1"}))
        self.assertFalse(is_verified_six_stars_alive({**entry, "minAppVersion": "1.8.0"}))
        self.assertFalse(is_verified_six_stars_alive({**entry, "repo": "https://github.com/other/theme"}))
        changed = [{**entry["files"][0], "sha256": "a" * 64}]
        self.assertFalse(is_verified_six_stars_alive({**entry, "files": changed}))

    def test_upstream_sync_keeps_pinned_dashx_theme_entries(self):
        local = {
            **self.entry, "repo": f"https://github.com/{DESTINATION}",
            "subpath": "theme-store/flux/example",
        }
        local["installId"] = "hot.huajiaoshu520.example"

        def download(url, limit):
            if "/theme-store/flux/example/" in url:
                return self.files[url.split("/")[-1]]
            return self.download(url, limit)

        sync(self.output, download=download, local_entries=[local])
        first = json.loads(self.output.read_bytes())
        self.assertEqual([row["installId"] for row in first["themes"]], [
            local["installId"], self.entry["installId"],
        ])
        self.upstream["themes"] = [{**self.entry, "subtitle": "Upstream description updated"}]
        sync(self.output, download=download)
        refreshed = json.loads(self.output.read_bytes())
        self.assertEqual(refreshed["themes"][0], first["themes"][0])
        self.assertEqual(refreshed["themes"][1]["subtitle"], "Upstream description updated")

    def test_preserves_reviewed_author_release_until_registry_catches_up(self):
        manifest = {**self.manifest, "version": "1.0.10"}
        files = {**self.files, "theme.json": json.dumps(manifest).encode()}
        pinned = {
            **self.entry,
            "version": manifest["version"],
            "commitSha": "a" * 40,
            "preferAuthorRelease": True,
            "previewPath": None,
            "packageSizeBytes": sum(map(len, files.values())),
            "files": [
                {"path": name, "size": len(data), "sha256": sha256(data).hexdigest()}
                for name, data in files.items()
            ],
        }

        def download(url, limit):
            if f"/{'a' * 40}/" in url:
                return files[url.split("/")[-1]]
            return self.download(url, limit)

        sync(self.output, download=self.download)
        catalog = json.loads(self.output.read_bytes())
        catalog["themes"] = [pinned]
        self.output.write_text(json.dumps(catalog))

        sync(self.output, download=download)
        self.assertEqual(json.loads(self.output.read_bytes())["themes"], [pinned])

        self.upstream["themes"] = [{key: value for key, value in pinned.items() if key != "preferAuthorRelease"}]
        sync(self.output, download=download)
        self.assertNotIn("preferAuthorRelease", json.loads(self.output.read_bytes())["themes"][0])

    def test_published_registry_declares_every_runtime_capability(self):
        folder = self.output.parent / "example"
        folder.mkdir(parents=True)
        manifest = {
            **self.manifest, "name": "Example", "shortTag": "", "subtitle": "", "description": "",
            "author": "Example author", "appearance": "dark", "brands": ["all"], "screens": ["all"],
            "tags": [], "capabilities": {"continuousDynamic": True, "navigation": False},
        }
        (folder / "theme.json").write_text(json.dumps(manifest))
        (folder / manifest["entryFile"]).write_bytes(self.files[manifest["entryFile"]])
        row = package(folder, self.output.parent / "archives", revision="f" * 40)
        self.assertEqual(row["capabilities"], {
            "reactive": True, "navigation": False, "mapBackdrop": True, "continuousDynamic": True,
            "fullScreenMap": False, "requiresNinebotBLE": False, "usesGear": False,
            "nitroOpaqueTakeover": False, "customWallpaper": False,
        })

    def test_local_release_only_repins_packages_with_changes(self):
        earlier = self.entry
        new_commit = "a" * 40
        unchanged = {**earlier, "commitSha": new_commit}
        changed = {**unchanged, "version": "1.0.1"}
        self.assertEqual(reuse_unchanged_revisions([unchanged], [earlier]), [earlier])
        self.assertEqual(reuse_unchanged_revisions([changed], [earlier]), [changed])
