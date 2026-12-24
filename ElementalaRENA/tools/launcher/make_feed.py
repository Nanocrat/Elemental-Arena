"""Packs a built game folder for the launcher: <name>.gz per file plus manifest.json.
Usage: python tools/launcher/make_feed.py <game folder> <version number> <out folder> <launcher exe> <title> <note> [<note> ...]"""
import gzip
import hashlib
import json
import sys
from pathlib import Path

FILES = ["ElementalArena.exe", "ElementalArena.pck", "HOW_TO_PLAY_ONLINE.txt"]


def make_feed(game: Path, version: int, out: Path, title: str, notes: list[str], launcher: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    (out / "version.txt").write_text(str(version), encoding="ascii")
    entries = []
    for path in [game / name for name in FILES] + [out / "version.txt", launcher]:
        packed = out / f"{path.name}.gz"
        data = path.read_bytes()
        packed.write_bytes(gzip.compress(data, 6, mtime=0))
        digest = hashlib.sha256(data).hexdigest()
        entries.append({"name": path.name, "size": len(data), "sha256": digest, "download_size": packed.stat().st_size})
    (out / "version.txt").unlink()
    manifest = {"version": str(version), "title": title, "notes": "\n".join(f"\u2022 {note}" for note in notes), "launcher": entries.pop(), "files": entries}
    (out / "manifest.json").write_text(json.dumps(manifest, indent=1), encoding="utf-8")


if __name__ == "__main__":
    if len(sys.argv) < 7:
        sys.exit(__doc__)
    make_feed(Path(sys.argv[1]), int(sys.argv[2]), Path(sys.argv[3]), sys.argv[5], sys.argv[6:], Path(sys.argv[4]))
