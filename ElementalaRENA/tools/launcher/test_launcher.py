"""Checks the launcher's install/update rules against a local feed with small stand-in files.
Usage: python tools/launcher/test_launcher.py   (after tools/launcher/build.sh)"""
import functools
import json
import shutil
import subprocess
import tempfile
import threading
import zipfile
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from make_feed import make_feed

EXE = Path(__file__).resolve().parents[2] / "build/ElementalArenaLauncher.exe"
requests: list[str] = []


class Handler(SimpleHTTPRequestHandler):
    def log_message(self, *_args) -> None:
        requests.append(self.path)


def main(tmp: Path) -> None:
    source, feed, root = tmp / "source", tmp / "feed", tmp / "install ж"   # a Windows user name can be in any alphabet
    source.mkdir()
    feed.mkdir()
    server = ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Handler, directory=str(feed)))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    url = f"http://127.0.0.1:{server.server_port}"

    def publish(version: int, pck: bytes) -> None:
        (source / "ElementalArena.exe").write_bytes(b"engine" * 1000)
        (source / "ElementalArena.pck").write_bytes(pck)
        (source / "HOW_TO_PLAY_ONLINE.txt").write_bytes(b"help")
        make_feed(source, version, feed, "Title", [f"note {version}"], EXE)

    def update(address: str = url, *options, exe: Path = EXE) -> tuple[int, str]:
        requests.clear()
        done = subprocess.run([exe, "--headless", "--feed", address, "--dir", root, *options], capture_output=True, text=True, timeout=30)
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

    (root / "game/ElementalArena.pck").write_bytes(b"3?3" * 5000)
    check(update()[0] == 0 and requests == ["/manifest.json"], "same-size damage isn't noticed on a normal start")
    check(update(url, "--repair")[0] == 0 and game("ElementalArena.pck") == b"333" * 5000, "repair fixes it")
    check(requests == ["/manifest.json", "/ElementalArena.pck.gz"], "repair downloads only the damaged file")

    mine = tmp / "my launcher.exe"
    older = EXE.read_bytes() + b"older"   # still runs; only the hash differs
    mine.write_bytes(older)
    packed = feed / "ElementalArenaLauncher.exe.gz"
    good = packed.read_bytes()
    packed.write_bytes(b"junk")
    check(update(exe=mine)[0] == 0 and mine.read_bytes() == older and requests[-1] == "/ElementalArenaLauncher.exe.gz", "a damaged launcher update keeps the old launcher")
    check(not list(tmp.glob("*.new")), "and leaves nothing behind")
    packed.write_bytes(good)
    shutil.rmtree(root)
    check(update(exe=mine)[0] == 0 and mine.read_bytes() == EXE.read_bytes(), "an older launcher replaces itself")
    check(game("version.txt") == b"3" and requests.count("/manifest.json") == 2, "then restarts and installs the game")
    check(update(exe=mine)[0] == 0 and requests == ["/manifest.json"] and not list(tmp.glob("*.old")), "the next start is clean")

    logs, desktop = tmp / "logs", tmp / "desktop"
    desktop.mkdir()
    check(update(url, "--report", "--logs", logs, "--desktop", desktop)[0] == 0, "a report works before the game ever ran")
    next(desktop.glob("*.zip")).unlink()
    logs.mkdir()
    (logs / "godot.log").write_text("boom")
    with (logs / "godot.log").open("a"):   # the game keeps its log open
        check(update(url, "--report", "--logs", logs, "--desktop", desktop)[0] == 0 and not requests, "a report is saved without the internet")
    with zipfile.ZipFile(next(desktop.glob("*.zip"))) as report:
        check(report.read("godot.log") == b"boom" and b"Game version: 3" in report.read("report.txt"), "it holds the log and the version")

    check(update(url, "--shortcut", "--desktop", desktop, exe=mine)[0] == 0, "shortcut made")
    link = (desktop / "Elemental Arena.lnk").read_bytes()
    check(all(part.encode("utf-16-le") in link for part in (root.name, "ElementalArenaLauncher.exe")), "it points into the install folder")
    check((root / "ElementalArenaLauncher.exe").read_bytes() == mine.read_bytes(), "where the launcher is copied")

    manifest = json.loads((feed / "manifest.json").read_text(encoding="utf-8"))
    manifest["launcher"]["name"] = "../evil.exe"
    (feed / "manifest.json").write_text(json.dumps(manifest))
    check(update()[0] == 1 and len(requests) == 1, "refuses an unsafe launcher name")
    manifest["launcher"]["name"] = "ElementalArenaLauncher.exe"
    for name in ["../evil.exe", "C:\\evil.exe", "a/b.txt", "evil.dll"]:
        manifest["files"][1]["name"] = name
        (feed / "manifest.json").write_text(json.dumps(manifest))
        check(update()[0] == 1 and len(requests) == 1, f"refuses the unsafe name {name}")
    server.shutdown()
    print("Launcher tests passed.")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
        main(Path(folder))
