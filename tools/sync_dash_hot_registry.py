#!/usr/bin/env python3
"""Publish the Dash hot-theme registry for NinebotDashX without copying its assets."""

from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
import json
from pathlib import Path
import re
from tempfile import NamedTemporaryFile
from time import sleep
from urllib.error import HTTPError, URLError
from urllib.parse import quote
from urllib.request import urlopen


RAW_GITHUB = "https://raw.githubusercontent.com/"
UPSTREAM = "zyfzsi/NinebotDash-Themes"
DESTINATION = "huajiaoshu520/NinebotDashX"
INDEX = Path("dist/index.v1.json")
LOCAL_THEMES = Path("theme-store/flux")
MAX_INDEX = 4 * 1024 * 1024
MAX_THEME = 25 * 1024 * 1024
MAX_FILE = 2 * 1024 * 1024
MAX_SOURCE = 1_572_864
GITHUB_REPO = re.compile(r"https://github\.com/([A-Za-z0-9-]+/[A-Za-z0-9_.-]+)")
INSTALL_ID = re.compile(r"hot\.[a-z0-9_-]{1,24}\.([a-z][a-z0-9_]{1,31})")
VERSION = re.compile(r"(\d+)\.(\d+)\.(\d+)")


def fetch(url: str, limit: int) -> bytes:
    for attempt in range(3):
        try:
            with urlopen(url, timeout=20) as response:
                data = response.read(limit + 1)
            if len(data) > limit:
                raise ValueError(f"{url}: file exceeds its size limit")
            return data
        except (URLError, TimeoutError) as error:
            if attempt == 2 or isinstance(error, HTTPError) and 400 <= error.code < 500 and error.code != 429:
                raise
            sleep(attempt + 1)
    raise AssertionError("unreachable")


def valid_path(value: str) -> bool:
    return all(part not in ("", ".", "..") for part in value.split("/")) and not any(
        char in value for char in ("\\", ":", "\x00")
    )


def verify_entry(entry: dict, download) -> dict | None:
    key = entry["installId"]
    identity = INSTALL_ID.fullmatch(key)
    repo = GITHUB_REPO.fullmatch(entry["repo"])
    commit = entry["commitSha"]
    subpath = entry["subpath"]
    if (not identity or identity[1] != entry["id"] or not repo
            or not re.fullmatch(r"[0-9a-f]{40}", commit)
            or subpath and not valid_path(subpath)):
        raise ValueError(f"{key}: invalid theme identity or pinned source")

    # The two DashX interpreters implement NinebotDash hot-theme API 1.7.0.
    minimum = entry.get("minAppVersion")
    if minimum:
        version = VERSION.fullmatch(minimum)
        if not version:
            raise ValueError(f"{key}: invalid minimum runtime version")
        if tuple(map(int, version.groups())) > (1, 7, 0):
            print(f"Skipped {key}: requires runtime {minimum}")
            return None

    source_file = entry["entryFile"]
    rows = entry["files"]
    paths = {row["path"]: row for row in rows}
    if (not 0 < len(rows) <= 64 or len(paths) != len(rows)
            or not source_file.endswith(".swift") or source_file not in paths or "theme.json" not in paths):
        raise ValueError(f"{key}: missing required files or invalid file list")
    total_bytes = 0
    files = {}
    for path, row in paths.items():
        maximum = MAX_SOURCE if path.endswith(".swift") else MAX_FILE
        size = row["size"]
        digest = row["sha256"]
        if (not valid_path(path) or type(size) is not int or not 0 < size <= maximum
                or not re.fullmatch(r"[0-9a-f]{64}", digest)):
            raise ValueError(f"{key}/{path}: invalid path, size or SHA-256")
        total_bytes += size
        if total_bytes > MAX_THEME:
            raise ValueError(f"{key}: theme exceeds the download budget")

    if entry["packageSizeBytes"] != total_bytes:
        raise ValueError(f"{key}: incorrect package size")

    prefix = "/".join(filter(None, (repo[1], commit, subpath)))
    for path, row in paths.items():
        data = download(RAW_GITHUB + quote(f"{prefix}/{path}", safe="/"), row["size"])
        if len(data) != row["size"] or sha256(data).hexdigest() != row["sha256"]:
            raise ValueError(f"{key}/{path}: source file failed size or SHA-256 validation")
        if path in ("theme.json", source_file):
            files[path] = data
    manifest = json.loads(files["theme.json"])
    if manifest["schemaVersion"] != 1 or any(
        manifest.get(field) != entry.get(field)
        for field in ("id", "version", "license", "entryFile", "entry", "nitroEntry", "minAppVersion")
    ):
        raise ValueError(f"{key}: source manifest does not match the registry")

    source = files[source_file].decode("utf-8")
    if re.search(r"\b(?:DateFormatter|Calendar|ISO8601DateFormatter)\b|\bDate\s*\(", source):
        raise ValueError(f"{key}: check the clock before publishing. Use snapshotClockText for duration.")
    clock = "duration via DashX" if re.search(r"\bsnapshotClockText\s*\(", source) else "no standard clock slot"
    print(f"Verified {key} {entry['version']} ({clock})")
    # The preview path is local to the upstream registry. The package keeps its original preview.
    return {**entry, "previewPath": None}


def sync(output: Path = INDEX, *, download=fetch, local_entries: list[dict] | None = None) -> None:
    url = RAW_GITHUB + f"{UPSTREAM}/registry-dist/{INDEX.as_posix()}"
    upstream = json.loads(download(url, MAX_INDEX))
    rows = upstream["themes"]
    if upstream["schemaVersion"] != 1 or upstream["registryRepo"] != UPSTREAM or not rows:
        raise ValueError("Invalid or empty Dash hot-theme registry")
    existing = json.loads(output.read_bytes()) if output.is_file() else {}
    if local_entries is None:
        local_entries = [
            row for row in existing.get("themes", [])
            if row["repo"] == f"https://github.com/{DESTINATION}"
            and row["subpath"].startswith(f"{LOCAL_THEMES.as_posix()}/")
        ]
    rows = local_entries + rows
    install_ids = [entry["installId"] for entry in rows]
    if len(set(install_ids)) != len(install_ids):
        raise ValueError("Duplicate hot-theme install ID")

    with ThreadPoolExecutor(max_workers=6) as executor:
        verified = list(executor.map(lambda row: verify_entry(row, download), rows))
    catalog = {**upstream, "registryRepo": DESTINATION, "themes": [row for row in verified if row is not None]}
    if not catalog["themes"]:
        raise ValueError("Dash registry has no compatible themes")
    if existing.get("themes") == catalog["themes"] and existing.get("registryRepo") == DESTINATION:
        print(f"Registry unchanged ({len(catalog['themes'])} themes).")
        return

    output.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(mode="w", encoding="utf-8", dir=output.parent, delete=False) as staged:
        json.dump(catalog, staged, indent=2, ensure_ascii=False)
        staged.write("\n")
    Path(staged.name).replace(output)
    print(f"Published {len(catalog['themes'])} verified Flux hot themes.")


if __name__ == "__main__":
    try:
        sync()
    except (KeyError, OSError, TypeError, ValueError) as error:
        raise SystemExit(f"Dash hot-theme sync failed: {error}") from error
