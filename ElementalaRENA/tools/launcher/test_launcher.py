"""Checks the launcher's install/update rules against a local feed with small stand-in files.
Usage: python tools/launcher/test_launcher.py   (after tools/launcher/build.sh)"""
import functools
import json
import shutil
import subprocess
import tempfile
import threading
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from make_feed import make_feed

EXE = Path(__file__).resolve().parents[2] / "build/ElementalArenaLauncher.exe"
requests: list[str] = []


class Handler(SimpleHTTPRequestHandler):
    def log_message(self, *_args) -> None:
        requests.append(self.path)


def main(tmp: Path) -> None:
    source, feed, root = tmp / "source", tmp / "feed", tmp / "install"
    source.mkdir()
    feed.mkdir()
    server = ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Handler, directory=str(feed)))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    url = f"http://127.0.0.1:{server.server_port}"

    def publish(version: int, pck: bytes) -> None:
        (source / "ElementalArena.exe").write_bytes(b"engine" * 1000)
        (source / "ElementalArena.pck").write_bytes(pck)
        (source / "HOW_TO_PLAY_ONLINE.txt").write_bytes(b"help")
        make_feed(source, version, feed, [f"note {version}"])

    def update(address: str = url) -> tuple[int, str]:
        requests.clear()
        done = subprocess.run([EXE, "--headless", "--feed", address, "--dir", root], capture_output=True, text=True, timeout=30)
        return done.returncode, done.stderr

    def game(name: str) -> bytes:
        return (root / "game" / name).read_bytes()

    def check(ok: bool, what: str) -> None:
        print("ok  " if ok else "FAIL", what)
        assert ok, what

    code, message = update()
    check(code == 1 and "No version" in message, "nothing published yet: says so")
    publish(1, b"one" * 5000)
    check(update()[0] == 0 and game("ElementalArena.pck") == b"one" * 5000 and game("version.txt") == b"1", "first install")
    check(update()[0] == 0 and requests == ["/manifest.json"], "up to date: nothing downloaded")

    publish(2, b"two" * 5000)
    check(update()[0] == 0 and game("ElementalArena.pck") == b"two" * 5000 and game("version.txt") == b"2", "update installs the new files")
    check("/ElementalArena.exe.gz" not in requests, "the unchanged engine isn't downloaded again")

    check(update("http://127.0.0.1:1")[0] == 1 and game("version.txt") == b"2", "offline: fails, the installed game stays")

    publish(3, b"333" * 5000)
    good = (feed / "ElementalArena.pck.gz").read_bytes()
    for bad, what in [(good[: len(good) // 2], "a cut-off download"), (b"junk", "a damaged download")]:
        (feed / "ElementalArena.pck.gz").write_bytes(bad)
        check(update()[0] == 1 and game("ElementalArena.pck") == b"two" * 5000 and game("version.txt") == b"2", f"{what} leaves version 2 playable")
    (feed / "ElementalArena.pck.gz").write_bytes(good)

    shutil.copy(EXE, root / "game/ElementalArena.exe")   # a running game: Windows locks its exe
    running = subprocess.Popen([root / "game/ElementalArena.exe", "--headless", "--feed", "http://10.255.255.1", "--dir", tmp / "other"])
    code, message = update()
    running.kill()
    running.wait()
    check(code == 1 and "still running" in message and game("version.txt") == b"2", "game running: asks to close it, changes nothing")
    (root / "game/version.txt").unlink()   # as if the swap was cut off half way
    check(update()[0] == 0 and game("version.txt") == b"3" and game("ElementalArena.pck") == b"333" * 5000, "a cut-off swap is finished on the next start")
    check(not (root / "staging").exists(), "no leftovers")

    (root / "installed.json").write_text("{broken")
    check(update()[0] == 0 and json.loads((root / "installed.json").read_text(encoding="utf-8"))["version"] == "3", "a broken install record is repaired")

    manifest = json.loads((feed / "manifest.json").read_text(encoding="utf-8"))
    for name in ["../evil.exe", "C:\\evil.exe", "a/b.txt", "evil.dll"]:
        manifest["files"][1]["name"] = name
        (feed / "manifest.json").write_text(json.dumps(manifest))
        check(update()[0] == 1 and len(requests) == 1, f"refuses the unsafe name {name}")
    server.shutdown()
    print("Launcher tests passed.")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        main(Path(folder))
