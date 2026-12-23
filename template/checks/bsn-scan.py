#!/usr/bin/env python3
"""BSN scan (NEN 7510 5.34, 8.12, 8.33): find what looks like a real BSN in the git-tracked files of a project.

A hit is 9 digits that pass the elfproef, do not start with 0 or 999 (999... are test BSNs), within 120 characters of a
word like bsn, burgerservicenummer, patient or client. Same logic as .claude/hooks/bsn-guard.sh, which blocks the agent;
this scan is the CI net behind it. Files listed in checks/bsn-allowlist.txt (paths relative to the project root) are
skipped. Without git, every file below the root is scanned except build output.

Usage: bsn-scan.py [--json] [project-dir]    exit 0 = clean, 1 = hits, 2 = tool error
Hits are printed masked (123******): the scan must not copy the number it warns about into CI logs.
"""
import json, os, re, subprocess, sys

KW = re.compile(r"bsn|burgerservice|pati[eë]nt|cli[eë]nt|patient|client|social.?security", re.I)
NUM = re.compile(r"(?<!\d)(\d{9})(?!\d)")
SKIP_EXT = (".mpr", ".mpk", ".png", ".jpg", ".jpeg", ".gif", ".ico", ".pdf", ".zip", ".jar", ".woff", ".woff2", ".ttf")
SKIP_DIRS = {".git", "deployment", "node_modules", "theme-cache", ".mendix-cache", "releases", "vendorlib"}
MAX_SIZE = 5_000_000


def elfproef(n):
    d = [int(c) for c in n]
    return (sum(d[i] * (9 - i) for i in range(8)) - d[8]) % 11 == 0 and n[0] != "0"


def scan_text(text):
    """Yield (offset, number) for each BSN-like number near a patient word."""
    for m in NUM.finditer(text):
        n = m.group(1)
        if n.startswith("999") or not elfproef(n):
            continue
        if KW.search(text[max(0, m.start() - 120): m.end() + 120]):
            yield m.start(), n


def list_files(root):
    try:
        out = subprocess.run(["git", "-C", root, "ls-files", "-z"], capture_output=True, check=True).stdout
        return [p for p in out.decode("utf-8", "replace").split("\0") if p]
    except Exception:
        files = []
        for d, dirs, names in os.walk(root):
            dirs[:] = [x for x in dirs if x not in SKIP_DIRS]
            files += [os.path.relpath(os.path.join(d, n), root) for n in names]
        return files


def main(argv):
    as_json = "--json" in argv
    args = [a for a in argv if not a.startswith("--")]
    root = os.path.abspath(args[0] if args else ".")
    if not os.path.isdir(root):
        sys.stderr.write("bsn-scan: no such directory: %s\n" % root)
        return 2
    allow = set()
    try:
        with open(os.path.join(root, "checks", "bsn-allowlist.txt"), encoding="utf-8") as f:
            allow = {l.strip() for l in f if l.strip() and not l.startswith("#")}
    except OSError:
        pass
    hits = []
    for rel in list_files(root):
        if rel in allow or rel.lower().endswith(SKIP_EXT):
            continue
        path = os.path.join(root, rel)
        try:
            if not os.path.isfile(path) or os.path.getsize(path) > MAX_SIZE:
                continue
            text = open(path, "rb").read().decode("utf-8", "ignore")
        except OSError:
            continue
        for off, n in scan_text(text):
            hits.append({"code": "BSN001", "severity": "error", "file": rel, "line": text.count("\n", 0, off) + 1,
                         "message": "looks like a real BSN (%s******) next to a patient or client word: use a test BSN "
                                    "(999...) or add the file to checks/bsn-allowlist.txt after a person checked it" % n[:3],
                         "control": "5.34"})
    if as_json:
        print(json.dumps(hits))
    else:
        for h in hits:
            print("%s %s %s:%d: %s (control %s)" % (h["code"], h["severity"], h["file"], h["line"], h["message"], h["control"]))
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
