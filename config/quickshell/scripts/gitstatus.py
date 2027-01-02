#!/usr/bin/env python3
"""Print the status of your git repositories as JSON.

Repositories come from git-repos.json in the shell folder, a list such as
["~/tinted-shell", "~/code/app"]. Without that file, your home folder is searched
three levels deep (hidden folders are skipped).
"""
import json, os, subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

SKIP = {"node_modules", "target", "venv", "build", "dist"}
LIMIT = 20


def find(home):
    found, todo = [], [(home, 0)]
    while todo and len(found) < LIMIT:
        folder, depth = todo.pop(0)
        if (folder / ".git").exists():
            found.append(folder)
            continue
        if depth >= 3:
            continue
        try:
            with os.scandir(folder) as entries:
                todo += sorted((Path(e.path), depth + 1) for e in entries
                               if e.is_dir(follow_symlinks=False) and not e.name.startswith(".") and e.name not in SKIP)
        except OSError:
            pass
    return found


def repos():
    try:
        listed = json.loads((Path(__file__).resolve().parent.parent / "git-repos.json").read_text())
        return [Path(p).expanduser() for p in listed]
    except (OSError, ValueError, TypeError):
        return find(Path.home())


def status(path):
    repo = {"name": path.name, "path": str(path), "branch": "?", "ahead": 0, "behind": 0, "files": [], "error": ""}
    try:
        r = subprocess.run(["git", "--no-optional-locks", "-C", str(path), "status", "--porcelain=v1", "--branch", "-z"],
                           capture_output=True, text=True, errors="replace", timeout=5)
    except (OSError, subprocess.TimeoutExpired) as e:
        repo["error"] = str(e)
        return repo
    if r.returncode != 0:
        repo["error"] = (r.stderr.strip().splitlines() or ["git failed"])[0]
        return repo
    parts = iter(r.stdout.split("\0"))
    for line in parts:
        if line.startswith("## "):
            head = line[3:]
            repo["branch"] = head.removeprefix("No commits yet on ").split("...")[0].split(" [")[0]
            if "[" in head:
                for item in head.split("[", 1)[1].rstrip("]").split(", "):
                    word, _, n = item.partition(" ")
                    if word in ("ahead", "behind"):
                        repo[word] = int(n)
        elif line:
            code, name = line[:2], line[3:]
            if "R" in code or "C" in code:
                next(parts, None)           # the old name of a rename
            kind = "new" if code == "??" else "staged" if code[0] != " " else "changed"
            repo["files"].append({"kind": kind, "name": name})
    return repo


def main():
    with ThreadPoolExecutor(max_workers=6) as pool:
        print(json.dumps(list(pool.map(status, repos()))))


if __name__ == "__main__":
    main()
