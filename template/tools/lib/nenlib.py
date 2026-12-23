"""Shared helpers for the NEN 7510 demonstrability tools (dossier, evidence, audit, kwartaalrapport).

Python 3 standard library only. The tools run with `python3 -I`, so each tool adds this directory to sys.path itself.
The system of record is git (history, trailers, tags), the PR/review data of the forge, the CI results and the release
evidence in docs/releases/. These helpers only read those sources; nothing here keeps a log of its own.

Environment overrides (mainly for tests):
  NEN7510_PROJECT  project root (default: the folder that holds tools/)
  NEN7510_TODAY    today's date as YYYY-MM-DD
  NEN7510_NO_GH    when set, never call the GitHub CLI
"""
import datetime as _dt
import fnmatch
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys

TOOLS_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA_DIR = os.path.join(TOOLS_DIR, "data")

# REVIEW.md tier "critical" plus the harness files themselves. Model changes (.mpr, mprcontents/) count as critical:
# a file diff cannot tell whether roles or access rules changed, so a person checks it in the PR.
CRITICAL_PATTERNS = [
    "keuzes.md", ".nen7510-choices", ".nen7510-harness", "REVIEW.md", "AGENTS.md", "CLAUDE.md",
    "CODEOWNERS", ".github/CODEOWNERS", ".claude/*", "checks/*", "tools/*", "tests/acceptance/*",
    ".github/*", ".gitlab-ci.yml", "azure-pipelines.yml", ".githooks/*", "javasource/*", "javascriptsource/*",
]
MODEL_PATTERNS = ["*.mpr", "mprcontents/*"]
EXPLORATION_PATTERNS = ["docs/*", "*.md"]  # docs only: REVIEW.md tier exploration (no human review required)
AI_COAUTHOR = re.compile(r"claude|anthropic|copilot|cursor|openai|chatgpt|gpt-|gemini|maia|codex", re.I)
TRAILER = re.compile(r"^(Assisted-by|Co-authored-by|Reviewed-by|Approved-by|Acked-by)\s*:\s*(.+?)\s*$", re.I)


def project_root():
    return os.path.abspath(os.environ.get("NEN7510_PROJECT") or os.path.dirname(TOOLS_DIR))


def today():
    v = os.environ.get("NEN7510_TODAY")
    return _dt.date.fromisoformat(v) if v else _dt.date.today()


def now_iso():
    if os.environ.get("NEN7510_TODAY"):
        return os.environ["NEN7510_TODAY"] + "T12:00:00+00:00"
    return _dt.datetime.now(_dt.timezone.utc).replace(microsecond=0).isoformat()


def die(msg, code=2):
    print(msg, file=sys.stderr)
    sys.exit(code)


def load_data(name):
    with open(os.path.join(DATA_DIR, name), encoding="utf-8") as f:
        return json.load(f)


def read_choices(root=None):
    """.nen7510-choices: shell-style key=value lines (CONTRACTS.md)."""
    path = os.path.join(root or project_root(), ".nen7510-choices")
    out = {}
    if os.path.isfile(path):
        with open(path, encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                out[k.strip()] = v.strip().strip('"').strip("'")
    return out


def read_text(path, default=None):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except OSError:
        return default


def write_text(path, text):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def sha256_bytes(b):
    return hashlib.sha256(b).hexdigest()


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 16), b""):
            h.update(chunk)
    return h.hexdigest()


def parse_date(s):
    """YYYY-MM-DD or ISO-8601 datetime -> date; None when empty or invalid."""
    if not s:
        return None
    try:
        return _dt.date.fromisoformat(s[:10])
    except ValueError:
        return None


def parse_datetime(s):
    """ISO-8601 date or datetime -> aware datetime (naive = UTC); None when empty or invalid."""
    if not s:
        return None
    try:
        d = _dt.datetime.fromisoformat(s.strip().replace("Z", "+00:00"))
    except ValueError:
        return None
    return d if d.tzinfo else d.replace(tzinfo=_dt.timezone.utc)


