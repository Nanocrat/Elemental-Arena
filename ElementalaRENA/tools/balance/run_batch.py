"""Runs balance_duels.tscn over many pairings, split into short chunks over a few Godot processes.

    python tools/balance/run_batch.py --name=hard --fights=40            # all 21 pairings
    python tools/balance/run_batch.py --name=mirror --mirrors --fights=40
    python tools/balance/run_batch.py --name=hard --fights=40 --first=40 # 40 more per pairing

Each chunk (one pairing, --chunk fights) is one process writing build/balance/raw/<name>/<chunk>.jsonl
and a log. Finished fights are kept, so running the same command again only fills in what is missing.
Chunks with script errors are set aside (renamed .bad) and run once more. chunks.csv records when each
ran and a fingerprint of the gameplay code before and after, because the code may change meanwhile.
"""
import argparse, csv, hashlib, itertools, json, os, re, subprocess, sys, threading, time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "build" / "balance"
GODOT = os.environ.get("GV", "C:/Users/celci/Desktop/Godot Engine/Godot_v4.4-stable_win64_console.exe")
ELEMENTS = ["fire", "water", "earth", "air", "lightning", "shadow", "steel"]
## What decides a fight: rules, numbers and AI (not menus, tests or looks).
WATCHED = ["scripts/abilities", "scripts/actors", "scripts/ai", "scripts/combat", "scripts/elements", "scripts/game",
           "resources/abilities", "resources/elements", "resources/actors", "scenes/actors", "scenes/abilities",
           "scripts/arena/older_maps/stone_arena_builder.gd", "scripts/arena/grand_dojo/dojo_breakable.gd", "scripts/arena/shared/greybox_arena_builder.gd",
           "scripts/arena/shared/arena_builder.gd", "scenes/arenas/duel_arena.tscn", "scenes/arenas/arena_environment.tscn"]
ERROR = re.compile(r"SCRIPT ERROR|Debugger Break|Parse Error|Parser Error")
lock = threading.Lock()


def fingerprint() -> str:
    """Short hash of the watched files; the file list behind it is saved so changes can be named."""
    files = {}
    for entry in WATCHED:
        path = ROOT / entry
        for file in ([path] if path.is_file() else sorted(path.rglob("*"))):
            if file.suffix in (".gd", ".tres", ".tscn"):
                try:
                    files[file.relative_to(ROOT).as_posix()] = hashlib.sha1(file.read_bytes()).hexdigest()[:12]
                except OSError:
                    files[file.relative_to(ROOT).as_posix()] = "unreadable"
    code = hashlib.sha1(json.dumps(files, sort_keys=True).encode()).hexdigest()[:10]
    record = OUT / "code" / f"{code}.json"
    record.parent.mkdir(parents=True, exist_ok=True)
    if not record.exists():
        record.write_text(json.dumps(files, indent=0, sort_keys=True))
    return code


def free_gb() -> float:
    import ctypes
    class Status(ctypes.Structure):
        _fields_ = [("length", ctypes.c_ulong), ("load", ctypes.c_ulong)] + [(n, ctypes.c_ulonglong) for n in "abcdefg"]
    status = Status(); status.length = ctypes.sizeof(status)
    ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(status))
    return status.b / 2**30


def count(path: Path) -> int:
    return sum(1 for line in path.open(encoding="utf-8") if line.strip()) if path.exists() else 0


