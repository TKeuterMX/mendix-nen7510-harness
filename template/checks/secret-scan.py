#!/usr/bin/env python3
"""Secret scan (NEN 7510 5.17, 8.9, 8.12): credentials committed in the git-tracked files of a project.

Built-in engine (no external tools): high-confidence patterns only, so a hit is worth a look:
private key blocks, AWS access key ids, GitHub and GitLab tokens, Azure storage account keys, Slack tokens and
webhooks, Stripe live keys, Google API keys, and `password|secret|token|apikey... = "<16+ characters>"` whose value is
random-looking (entropy check; placeholders such as ${VAR}, {{x}}, <...>, changeme, example are skipped).
If `gitleaks` is on PATH it runs too (on the same files) and its hits are merged; stderr names the engines that ran.
Files matching a line in checks/secret-allowlist.txt (paths or fnmatch globs relative to the project root) are skipped.
Constants in the Mendix model are NEN008's job; this scan covers code, config, scripts and the model files on disk.

Usage: secret-scan.py [--json] [--no-gitleaks] [project-dir]    exit 0 = clean, 1 = hits, 2 = tool error
Every value is masked in the output (first characters and length only): the scan must not copy a secret into CI logs.
"""
import fnmatch, json, math, os, re, shutil, subprocess, sys, tempfile

CONTROL = "5.17/8.9/8.12"
SKIP_EXT = (".mpr", ".mpk", ".png", ".jpg", ".jpeg", ".gif", ".ico", ".pdf", ".zip", ".jar", ".woff", ".woff2", ".ttf",
            ".eot", ".class", ".so", ".dll", ".exe", ".gz", ".tgz", ".xlsx", ".docx", ".pptx", ".mp4", ".svgz")
SKIP_DIRS = {".git", "deployment", "node_modules", "theme-cache", ".mendix-cache", "releases", "vendorlib", ".nen7510-cache"}
MAX_SIZE = 5_000_000
ALLOWLIST = "checks/secret-allowlist.txt"

PATTERNS = [
    ("private key", re.compile(r"-----BEGIN (?:RSA |EC |DSA |OPENSSH |ENCRYPTED |PGP )?PRIVATE KEY(?: BLOCK)?-----"), 0),
    ("AWS access key id", re.compile(r"(?<![A-Z0-9])((?:AKIA|ASIA|ABIA|ACCA)[A-Z0-9]{16})(?![A-Z0-9])"), 4),
    ("GitHub token", re.compile(r"(?<![A-Za-z0-9_])((?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{36,255})"), 4),
    ("GitHub fine-grained token", re.compile(r"(github_pat_[A-Za-z0-9_]{60,255})"), 11),
    ("GitLab token", re.compile(r"(?<![A-Za-z0-9_])((?:glpat|glptt|gldt|glrt|glcbt|gloas)-[A-Za-z0-9_\-]{20,})"), 6),
    ("Azure storage account key", re.compile(r"AccountKey=([A-Za-z0-9+/]{86}==)"), 0),
    ("Slack token", re.compile(r"(?<![A-Za-z0-9])(xox[abposr]-[0-9A-Za-z-]{10,})"), 5),
    ("Slack webhook", re.compile(r"(https://hooks\.slack\.com/services/T[A-Z0-9]{6,}/B[A-Z0-9]{6,}/[A-Za-z0-9]{20,})"), 33),
    ("Stripe live key", re.compile(r"(?<![A-Za-z0-9])((?:sk|rk)_live_[0-9A-Za-z]{24,})"), 8),
    ("Google API key", re.compile(r"(?<![A-Za-z0-9_])(AIza[0-9A-Za-z_\-]{35})(?![A-Za-z0-9_\-])"), 4),
]
GENERIC = re.compile(
    r"(?i)(?<![A-Za-z0-9])([A-Za-z0-9_.\-]*(?:password|passwd|pwd|secret|token|api[_\-]?key|access[_\-]?key|"
    r"private[_\-]?key|client[_\-]?secret))[\"']?\s*(?:=|:=|=>|:)\s*([\"'])([^\"'\r\n]{16,200})\2")
GENERIC_UNQUOTED = re.compile(  # key=value config files (.env, .properties, ...)
    r"(?im)^\s*(?:export\s+)?([A-Za-z0-9_.\-]*(?:password|passwd|pwd|secret|token|api[_\-]?key|access[_\-]?key|"
    r"client[_\-]?secret))\s*[=:]\s*([^\s\"'#]{16,200})\s*$")
UNQUOTED_EXT = (".env", ".properties", ".ini", ".cfg", ".conf", ".toml")
PLACEHOLDER = re.compile(r"\$\{|\{\{|<[^>]*>|%\(|changeme|change_me|example|placeholder|your[_\-]?|dummy|redacted|"
                         r"\*\*\*|xxxx|\.\.\.", re.I)


def entropy(s):
    return -sum(s.count(c) / len(s) * math.log2(s.count(c) / len(s)) for c in set(s))