def agent_sessions(root=None, since=None, until=None):
    """docs/agent-sessions/*.json (written by the SessionEnd hook) whose `ended` lies in (since, until].
    Returns [(file name, dict, raw bytes)] sorted by `ended`. since/until: ISO strings or None."""
    d = os.path.join(root or project_root(), "docs", "agent-sessions")
    lo, hi = parse_datetime(since), parse_datetime(until)
    out = []
    if not os.path.isdir(d):
        return out
    for n in sorted(os.listdir(d)):
        if not n.endswith(".json"):
            continue
        try:
            raw = open(os.path.join(d, n), "rb").read()
            data = json.loads(raw.decode("utf-8"))
        except (OSError, ValueError):
            continue
        e = parse_datetime(data.get("ended") or "")
        if not e or (lo and e <= lo) or (hi and e > hi):
            continue
        out.append((n, data, raw))
    out.sort(key=lambda x: parse_datetime(x[1]["ended"]))
    return out


def session_totals(sessions):
    models = sorted({m for _, s, _ in sessions for m in (s.get("models") or [])})
    files = sorted({f for _, s, _ in sessions for f in (s.get("files_touched") or [])})
    return {"sessions": len(sessions), "models": models,
            "tool_calls": sum(sum((s.get("tool_counts") or {}).values()) for _, s, _ in sessions),
            "files_touched": len(files), "denials": sum(int(s.get("denials") or 0) for _, s, _ in sessions),
            "stop_hook_returns": sum(int(s.get("stop_hook_returns") or 0) for _, s, _ in sessions)}


# --- git ---------------------------------------------------------------------------------------------------------

def git(*args, root=None, check=True):
    p = subprocess.run(["git", "-C", root or project_root()] + list(args), capture_output=True, text=True)
    if check and p.returncode != 0:
        raise RuntimeError("git %s: %s" % (" ".join(args), p.stderr.strip()))
    return p.stdout


def git_ok(root=None):
    return subprocess.run(["git", "-C", root or project_root(), "rev-parse", "--git-dir"],
                          capture_output=True).returncode == 0


def classify_path(path):
    """'model', 'critical', 'exploration' or 'routine' for one changed file."""
    if any(fnmatch.fnmatch(path, p) for p in MODEL_PATTERNS):
        return "model"
    if any(fnmatch.fnmatch(path, p) for p in CRITICAL_PATTERNS):
        return "critical"
    if path.startswith("docs/releases/"):
        return "exploration"
    if any(fnmatch.fnmatch(path, p) for p in EXPLORATION_PATTERNS):
        return "exploration"
    return "routine"


def tier_of(files):
    kinds = {classify_path(f) for f in files}
    if kinds & {"model", "critical"}:
        return "critical"
    if "routine" in kinds:
        return "routine"
    return "exploration" if kinds else "routine"


REQUIRED_REVIEWERS = {"critical": 2, "routine": 1, "exploration": 0}


def parse_trailers(body):
    t = {"assisted_by": [], "co_authored_by": [], "reviewed_by": []}
    for line in body.splitlines():
        m = TRAILER.match(line.strip())
        if not m:
            continue
        key, val = m.group(1).lower(), m.group(2)
        if key == "assisted-by":
            t["assisted_by"].append(val)
        elif key == "co-authored-by":
            t["co_authored_by"].append(val)
        else:
            t["reviewed_by"].append(val)
    return t


def is_ai(trailers):
    return bool(trailers["assisted_by"]) or any(AI_COAUTHOR.search(c) for c in trailers["co_authored_by"])


