#!/usr/bin/env python3
"""Scans for banned names. The list holds hashes only, so it names nothing itself.

  tools/check_names.py                 scan every file git would track
  tools/check_names.py --staged        scan what is about to be committed
  tools/check_names.py --message FILE  scan a commit message
  tools/check_names.py --add           add words to the list, one per line on stdin

Case, accents, spaces, underscores and CamelCase make no difference.
"""
import argparse
import hashlib
import re
import subprocess
import sys
import unicodedata
from pathlib import Path

DEFAULT_LIST = Path(__file__).with_name("banned_names.sha256")
MAX_WORDS = 4  # longest phrase compared


def tokens(text):
    """Yields (line number, word) pairs."""
    for number, line in enumerate(text.splitlines(), 1):
        line = re.sub("['’]", "", line)
        line = re.sub(r"(?<=[a-z])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])", " ", line)
        line = unicodedata.normalize("NFKD", line)
        line = "".join(c for c in line if not unicodedata.combining(c)).lower()
        for word in re.findall(r"[^\W\d_]+|\d+", line):
            yield number, word


def digest(joined):
    return hashlib.sha256(("trial-engine:" + joined).encode()).hexdigest()


def find(text, banned):
    words = list(tokens(text))
    for i, (line, _) in enumerate(words):
        for n in range(1, MAX_WORDS + 1):
            if i + n > len(words):
                break
            phrase = [w for _, w in words[i:i + n]]
            if digest("".join(phrase)) in banned:
                yield line, " ".join(phrase)


def git(*args):
    return subprocess.run(["git", *args], check=True, capture_output=True).stdout


def sources(args):
    """Yields (label, text) pairs; binary files give only their name."""
    if args.message:
        yield "commit message", Path(args.message).read_text("utf-8")
        return
    if args.staged:
        listed = git("diff", "--cached", "--name-only", "-z", "--diff-filter=d")
    else:
        listed = git("ls-files", "-z", "--cached", "--others", "--exclude-standard")
    for name in sorted(set(listed.decode().split("\0")) - {""}):
        yield f"file name {name}", name
        if args.staged:
            data = git("show", f":{name}")
        else:
            path = Path(name)
            if not path.is_file():
                continue
            data = path.read_bytes()
        if b"\0" not in data[:8000]:
            yield name, data.decode("utf-8", "replace")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--staged", action="store_true")
    parser.add_argument("--message")
    parser.add_argument("--add", action="store_true")
    parser.add_argument("--list", type=Path, default=DEFAULT_LIST)
    args = parser.parse_args()

    banned = set(args.list.read_text().split()) if args.list.exists() else set()
    if args.add:
        for line in sys.stdin:
            words = [w for _, w in tokens(line)]
            if len(words) > MAX_WORDS:
                sys.exit(f"too long to be matched (over {MAX_WORDS} words): {line.strip()}")
            if words:
                banned.add(digest("".join(words)))
        args.list.write_text("\n".join(sorted(banned)) + "\n")
        print(f"{len(banned)} names in the list")
        return
    if not banned:
        sys.exit(f"no names in {args.list}, so nothing can be checked")
    found = [f"{label}:{line}: banned name '{phrase}'"
             for label, text in sources(args) for line, phrase in find(text, banned)]
    if found:
        sys.exit("\n".join(found))


if __name__ == "__main__":
    main()
