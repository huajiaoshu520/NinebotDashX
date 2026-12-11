#!/usr/bin/env python3
"""Package DashX-owned Flux themes and register immutable releases in the market."""

from __future__ import annotations

import argparse
from hashlib import sha256
import json
from pathlib import Path
import subprocess
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

try:
    from .sync_dash_hot_registry import DESTINATION, INDEX, INSTALL_ID, LOCAL_THEMES, sync, valid_path
except ImportError:
    from sync_dash_hot_registry import DESTINATION, INDEX, INSTALL_ID, LOCAL_THEMES, sync, valid_path


def registry_capabilities(flags: dict[str, bool]) -> dict[str, bool]:
    # Registry decoding requires all nine fields. A package manifest can omit defaults.
    defaults = {
        "reactive": True, "navigation": True, "mapBackdrop": True,
        "continuousDynamic": False, "fullScreenMap": False, "requiresNinebotBLE": False,
        "usesGear": False, "nitroOpaqueTakeover": False, "customWallpaper": False,
    }
    return {key: flags.get(key, value) for key, value in defaults.items()}


def reuse_unchanged_revisions(entries: list[dict], published: list[dict]) -> list[dict]:
    previous_by_id = {entry["installId"]: entry for entry in published}
    resolved = []
    for entry in entries:
        previous = previous_by_id.get(entry["installId"])
        if previous and previous.get("commitSha") and {**previous, "commitSha": entry["commitSha"]} == entry:
            resolved.append(previous)
        else:
            resolved.append(entry)
    return resolved


def package(directory: Path, output: Path, revision: str | None) -> dict:
    manifest = json.loads((directory / "theme.json").read_bytes())
    key = f"hot.{DESTINATION.split('/')[0]}.{manifest['id']}"
    if not INSTALL_ID.fullmatch(key):
        raise ValueError(f"Invalid Flux install ID: {key}")

    names = {"theme.json", manifest["entryFile"], *manifest.get("assets", [])}
    if manifest.get("preview"):
        names.add(manifest["preview"])
    names.update(name for name in ("LICENSE", "NOTICE", "OFL.txt") if (directory / name).is_file())
    if not all(valid_path(name) for name in names):
        raise ValueError(f"{key}: unsafe package path")
    data = {name: (directory / name).read_bytes() for name in sorted(names)}
    output.mkdir(parents=True, exist_ok=True)
    archive_path = output / f"{manifest['id']}.ndtheme"
    with ZipFile(archive_path, "w") as archive:
        for name, content in data.items():
            item = ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            item.create_system = 3
            item.external_attr = 0o100644 << 16
            item.compress_type = ZIP_DEFLATED
            archive.writestr(item, content)
    return {
        **{field: manifest[field] for field in (
            "id", "name", "shortTag", "subtitle", "description", "author", "license", "version",
            "appearance", "brands", "screens", "tags", "entryFile", "entry",
        )},
        "capabilities": registry_capabilities(manifest.get("capabilities", {})),
        "installId": key,
        "authorUrl": manifest.get("authorUrl"),
        "minAppVersion": manifest.get("minAppVersion"),
        "nitroEntry": manifest.get("nitroEntry"),
        "repo": f"https://github.com/{DESTINATION}",
        "subpath": (LOCAL_THEMES / directory.name).as_posix(),
        "mirrors": [],
        "ref": "main",
        "commitSha": revision or "",
        "previewPath": None,
        "packageSizeBytes": sum(map(len, data.values())),
        "files": [{"path": name, "sha256": sha256(content).hexdigest(), "size": len(content)}
                  for name, content in data.items()],
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=LOCAL_THEMES)
    parser.add_argument("--output", type=Path, required=True, help="Directory for the .ndtheme archives")
    parser.add_argument("--register", metavar="REVISION", help="Publish a local catalog for this committed package revision")
    args = parser.parse_args()
    revision = None
    if args.register:
        if args.source != LOCAL_THEMES:
            parser.error(f"--register uses packages tracked at {LOCAL_THEMES}")
        revision = subprocess.check_output(["git", "rev-parse", "--verify", f"{args.register}^{{commit}}"], text=True).strip()
        subprocess.run(["git", "diff", "--exit-code", revision, "--", str(LOCAL_THEMES)], check=True)
    directories = sorted(path.parent for path in args.source.glob("*/theme.json"))
    if not directories:
        parser.error(f"No Flux packages under {args.source}")
    entries = [package(path, args.output, revision) for path in directories]
    if len({entry["installId"] for entry in entries}) != len(entries):
        parser.error("Duplicate Flux hot-theme install ID")
    if revision:
        if INDEX.is_file():
            published = json.loads(INDEX.read_bytes())["themes"]
            entries = reuse_unchanged_revisions(entries, published)
        sync(local_entries=entries)
    print(f"Packaged {len(entries)} Flux hot themes.")


if __name__ == "__main__":
    main()