def run_chunk(folder: Path, pair: str, first: int, fights: int, args) -> None:
    name = f"{pair.replace(':', '-')}_{first:04d}"
    out, log = folder / f"{name}.jsonl", folder / f"{name}.log"
    for attempt in range(2):
        if count(out) >= fights:
            return
        while free_gb() < args.min_free_gb:
            time.sleep(10)
        before, started = fingerprint(), time.strftime("%Y-%m-%d %H:%M:%S")
        command = [GODOT, "--headless", "-d"] + (["--fixed-fps", str(args.fixed_fps)] if args.fixed_fps else ["--max-fps", "60"]) + [
            "--path", str(ROOT), "res://tools/balance/balance_duels.tscn", "--", f"--pairs={pair}", f"--fights={fights}",
            f"--first={first}", f"--difficulty={args.difficulty}", f"--map={args.map}", f"--seed={args.seed}", f"--limit={args.limit}",
            f"--tag={args.name}", f"--out={out.as_posix()}"]
        # The debugger stops at a script error and waits for a command; plenty of "c" keeps it going.
        feed = OUT / "continue.txt"
        with feed.open("rb") as stdin, log.open("wb") as sink:
            process = subprocess.Popen(command, stdin=stdin, stdout=sink, stderr=subprocess.STDOUT, cwd=ROOT,
                                       creationflags=subprocess.BELOW_NORMAL_PRIORITY_CLASS)
            deadline, note = time.time() + args.timeout, "ok"
            while process.poll() is None:
                time.sleep(1)
                if time.time() > deadline or log.stat().st_size > 20_000_000:
                    note = "stopped: too long" if time.time() > deadline else "stopped: endless errors"
                    subprocess.run(["taskkill", "/T", "/F", "/PID", str(process.pid)], capture_output=True)  # only our own process
                    process.wait()
        errors = len(ERROR.findall(log.read_text(encoding="utf-8", errors="replace")))
        after = fingerprint()
        done = count(out)
        if errors and note == "ok":
            note = "script errors"
        with lock:
            new = not (OUT / "chunks.csv").exists()
            with (OUT / "chunks.csv").open("a", newline="") as sheet:
                writer = csv.writer(sheet)
                if new:
                    writer.writerow(["batch", "chunk", "attempt", "started", "ended", "fights", "script_errors", "code_before", "code_after", "note"])
                writer.writerow([args.name, name, attempt + 1, started, time.strftime("%Y-%m-%d %H:%M:%S"), done, errors, before, after, note])
            print(f"{time.strftime('%H:%M:%S')} {name}: {done}/{fights} fights, {errors} errors, code {before}{'' if before == after else ' -> ' + after}, {note}", flush=True)
        if not errors:
            if done >= fights:
                return
            continue
        if attempt == 0:   # keep the evidence, play those fights again
            for file in (out, log):
                if file.exists():
                    file.replace(file.with_suffix(file.suffix + ".bad"))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--name", required=True, help="batch name (folder under build/balance/raw)")
    parser.add_argument("--fights", type=int, default=20, help="fights per pairing (multiples of 4)")
    parser.add_argument("--first", type=int, default=0)
    parser.add_argument("--chunk", type=int, default=8, help="fights per process")
    parser.add_argument("--pairs", default="", help="fire:water,... (default all 21)")
    parser.add_argument("--mirrors", action="store_true", help="each element against itself")
    parser.add_argument("--jobs", type=int, default=3)
    parser.add_argument("--difficulty", type=int, default=2)
    parser.add_argument("--map", type=int, default=1)
    parser.add_argument("--seed", default="1")
    parser.add_argument("--limit", type=float, default=180)
    parser.add_argument("--fixed-fps", type=int, default=60, help="0 = real time at 60 fps")
    parser.add_argument("--timeout", type=float, default=900, help="real seconds before a chunk is stopped")
    parser.add_argument("--min-free-gb", type=float, default=1.5, help="wait for this much free memory before starting a process")
    args = parser.parse_args()
    folder = OUT / "raw" / args.name
    folder.mkdir(parents=True, exist_ok=True)
    (OUT / "continue.txt").write_text("c\n" * 20000)
    pairs = args.pairs.split(",") if args.pairs else [f"{e}:{e}" for e in ELEMENTS] if args.mirrors else [f"{a}:{b}" for a, b in itertools.combinations(ELEMENTS, 2)]
    work = [(pair, first, min(args.chunk, args.first + args.fights - first))
            for first in range(args.first, args.first + args.fights, args.chunk) for pair in pairs]
    queue = iter(work)

    def worker() -> None:
        while True:
            with lock:
                job = next(queue, None)
            if job is None:
                return
            run_chunk(folder, *job, args)
    threads = [threading.Thread(target=worker) for _ in range(min(args.jobs, 3))]
    [t.start() for t in threads]
    [t.join() for t in threads]
    print("BATCH DONE", flush=True)


if __name__ == "__main__":
    main()
