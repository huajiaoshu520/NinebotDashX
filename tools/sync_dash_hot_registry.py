#!/usr/bin/env python3
"""Sync Dash hot themes and prepare ride-clock adaptations for NinebotDashX."""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
import json
from pathlib import Path
import re
import subprocess
from tempfile import NamedTemporaryFile
from time import sleep
from urllib.error import HTTPError, URLError
from urllib.parse import quote, unquote
from urllib.request import urlopen

try:
    from .flux_ride_clock import UnsupportedWallClock, transform_ride_clock
except ImportError:
    from flux_ride_clock import UnsupportedWallClock, transform_ride_clock


RAW_GITHUB = "https://raw.githubusercontent.com/"
UPSTREAM = "zyfzsi/NinebotDash-Themes"
DESTINATION = "huajiaoshu520/NinebotDashX"
INDEX = Path("dist/index.v1.json")
LOCAL_THEMES = Path("theme-store/flux")
ADAPTED_THEMES = Path("theme-store/flux-clock")
DESTINATION_URL = f"https://github.com/{DESTINATION}"
REDISTRIBUTABLE_ASSET_LICENSES = {"CC0-1.0", "CC-BY-4.0", "CC-BY-SA-4.0"}
GPL_LICENSES = {"GPL-3.0-only", "GPL-3.0-or-later"}
OTHER_CODE_LICENSES = {"MIT", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause"}
MAX_INDEX = 4 * 1024 * 1024
MAX_THEME = 25 * 1024 * 1024
MAX_FILE = 2 * 1024 * 1024
MAX_SOURCE = 1_572_864
GITHUB_REPO = re.compile(r"https://github\.com/([A-Za-z0-9-]+/[A-Za-z0-9_.-]+)")
INSTALL_ID = re.compile(r"hot\.[a-z0-9_-]{1,24}\.([a-z][a-z0-9_]{1,31})")
VERSION = re.compile(r"(\d+)\.(\d+)\.(\d+)")
SIX_STARS_ALIVE_SOURCE = "3987e204b567bbd451855ac6e9bd3f0254aebaa8b83bcea8968976f802883086"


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
        char in "\\:" or ord(char) < 32 for char in value
    )


def is_verified_six_stars_alive(entry: dict) -> bool:
    return (
        entry.get("installId") == "hot.dowevip.sixstars_alive"
        and entry.get("repo") == "https://github.com/dowevip/NinebotDash-Theme-SixStarsAlive"
        and entry.get("version") == "1.1.0"
        and entry.get("minAppVersion") == "1.7.1"
        and any(
            row.get("path") == entry.get("entryFile") and row.get("sha256") == SIX_STARS_ALIVE_SOURCE
            for row in entry.get("files", [])
        )
    )


def download_entry(entry: dict, download) -> dict[str, bytes] | None:
    key = entry["installId"]
    identity = INSTALL_ID.fullmatch(key)
    repo = GITHUB_REPO.fullmatch(entry["repo"])
    commit = entry["commitSha"]
    subpath = entry["subpath"]
    if (not identity or identity[1] != entry["id"] or not repo
            or not re.fullmatch(r"[0-9a-f]{40}", commit)
            or subpath and not valid_path(subpath)):
        raise ValueError(f"{key}: invalid theme identity or pinned source")

    # The original SIX STARS ALIVE 1.1.0 source was verified on both DashX runtimes.
    minimum = entry.get("minAppVersion")
    if minimum:
        version = VERSION.fullmatch(minimum)
        if not version:
            raise ValueError(f"{key}: invalid minimum runtime version")
        if tuple(map(int, version.groups())) > (1, 7, 0) and not is_verified_six_stars_alive(entry):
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
        files[path] = data
    manifest = json.loads(files["theme.json"])
    if manifest["schemaVersion"] != 1 or any(
        manifest.get(field) != entry.get(field)
        for field in ("id", "version", "license", "entryFile", "entry", "nitroEntry", "minAppVersion")
    ):
        raise ValueError(f"{key}: source manifest does not match the registry")

    return files


def verified_registry_row(entry: dict, source: str) -> dict:
    clock = "duration via DashX" if re.search(r"\bsnapshotClockText\s*\(|\.formattedDuration\b", source) else "no standard clock slot"
    print(f"Verified {entry['installId']} {entry['version']} ({clock})")
    # The preview path is local to the upstream registry. The package keeps its original preview.
    return {**entry, "previewPath": None}


def verify_entry(entry: dict, download) -> dict | None:
    files = download_entry(entry, download)
    if files is None:
        return None
    source = files[entry["entryFile"]].decode("utf-8")
    if transform_ride_clock(source) != source:
        raise ValueError(f"{entry['installId']}: published code still requires ride-clock conversion")
    return verified_registry_row(entry, source)


