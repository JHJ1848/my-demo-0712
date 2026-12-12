"""Build the current-user Windows setup from an already exported Godot game."""
import base64
import hashlib
from pathlib import Path
import subprocess


ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "output/release-010"
GAME = OUT / "game"
NAME = "PlanarBuilder-0.1.0-Windows-x64-Setup.exe"
NSIS = "nsis-3.0.4.1"
# Pinned by electron-builder v24.13.3 packages/app-builder-lib/src/targets/nsis/nsisUtil.ts.
SHA512 = "VKMiizYdmNdJOWpRGz4trl4lD++BvYP2irAXpMilheUP0pc93iKlWAoP843Vlraj8YG19CVn0j+dCo/hURz9+Q=="


def compiler():
    archive = OUT / (NSIS + ".7z")
    if not archive.exists():
        url = f"https://github.com/electron-userland/electron-builder-binaries/releases/download/{NSIS}/{archive.name}"
        subprocess.run(["curl.exe", "-fsSL", "--max-time", "120", url, "-o", archive], check=True)
    if hashlib.sha512(archive.read_bytes()).digest() != base64.b64decode(SHA512):
        raise SystemExit(f"NSIS checksum mismatch: {archive}")
    directory = OUT / NSIS
    directory.mkdir(exist_ok=True)
    subprocess.run(["tar.exe", "-xf", archive, "-C", directory], check=True)
    return directory / "Bin/makensis.exe"


def main():
    exe = GAME / "PlanarBuilder.exe"
    pack = GAME / "PlanarBuilder.pck"
    with exe.open("rb") as stream:
        stream.seek(60)
        stream.seek(int.from_bytes(stream.read(4), "little"))
        if stream.read(6) != b"PE\0\0\x64\x86":
            raise SystemExit("Expected an AMD64 Windows executable.")
    with pack.open("rb") as stream:
        if stream.read(4) != b"GDPC":
            raise SystemExit("Expected a Godot resource pack.")
    # An export of scripts alone can still have a valid GDPC header.
    videos = sum(p.stat().st_size for p in (ROOT / "assets/video").rglob("*.ogv"))
    if pack.stat().st_size < videos:
        raise SystemExit("PCK smaller than the scene videos. Check the resource export first.")
    if set(GAME.iterdir()) != {exe, pack}:
        raise SystemExit("Unexpected game files. Review the installer file list before packaging.")
    temp = OUT / ("pending-" + NAME)
    script = Path(__file__).with_name("installer.nsi")
    subprocess.run([compiler(), "/V2", "/INPUTCHARSET", "UTF8", f"/DGAME={GAME}",
                    f"/DSETUP={temp}", script], check=True)
    final = temp.replace(OUT / NAME)
    print(f"{final} ({final.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