def git_commits(rev_range=None, since=None, until=None, root=None):
    """Commits (newest first) with author, trailers, files, tier. rev_range like 'v1.0..HEAD'."""
    args = ["log", "--format=%x1e%H%x1f%P%x1f%an%x1f%ae%x1f%aI%x1f%s%x1f%B%x1d", "--name-only", "-m", "--no-renames"]
    if since:
        args.append("--since=%s" % since)
    if until:
        args.append("--until=%s 23:59:59" % until if len(until) == 10 else "--until=%s" % until)
    if rev_range:
        args.append(rev_range)
    try:
        out = git(*args, root=root)
    except RuntimeError:
        return []
    commits, seen = [], {}
    for rec in out.split("\x1e"):
        if not rec.strip():
            continue
        head, _, files = rec.partition("\x1d")
        parts = head.split("\x1f")
        if len(parts) < 7:
            continue
        sha, parents, an, ae, date, subj, body = parts[:7]
        flist = [f for f in files.strip().splitlines() if f.strip()]
        if sha in seen:  # -m repeats merges once per parent; keep the diff against the first parent
            continue
        tr = parse_trailers(body)
        c = {"sha": sha, "parents": parents.split(), "author": an, "email": ae, "date": date, "subject": subj,
             "merge": len(parents.split()) > 1, "assisted_by": tr["assisted_by"],
             "co_authored_by": tr["co_authored_by"], "reviewed_by": tr["reviewed_by"], "ai": is_ai(tr),
             "files": flist, "critical_files": [f for f in flist if classify_path(f) in ("critical", "model")],
             "model_change": any(classify_path(f) == "model" for f in flist), "tier": tier_of(flist)}
        m = re.search(r"Merge pull request #(\d+)|\(#(\d+)\)\s*$|See merge request [^!]*!(\d+)", subj + "\n" + body)
        c["pr"] = int(next(g for g in m.groups() if g)) if m else None
        seen[sha] = c
        commits.append(c)
    return commits


def merge_map(commits):
    """sha of a non-merge commit -> the merge commit (in this list) that brought it in."""
    shas = {c["sha"] for c in commits}
    out = {}
    for c in commits:
        if not c["merge"] or len(c["parents"]) < 2:
            continue
        try:
            inside = git("rev-list", "%s..%s" % (c["parents"][0], c["parents"][1])).split()
        except RuntimeError:
            continue
        for s in inside:
            if s in shas and s not in out:
                out[s] = c["sha"]
    return out


def tags_by_date(root=None):
    try:
        out = git("for-each-ref", "--sort=creatordate", "--format=%(refname:short)", "refs/tags", root=root)
    except RuntimeError:
        return []
    return [t for t in out.split() if t]


def previous_tag(version, root=None):
    """Latest tag before `version` that is an ancestor of HEAD."""
    cands = [t for t in tags_by_date(root) if t != version]
    for t in reversed(cands):
        if subprocess.run(["git", "-C", root or project_root(), "merge-base", "--is-ancestor", t, "HEAD"],
                          capture_output=True).returncode == 0:
            return t
    return None


# --- GitHub (optional) ---------------------------------------------------------------------------------------------

def gh_available(choices):
    if os.environ.get("NEN7510_NO_GH") or choices.get("vcs_ci") != "github" or not shutil.which("gh"):
        return False
    try:
        return subprocess.run(["gh", "auth", "status"], capture_output=True, timeout=20).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def gh_json(args, root=None):
    try:
        p = subprocess.run(["gh"] + args, capture_output=True, text=True, timeout=120, cwd=root or project_root())
    except (OSError, subprocess.TimeoutExpired):
        return None
    if p.returncode != 0:
        return None
    try:
        return json.loads(p.stdout)
    except ValueError:
        return None