def random_looking(v):
    classes = sum(bool(re.search(p, v)) for p in (r"[a-z]", r"[A-Z]", r"[0-9]", r"[^A-Za-z0-9]"))
    return not PLACEHOLDER.search(v) and entropy(v) >= 3.5 and classes >= 2 and " " not in v.strip()


def mask(v, keep):
    keep = min(keep or 2, max(len(v) // 4, 2))
    return "%s%s (%d chars)" % (v[:keep], "*" * 6, len(v))


def scan_text(text, rel=""):
    """Yield (offset, kind, masked value)."""
    for kind, rx, keep in PATTERNS:
        for m in rx.finditer(text):
            if kind == "AWS access key id" and m.group(1).endswith("EXAMPLE"):
                continue
            yield m.start(), kind, ("(key block)" if kind == "private key" else mask(m.group(1), keep))
    for m in GENERIC.finditer(text):
        v = m.group(3)
        if random_looking(v):
            yield m.start(), "%s with a literal value" % m.group(1), mask(v, 2)
    if rel.lower().endswith(UNQUOTED_EXT) or os.path.basename(rel).startswith(".env"):
        for m in GENERIC_UNQUOTED.finditer(text):
            if random_looking(m.group(2)):
                yield m.start(), "%s with a literal value" % m.group(1), mask(m.group(2), 2)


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


def load_allowlist(root):
    try:
        with open(os.path.join(root, ALLOWLIST), encoding="utf-8") as f:
            return [l.strip() for l in f if l.strip() and not l.lstrip().startswith("#")]
    except OSError:
        return []


def allowed(rel, allow):
    return rel == ALLOWLIST or any(rel == a or fnmatch.fnmatch(rel, a) for a in allow)


def run_gitleaks(root, files):
    """Hits from gitleaks on a copy-free scan of the root, limited to the given files; (version, hits) or (None, [])."""
    exe = shutil.which("gitleaks")
    if not exe:
        return None, []
    try:
        ver = subprocess.run([exe, "version"], capture_output=True, text=True, timeout=30).stdout.strip() or "?"
    except (OSError, subprocess.SubprocessError):
        return None, []
    fd, rep = tempfile.mkstemp(suffix=".json")
    os.close(fd)
    try:
        hits = None
        for cmd in ([exe, "dir", root], [exe, "detect", "--no-git", "--source", root]):
            try:
                p = subprocess.run(cmd + ["--no-banner", "--redact", "--exit-code", "0", "--report-format", "json",
                                          "--report-path", rep], capture_output=True, text=True, timeout=600)
            except (OSError, subprocess.SubprocessError):
                continue
            if p.returncode == 0:
                try:
                    hits = json.load(open(rep, encoding="utf-8")) or []
                except ValueError:
                    hits = []
                break
        if hits is None:
            return None, []
    finally:
        os.unlink(rep)
    wanted, out = set(files), []
    for h in hits:
        f = h.get("File", "")
        rel = os.path.relpath(f, root) if os.path.isabs(f) else f
        if rel in wanted:
            out.append((rel, int(h.get("StartLine") or 1), "gitleaks %s" % h.get("RuleID", "secret")))
    return "gitleaks " + ver, out


def main(argv):
    as_json = "--json" in argv
    args = [a for a in argv if not a.startswith("--")]
    root = os.path.abspath(args[0] if args else ".")
    if not os.path.isdir(root):
        sys.stderr.write("secret-scan: no such directory: %s\n" % root)
        return 2
    allow = load_allowlist(root)
    files = [r for r in list_files(root) if not allowed(r, allow) and not r.lower().endswith(SKIP_EXT)
             and not set(r.split("/")[:-1]) & SKIP_DIRS]
    hits, seen = [], set()

    def add(rel, line, what, value):
        if (rel, line) in seen:
            return
        seen.add((rel, line))
        hits.append({"code": "SECR001", "severity": "error", "file": rel, "line": line,
                     "message": "%s%s committed: revoke and rotate it, move it to a constant set per environment or a "
                                "secret store, and purge it from git history (a person may list the file in %s if it "
                                "is a test value)" % (what, " " + value if value else "", ALLOWLIST),
                     "control": CONTROL})

    for rel in files:
        path = os.path.join(root, rel)
        try:
            if not os.path.isfile(path) or os.path.getsize(path) > MAX_SIZE:
                continue
            text = open(path, "rb").read().decode("utf-8", "ignore")
        except OSError:
            continue
        for off, kind, value in scan_text(text, rel):
            add(rel, text.count("\n", 0, off) + 1, kind, value)
    engines = ["builtin"]
    if "--no-gitleaks" not in argv:
        ver, gl = run_gitleaks(root, files)
        if ver:
            engines.append(ver)
            for rel, line, what in gl:
                add(rel, line, what, "")
    sys.stderr.write("secret-scan: engines %s, %d files\n" % (" + ".join(engines), len(files)))
    if as_json:
        print(json.dumps(hits))
    else:
        for h in hits:
            print("%s %s %s:%d: %s (control %s)" % (h["code"], h["severity"], h["file"], h["line"], h["message"], h["control"]))
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
