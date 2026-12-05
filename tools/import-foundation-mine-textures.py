#!/usr/bin/env python3
"""Import selected world textures and cards with scoped mipmap settings."""

import argparse
import re
import shutil
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory


ROOT = Path(__file__).resolve().parents[1]
MINE_DIR = Path("assets/processed/mine/foundation")
TEXTURES = ("stone-mine.png", "iron-mine.png", "coal-mine.png")
RUN_DIR = Path("assets/processed/main/role_anim")
RUN_SHEETS = ("male-worker-run-8way.png", "female-worker-run-8way.png")
DEFAULT_GODOT = Path(
    "C:/Dev/etc/Godot_v4.7.1-rc1_mono_win64/Godot_v4.7.1-rc1_mono_win64_console.exe"
)
TEXTURE_REMAP = re.compile(r'^path="res://\.godot/imported/([^/"\n]+\.ctex)"$', re.MULTILINE)
TEXTURE_UID = re.compile(r'^uid="[^"\n]+"$', re.MULTILINE)
IMPORT_PROJECT = """config_version=5

[rendering]
renderer/rendering_method="gl_compatibility"

[importer_defaults]
texture={"mipmaps/generate": true}
"""


def import_textures(godot: Path, asset_dir: Path = MINE_DIR, textures=TEXTURES, mipmaps=True) -> None:
    """Apply import defaults only to the selected PNGs."""
    cache = ROOT / ".godot/imported"
    cache.mkdir(parents=True, exist_ok=True)
    # The same res:// paths produce the same cache names. Staging inside .godot
    # also lets each completed import file replace its target on the same volume.
    with TemporaryDirectory(prefix="foundation-mine-import-", dir=cache.parent) as temporary:
        stage = Path(temporary)
        source_dir = ROOT / asset_dir
        staged_dir = stage / asset_dir
        staged_dir.mkdir(parents=True)
        for name in textures:
            shutil.copyfile(source_dir / name, staged_dir / name)
        setting = str(mipmaps).lower()
        (stage / "project.godot").write_text(IMPORT_PROJECT.replace(": true", ": " + setting), encoding="utf-8")
        subprocess.run([str(godot), "--headless", "--path", str(stage), "--import"], check=True, timeout=120)

        cache_files = []
        sidecars = []
        for name in textures:
            if (source_dir / name).read_bytes() != (staged_dir / name).read_bytes():
                raise RuntimeError(f"{name} changed during import. Run the command again.")
            sidecar = staged_dir / f"{name}.import"
            options = sidecar.read_text(encoding="utf-8")
            remap = TEXTURE_REMAP.search(options)
            if remap is None or f"mipmaps/generate={setting}" not in options.splitlines():
                raise RuntimeError(f"Unexpected import settings for {name}.")
            texture = stage / ".godot/imported" / remap.group(1)
            checksum = texture.with_suffix(".md5")
            if not texture.is_file() or not checksum.is_file():
                raise RuntimeError(f"Godot did not produce the texture cache for {name}.")
            cache_files.extend((texture, checksum))

            target = source_dir / sidecar.name
            if target.is_file():
                uid = TEXTURE_UID.search(target.read_text(encoding="utf-8"))
                if uid:
                    # Keep any existing Godot resource reference to this texture valid.
                    sidecar.write_text(TEXTURE_UID.sub(uid.group(), options), encoding="utf-8")
            sidecars.append(sidecar)

        for artifact in cache_files:
            artifact.replace(cache / artifact.name)
        for sidecar in sidecars:
            sidecar.replace(source_dir / sidecar.name)
            print(f"Imported res://{asset_dir.as_posix()}/{sidecar.stem} mipmaps={setting}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, default=DEFAULT_GODOT, help="Godot console executable")
    parser.add_argument("--worker-run", action="store_true", help="Import only the male and female running sheets")
    parser.add_argument("--building-views", action="store_true", help="Import oriented buildings, motion sheets and cards")
    args = parser.parse_args()
    if args.worker_run:
        import_textures(args.godot.resolve(), RUN_DIR, RUN_SHEETS)
    elif args.building_views:
        for directory, patterns, mipmaps in [
            (MINE_DIR, ["*-mine*.png"], True),
            (Path("assets/processed/main/building"), ["item-001*.png", "lumberjack*.png"], True),
            (Path("assets/ui/processed/build-tray"), ["building-1[03]-*.png"], False),
        ]:
            names = sorted(p.name for pattern in patterns for p in (ROOT / directory).glob(pattern))
            import_textures(args.godot.resolve(), directory, names, mipmaps)
    else:
        import_textures(args.godot.resolve())