def gh_merged_prs(since_date, root=None):
    """Merged PRs since a date with reviews and files, or None when GitHub is not reachable."""
    q = ["pr", "list", "--state", "merged", "--limit", "500", "--json",
         "number,title,author,mergedAt,mergeCommit,reviews,files,url,baseRefName"]
    if since_date:
        q += ["--search", "merged:>=%s" % since_date]
    data = gh_json(q, root)
    if data is None:
        return None
    prs = []
    for p in data:
        author = (p.get("author") or {}).get("login", "")
        approvers = sorted({(r.get("author") or {}).get("login", "") for r in p.get("reviews", [])
                            if r.get("state") == "APPROVED"} - {"", author})
        reviewers = sorted({(r.get("author") or {}).get("login", "") for r in p.get("reviews", [])} - {"", author})
        files = [f.get("path", "") for f in p.get("files", [])]
        prs.append({"number": p.get("number"), "title": p.get("title"), "author": author,
                    "merged_at": p.get("mergedAt"), "merge_commit": (p.get("mergeCommit") or {}).get("oid"),
                    "url": p.get("url"), "approvers": approvers, "reviewers": reviewers,
                    "tier": tier_of(files), "required_reviewers": REQUIRED_REVIEWERS[tier_of(files)],
                    "files": files, "source": "github"})
    return prs


def offline_prs(commits):
    """Merge commits as change requests, with reviewers from Reviewed-by/Approved-by trailers (manual record)."""
    mm = merge_map(commits)
    by_merge = {}
    for c in commits:
        if c["merge"]:
            by_merge[c["sha"]] = {"number": c["pr"], "title": c["subject"], "author": c["author"],
                                  "merged_at": c["date"], "merge_commit": c["sha"], "url": None,
                                  "approvers": sorted(set(c["reviewed_by"])), "files": list(c["files"]),
                                  "source": "trailers"}
    for c in commits:
        m = mm.get(c["sha"])
        if m and m in by_merge:
            pr = by_merge[m]
            pr["files"] = sorted(set(pr["files"]) | set(c["files"]))
            pr["approvers"] = sorted(set(pr["approvers"]) | set(c["reviewed_by"]))
    for pr in by_merge.values():
        pr["tier"] = tier_of(pr["files"])
        pr["required_reviewers"] = REQUIRED_REVIEWERS[pr["tier"]]
        pr["reviewers"] = pr["approvers"]
    return list(by_merge.values())


def review_data(commits, choices, since_date=None):
    """(source, prs): source is 'github', 'trailers' or 'none'."""
    if gh_available(choices):
        prs = gh_merged_prs(since_date)
        if prs is not None:
            return "github", prs
    prs = offline_prs(commits)
    if prs or any(c["reviewed_by"] for c in commits):
        return "trailers", prs
    return "none", []


def reviewers_for_commit(c, mm, by_sha, prs_by_merge):
    """Approvers of a commit: its own trailers, its merge commit's trailers, or the PR of that merge commit."""
    who = set(c["reviewed_by"])
    m = mm.get(c["sha"]) or (c["sha"] if c["merge"] else None)
    if m and m in by_sha:
        who |= set(by_sha[m]["reviewed_by"])
    if m and m in prs_by_merge:
        who |= set(prs_by_merge[m]["approvers"])
    return sorted(who)


# --- release evidence ------------------------------------------------------------------------------------------------

def releases_dir(root=None):
    return os.path.join(root or project_root(), "docs", "releases")


def list_releases(root=None):
    """[(version, manifest dict or None, release dir)] sorted by generation date."""
    d = releases_dir(root)
    out = []
    if not os.path.isdir(d):
        return out
    for v in os.listdir(d):
        rd = os.path.join(d, v)
        if not os.path.isdir(rd) or v.startswith(("_", ".")):  # _current/ holds results for the next release
            continue
        man = None
        try:
            with open(os.path.join(rd, "manifest.json"), encoding="utf-8") as f:
                man = json.load(f)
        except (OSError, ValueError):
            man = None
        out.append((v, man, rd))
    out.sort(key=lambda r: ((r[1] or {}).get("generated", ""), r[0]))
    return out


SUMMARY_HASH = re.compile(r"sha256 van ([\w.\-]+)\D*?\b([0-9a-f]{64})\b")


def summary_hashes(text):
    """{'evidence.zip': sha, 'manifest.json': sha} as stated in summary.md."""
    return {m.group(1): m.group(2) for m in SUMMARY_HASH.finditer(text or "")}