def build_adapted_theme(entry: dict, files: dict[str, bytes], source: str) -> tuple[dict, dict[str, bytes]]:
    manifest = json.loads(files["theme.json"])
    code_license = manifest["license"]
    if code_license not in GPL_LICENSES and (code_license not in OTHER_CODE_LICENSES or "LICENSE" not in files):
        raise UnsupportedWallClock("the package has no supported redistribution license")

    # A code license does not cover third-party artwork distributed with a theme.
    image_extensions = {".png", ".jpg", ".jpeg", ".webp"}
    packaged_images = {path for path in files if Path(path).suffix.lower() in image_extensions}
    preview = manifest.get("preview")
    if preview and preview in files and preview not in packaged_images:
        raise UnsupportedWallClock("the preview is not an image")
    assets = set(manifest.get("assets", [])) | (packaged_images - {preview})
    if assets:
        if manifest.get("assetsLicense") not in REDISTRIBUTABLE_ASSET_LICENSES:
            raise UnsupportedWallClock("the theme assets have no declared redistribution license")
    legal_names = {"LICENSE", "LICENSE.txt", "LICENSE.md", "NOTICE", "NOTICE.txt", "NOTICE.md", "OFL.txt"}
    package_files = {"theme.json", entry["entryFile"]} | assets | legal_names | {preview}
    if set(files) - package_files:
        raise UnsupportedWallClock("the package contains undeclared files")

    # Rendered screenshots may include artwork outside the package's code license.
    # The optional screenshot is separate from the instrument's live assets.
    manifest.pop("preview", None)
    if preview and preview not in assets:
        files.pop(preview, None)
    manifest.setdefault("sourceUrl", entry["repo"])
    files["theme.json"] = json_bytes(manifest)
    swift_path = entry["entryFile"]
    repository_path = "/".join(part for part in (entry["subpath"], swift_path) if part)
    origin = entry["repo"] + "/blob/" + quote(entry["ref"], safe="") + "/" + quote(repository_path)
    original_digest = sha256(files[swift_path]).hexdigest()
    files[swift_path] = (
        "// DashX ride-clock adaptation, introduced 2026-12-11. Displays ride duration.\n"
        f"// Original source: {origin}\n"
        f"// Original source SHA-256: {original_digest}\n" + source
    ).encode()
    if "LICENSE" not in files:
        licenses = Path(__file__).resolve().parents[1] / "LICENSES"
        files["LICENSE"] = (licenses / "NinebotDash-GPL-3.0.txt").read_bytes()
    if (len(files) > 64 or any(
        len(data) > (MAX_SOURCE if path.endswith(".swift") else MAX_FILE) for path, data in files.items()
    ) or sum(map(len, files.values())) > MAX_THEME):
        raise UnsupportedWallClock("the adapted package exceeds the download budget")
    if any(any(part.startswith(".") for part in path.split("/")) for path in files):
        raise UnsupportedWallClock("the adapted package contains a hidden path")

    digests = [
        {"path": path, "sha256": sha256(data).hexdigest(), "size": len(data)}
        for path, data in sorted(files.items())
    ]
    digest = sha256(json_bytes(digests)).hexdigest()
    row = {
        **entry,
        "repo": DESTINATION_URL,
        "subpath": (ADAPTED_THEMES / entry["installId"] / digest).as_posix(),
        "ref": "main",
        "commitSha": "",
        "mirrors": [],
        "previewPath": None,
        "packageSizeBytes": sum(file["size"] for file in digests),
        "files": digests,
    }
    return row, files


def prepare_upstream_entry(entry: dict, download, previous: dict | None, adapted_root: Path | None) -> dict | None:
    # A reviewed author release can reach DashX before Dash regenerates its index.
    # Keep that exact package until the upstream index reaches the same or a newer version.
    if previous and previous.get("preferAuthorRelease") is True and all(
        previous.get(key) == entry.get(key) for key in ("repo", "subpath")
    ):
        pinned_version = VERSION.fullmatch(previous["version"])
        upstream_version = VERSION.fullmatch(entry["version"])
        if pinned_version and upstream_version and (
            tuple(map(int, pinned_version.groups())) > tuple(map(int, upstream_version.groups()))
        ):
            return verify_entry(previous, download)

    files = download_entry(entry, download)
    if files is None:
        if previous and is_verified_six_stars_alive(previous):
            return verify_entry(previous, download)
        return None
    source = files[entry["entryFile"]].decode("utf-8")
    try:
        adapted = transform_ride_clock(source)
        if adapted == source:
            return verified_registry_row(entry, source)
        row, adapted_files = build_adapted_theme(entry, files, adapted)
        if previous and {**previous, "commitSha": ""} == row:
            return verify_entry(previous, download)
        if adapted_root is None:
            raise UnsupportedWallClock("pending the next theme-sync workflow")
    except UnsupportedWallClock as error:
        print(f"Deferred {entry['installId']} {entry['version']}: {error}")
        return previous

    relative = Path(row["subpath"]).relative_to(ADAPTED_THEMES)
    for path, content in adapted_files.items():
        target = adapted_root / relative / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(content)
    print(f"Prepared {entry['installId']} {entry['version']} with ride duration")
    return row


