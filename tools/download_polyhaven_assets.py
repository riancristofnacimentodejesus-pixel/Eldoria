#!/usr/bin/env python3
"""Download a small, reproducible set of CC0 Poly Haven glTF forest assets."""
import argparse
import hashlib
import json
import pathlib
import urllib.parse
import urllib.request

USER_AGENT = "EldoriaGameAssetPipeline/1.0 (CC0 asset download; contact via repository)"
ROOT = pathlib.Path("assets/polyhaven")


def request_json(url: str):
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=60) as response:
        return json.load(response)


def download(url: str, destination: pathlib.Path, expected_md5: str = ""):
    destination.parent.mkdir(parents=True, exist_ok=True)
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    digest = hashlib.md5()
    with urllib.request.urlopen(req, timeout=180) as response, destination.open("wb") as output:
        while True:
            chunk = response.read(1024 * 1024)
            if not chunk:
                break
            output.write(chunk)
            digest.update(chunk)
    if expected_md5 and digest.hexdigest().lower() != expected_md5.lower():
        destination.unlink(missing_ok=True)
        raise RuntimeError(f"MD5 mismatch for {destination}")
    return destination.stat().st_size


def safe_relative(path: str) -> pathlib.Path:
    decoded = urllib.parse.unquote(path).replace("\\", "/")
    result = pathlib.PurePosixPath(decoded)
    if result.is_absolute() or ".." in result.parts:
        raise ValueError(f"Unsafe dependency path from asset API: {path}")
    return pathlib.Path(*result.parts)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--assets", nargs="+", required=True)
    parser.add_argument("--resolution", default="2k", choices=["1k", "2k", "4k"])
    args = parser.parse_args()

    for slug in args.assets:
        files = request_json(f"https://api.polyhaven.com/files/{urllib.parse.quote(slug)}")
        gltf_resolutions = files.get("gltf", {})
        resolution = args.resolution
        if resolution not in gltf_resolutions:
            available = [r for r in ("2k", "1k", "4k") if r in gltf_resolutions]
            if not available:
                raise RuntimeError(f"No glTF download for Poly Haven asset {slug}")
            resolution = available[0]
        info = gltf_resolutions[resolution].get("gltf")
        if not info or not info.get("url"):
            raise RuntimeError(f"Missing glTF file URL for {slug} at {resolution}")

        destination_root = ROOT / slug
        total_bytes = 0
        main_name = pathlib.Path(urllib.parse.urlparse(info["url"]).path).name
        # Normalize the entrypoint name for the Godot scene loader. The glTF's
        # external .bin and texture URIs keep their original names and remain
        # in the same directory, so all dependencies still resolve.
        godot_entrypoint = destination_root / f"{slug}.gltf"
        total_bytes += download(info["url"], godot_entrypoint, info.get("md5", ""))
        for relative, dependency in (info.get("include") or {}).items():
            if not dependency.get("url"):
                raise RuntimeError(f"Missing dependency URL: {slug}/{relative}")
            total_bytes += download(
                dependency["url"],
                destination_root / safe_relative(relative),
                dependency.get("md5", ""),
            )

        # Godot loads the glTF as a PackedScene. Keep provenance with the source asset.
        metadata = {
            "source": f"https://polyhaven.com/a/{slug}",
            "license": "CC0 1.0",
            "format": "glTF 2.0",
            "resolution": resolution,
            "downloaded_bytes": total_bytes,\n            "source_main_filename": main_name,\n            "godot_entrypoint": f"{slug}.gltf",
        }
        (destination_root / "asset_source.json").write_text(
            json.dumps(metadata, indent=2) + "\n", encoding="utf-8"
        )
        print(f"Downloaded {slug}: {resolution}, {total_bytes:,} bytes, main={main_name}")


if __name__ == "__main__":
    main()