def verify_release(rd, zip_path=None):
    """Recompute every hash of one release. Returns list of (status, item, detail); status PASS/FAIL/WARN."""
    import zipfile
    res = []
    summ = read_text(os.path.join(rd, "summary.md"))
    man_path = os.path.join(rd, "manifest.json")
    if summ is None:
        res.append(("FAIL", "summary.md aanwezig", "ontbreekt"))
    if not os.path.isfile(man_path):
        res.append(("FAIL", "manifest.json aanwezig", "ontbreekt"))
        return res
    try:
        man = json.loads(read_text(man_path))
    except ValueError:
        res.append(("FAIL", "manifest.json leesbaar", "geen geldige JSON"))
        return res
    stated = summary_hashes(summ)
    mh = sha256_file(man_path)
    if summ is not None:
        if stated.get("manifest.json") == mh:
            res.append(("PASS", "hash manifest.json = summary.md", mh[:12]))
        else:
            res.append(("FAIL", "hash manifest.json = summary.md",
                        "manifest %s, summary %s" % (mh[:12], (stated.get("manifest.json") or "geen")[:12])))
        if stated.get("evidence.zip") and stated.get("evidence.zip") != man.get("zip_sha256"):
            res.append(("FAIL", "zip-hash summary.md = manifest.json", "verschilt"))
    zp = zip_path or os.path.join(rd, "evidence.zip")
    if not os.path.isfile(zp):
        res.append(("WARN", "evidence.zip hashcontrole", "zip niet lokaal aanwezig (%s); haal de releasebijlage op "
                    "en draai: tools/audit verify %s --zip <pad>" % (os.path.relpath(zp), man.get("version", "?"))))
        return res
    zh = sha256_file(zp)
    res.append(("PASS" if zh == man.get("zip_sha256") else "FAIL", "hash evidence.zip = manifest.json",
                zh[:12] if zh == man.get("zip_sha256") else "zip %s, manifest %s" % (zh[:12], str(man.get("zip_sha256"))[:12])))
    try:
        with zipfile.ZipFile(zp) as z:
            names = set(z.namelist())
            bad = []
            for f in man.get("files", []):
                if f["name"] not in names:
                    bad.append(f["name"] + " ontbreekt")
                elif sha256_bytes(z.read(f["name"])) != f["sha256"]:
                    bad.append(f["name"] + " gewijzigd")
            extra = names - {f["name"] for f in man.get("files", [])}
            bad += [e + " niet in manifest" for e in sorted(extra)]
    except zipfile.BadZipFile:
        bad = ["evidence.zip is geen geldig zip-bestand"]
    res.append(("FAIL" if bad else "PASS", "hash van elk bestand in evidence.zip",
                "; ".join(bad) if bad else "%d bestanden" % len(man.get("files", []))))
    return res


# --- exceptions ------------------------------------------------------------------------------------------------------

def read_exceptions(root=None):
    """checks/exceptions.tsv rows as dicts (CONTRACTS.md), plus 'expired' and 'days_left'."""
    path = os.path.join(root or project_root(), "checks", "exceptions.tsv")
    text = read_text(path)
    if text is None:
        return None
    rows, header = [], None
    for line in text.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        cells = line.split("\t")
        if header is None:
            header = [c.strip() for c in cells]
            continue
        r = dict(zip(header, [c.strip() for c in cells] + [""] * (len(header) - len(cells))))
        exp = parse_date(r.get("expires", ""))
        r["expired"] = bool(exp and exp < today())
        r["days_left"] = (exp - today()).days if exp else None
        r["incomplete"] = any(not r.get(k) for k in ("rule", "target", "reason", "owner", "approved_by", "expires"))
        rows.append(r)
    return rows


def md_cell(s):
    return str(s if s is not None else "").replace("|", "\\|").replace("\n", " ")


def md_table(headers, rows):
    out = ["| " + " | ".join(headers) + " |", "|" + "---|" * len(headers)]
    for r in rows:
        out.append("| " + " | ".join(md_cell(c) for c in r) + " |")
    return "\n".join(out)