def json_bytes(value) -> bytes:
    return (json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode()


def write_catalog(catalog: dict, output: Path) -> None:
    output.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(mode="wb", dir=output.parent, delete=False) as staged:
        staged.write(json_bytes(catalog))
    Path(staged.name).replace(output)


def publish_catalog(catalog: dict, output: Path) -> None:
    existing = json.loads(output.read_bytes()) if output.is_file() else {}
    if existing.get("themes") == catalog["themes"] and existing.get("registryRepo") == DESTINATION:
        print(f"Registry unchanged ({len(catalog['themes'])} themes).")
        return
    write_catalog(catalog, output)
    print(f"Published {len(catalog['themes'])} verified Flux hot themes.")


def sync(
    output: Path = INDEX, *, download=fetch, local_entries: list[dict] | None = None,
    prepare: Path | None = None, adapted_root: Path = ADAPTED_THEMES,
) -> None:
    url = RAW_GITHUB + f"{UPSTREAM}/registry-dist/{INDEX.as_posix()}"
    upstream = json.loads(download(url, MAX_INDEX))
    rows = upstream["themes"]
    if upstream["schemaVersion"] != 1 or upstream["registryRepo"] != UPSTREAM or not rows:
        raise ValueError("Invalid or empty Dash hot-theme registry")
    existing = json.loads(output.read_bytes()) if output.is_file() else {}
    if local_entries is None:
        local_entries = [
            row for row in existing.get("themes", [])
            if row["repo"] == DESTINATION_URL
            and row["subpath"].startswith(f"{LOCAL_THEMES.as_posix()}/")
        ]
    install_ids = [entry["installId"] for entry in local_entries + rows]
    if len(set(install_ids)) != len(install_ids):
        raise ValueError("Duplicate hot-theme install ID")

    previous = {row["installId"]: row for row in existing.get("themes", [])}
    with ThreadPoolExecutor(max_workers=6) as executor:
        local = executor.map(lambda row: verify_entry(row, download), local_entries)
        synced = executor.map(lambda row: prepare_upstream_entry(
            row, download, previous.get(row["installId"]), adapted_root if prepare else None
        ), rows)
        themes = [row for row in [*local, *synced] if row is not None]
    catalog = {**upstream, "registryRepo": DESTINATION, "themes": themes}
    if not catalog["themes"]:
        raise ValueError("Dash registry has no compatible themes")
    if prepare:
        write_catalog(catalog, prepare)
    else:
        publish_catalog(catalog, output)


def finalize_clock_catalog(plan: Path, output: Path, revision: str, read_committed) -> None:
    if not re.fullmatch(r"[0-9a-f]{40}", revision):
        raise ValueError("expected a full Git commit for adapted packages")
    catalog = json.loads(plan.read_bytes())
    for entry in catalog["themes"]:
        if entry["commitSha"]:
            continue
        subpath = entry["subpath"]
        if entry["repo"] != DESTINATION_URL or not subpath.startswith(ADAPTED_THEMES.as_posix() + "/"):
            raise ValueError(f"{entry['installId']}: unexpected location for adapted package")
        entry["commitSha"] = revision
        prefix = RAW_GITHUB + f"{DESTINATION}/{revision}/"

        def download_committed(url: str, limit: int) -> bytes:
            if not url.startswith(prefix):
                raise ValueError("unexpected adapted package URL")
            return read_committed(revision, unquote(url.removeprefix(prefix)))

        verify_entry(entry, download_committed)
    publish_catalog(catalog, output)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--prepare", type=Path, help="stage adapted packages and write a registry plan")
    modes.add_argument("--finish", type=Path, help="verify committed adapted files and publish the local index")
    args = parser.parse_args()
    try:
        if args.finish:
            revision = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
            finalize_clock_catalog(args.finish, INDEX, revision, lambda sha, path: subprocess.check_output(
                ["git", "show", f"{sha}:{path}"]
            ))
        else:
            sync(prepare=args.prepare)
    except (KeyError, OSError, TypeError, ValueError, subprocess.CalledProcessError) as error:
        raise SystemExit(f"Dash hot-theme sync failed: {error}") from error
