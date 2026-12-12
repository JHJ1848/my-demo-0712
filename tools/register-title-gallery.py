"""Check the ten title posters. Only --write updates the shared asset manifest."""

import argparse
import hashlib
import json
import os
from pathlib import Path
from tempfile import NamedTemporaryFile

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "assets/processed/manifest.json"


def poster(folder: str, stem: str) -> Path:
    directory = ROOT / "assets/ui" / folder / "town-gallery"
    matches = [p for p in directory.glob(stem + ".*")
               if p.stem == stem and p.suffix.lower() in {".png", ".webp", ".jpg", ".jpeg"}]
    if len(matches) != 1:
        raise ValueError(f"Expected one {directory}/{stem} image, got {matches}")
    return matches[0]


def record(key: str, source: Path, output: Path, display: list[int], category: str) -> dict:
    with Image.open(source) as image:
        image.verify()
    with Image.open(output) as image:
        image.load()
        size = list(image.size)
    src = source.relative_to(ROOT).as_posix()
    dst = output.relative_to(ROOT).as_posix()
    return {
        "id": key, "logical_id": key, "scenario": "ui", "category": category,
        "semantic": key.removeprefix("ui.").replace(".", "-"), "source": src, "source_path": src,
        "output": dst, "runtime_path": dst, "output_size": size, "display_px": display,
        "source_sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
        "output_sha256": hashlib.sha256(output.read_bytes()).hexdigest(),
        "filter": "linear_mipmap", "mipmaps": True,
    }


def merge(items: list, entry: dict) -> None:
    # A second owner of either the ID or the runtime path must be resolved explicitly.
    key = entry["id"]
    matches = [item for item in items if key in (item.get("id"), item.get("logical_id"))
               or entry["output"] in (item.get("output"), item.get("runtime_path"))]
    if not matches:
        items.append(entry)
    elif len(matches) == 1 and matches[0].get("id") == matches[0].get("logical_id") == key:
        matches[0].update(entry)
    else:
        raise ValueError(f"Conflicting manifest entry for {key}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--with-seal", action="store_true", help="Include the loading video seal")
    args = parser.parse_args()
    original = MANIFEST.read_bytes()
    manifest = json.loads(original)
    entries = []
    for number in range(1, 11):
        stem = f"town-{number:02d}"
        entries.append(record(f"ui.title.gallery.{stem}", poster("source", stem),
                              poster("processed", stem), [1980, 1080], "screen"))
    if args.with_seal:
        entries.append(record("ui.title.town-seal", ROOT / "assets/ui/source/town-seal.png",
                              ROOT / "assets/ui/processed/town-seal.png", [136, 136], "component"))
    for entry in entries:
        merge(manifest["items"], entry)
        print(entry["id"], entry["source"], entry["output"], entry["output_size"])

    if not args.write:
        print("Dry run. Manifest unchanged.")
        return
    newline = "\r\n" if b"\r\n" in original else "\n"
    data = (json.dumps(manifest, ensure_ascii=False, indent=2) + "\n").replace("\n", newline).encode()
    if data == original:
        print("Already registered.")
        return

    # Build the entire file beside the original and refuse to overwrite a concurrent edit.
    with NamedTemporaryFile(dir=MANIFEST.parent, delete=False) as tmp:
        staged = Path(tmp.name)
    try:
        staged.write_bytes(data)
        if MANIFEST.read_bytes() != original:
            raise RuntimeError("Manifest changed during registration. Re-run against the new version.")
        os.replace(staged, MANIFEST)
    finally:
        staged.unlink(missing_ok=True)
    print(f"Registered {len(entries)} title assets.")


if __name__ == "__main__":
    main()
