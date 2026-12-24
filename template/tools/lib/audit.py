"""tools/audit: answer an auditor's sampling questions from git history and docs/releases/ (no log store of its own).

Subcommands: changes, ai, sessions, exceptions, releases, steekproef, verify. Run `tools/audit <subcommand> --help`.
Exit 0 = ok; 1 = a FAIL found (steekproef, verify) or matching items exist where none should (exceptions --expired);
2 = usage or tool error.
"""
import argparse
import fnmatch
import json
import os
import random
import sys

sys.dont_write_bytecode = True  # keep tools/ clean (protected path, checked by hash)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import nenlib as nl  # noqa: E402


def out_json(obj):
    print(json.dumps(obj, indent=2, ensure_ascii=False))


def commit_reviews(root, choices, since, until):
    commits = nl.git_commits(since=since, until=until, root=root)
    # The merge that brought a commit in can be newer than --until; look a bit wider for merges.
    wider = nl.git_commits(since=since, root=root) if until else commits
    by_sha = {c["sha"]: c for c in wider}
    mm = nl.merge_map(wider)
    source, prs = nl.review_data(wider, choices, since)
    prs_by_merge = {p["merge_commit"]: p for p in prs if p.get("merge_commit")}
    for c in commits:
        c["reviewers"] = [r for r in nl.reviewers_for_commit(c, mm, by_sha, prs_by_merge) if r != c["author"]]
        m = mm.get(c["sha"])
        c["pr"] = c["pr"] or (by_sha[m]["pr"] if m in by_sha else None) or (prs_by_merge.get(m) or {}).get("number")
    return commits, source


def path_match(c, pattern):
    if pattern == "critical":
        return c["critical_files"]
    return [f for f in c["files"] if fnmatch.fnmatch(f, pattern)]


def cmd_changes(a, root, choices):
    commits, source = commit_reviews(root, choices, a.since, a.until)
    rows = []
    for c in commits:
        if c["merge"]:
            continue
        hit = path_match(c, a.path)
        if not hit:
            continue
        need = nl.REQUIRED_REVIEWERS[c["tier"]]
        rows.append({"date": c["date"][:10], "sha": c["sha"][:10], "author": c["author"], "ai": c["ai"],
                     "pr": c["pr"], "tier": c["tier"], "reviewers": c["reviewers"], "required": need,
                     "ok": len(c["reviewers"]) >= need, "files": hit, "subject": c["subject"]})
    if a.json:
        out_json({"path": a.path, "review_source": source, "changes": rows})
        return 0
    print("Wijzigingen aan %s%s%s (reviewbron: %s)" % (a.path, " vanaf %s" % a.since if a.since else "",
                                                     " tot en met %s" % a.until if a.until else "", source))
    for r in rows:
        print("%s  %s  %-18s %s  PR %-5s reviewers: %-30s %s  %s" % (
            r["date"], r["sha"], r["author"][:18], "AI" if r["ai"] else "  ", r["pr"] or "-",
            ", ".join(r["reviewers"]) or "-", "OK  " if r["ok"] else "TEKORT", ", ".join(r["files"][:4])))
    short = sum(1 for r in rows if not r["ok"])
    print("Totaal: %d wijzigingen, %d met te weinig reviewers (vereist: critical 2, routine 1)." % (len(rows), short))
    if source == "none":
        print("Let op: geen reviewgegevens (geen gh/GitHub, geen Reviewed-by-trailers); leg reviews handmatig vast.")
    return 0


def cmd_ai(a, root, choices):
    commits, source = commit_reviews(root, choices, a.since, a.until)
    nm = [c for c in commits if not c["merge"]]
    ai = [c for c in nm if c["ai"]]
    rows = [{"date": c["date"][:10], "sha": c["sha"][:10], "author": c["author"],
             "assisted_by": c["assisted_by"] or c["co_authored_by"], "tier": c["tier"], "reviews": len(c["reviewers"]),
             "reviewers": c["reviewers"], "subject": c["subject"]} for c in ai]
    if a.json:
        out_json({"review_source": source, "commits": len(nm), "ai_assisted": len(ai), "items": rows})
        return 0
    pct = (100.0 * len(ai) / len(nm)) if nm else 0.0
    print("AI-ondersteunde commits%s: %d van %d (%.0f%%) (reviewbron: %s)" % (
        " vanaf %s" % a.since if a.since else "", len(ai), len(nm), pct, source))
    for r in rows:
        print("%s  %s  %-18s %-9s reviews: %d  %-28s %s" % (r["date"], r["sha"], r["author"][:18], r["tier"],
                                                          r["reviews"], ", ".join(r["assisted_by"])[:28], r["subject"][:60]))
    unrev = sum(1 for r in rows if r["reviews"] == 0 and r["tier"] != "exploration")
    print("Zonder vastgelegde review: %d." % unrev)
    return 0


def cmd_exceptions(a, root, choices):
    rows = nl.read_exceptions(root)
    if rows is None:
        print("Geen checks/exceptions.tsv.")
        return 0
    sel = [r for r in rows if r["expired"]] if a.expired else rows
    if a.json:
        out_json(sel)
    else:
        print("%s uitzonderingen (peildatum %s): %d" % ("Verlopen" if a.expired else "Alle", nl.today(), len(sel)))
        for r in sel:
            state = "VERLOPEN" if r["expired"] else ("ONVOLLEDIG" if r["incomplete"] else "%d dagen" % (r["days_left"] or 0))
            print("%-8s %-28s eigenaar %-12s akkoord %-12s vervalt %s  %-10s %s" % (
                r.get("rule"), r.get("target"), r.get("owner"), r.get("approved_by"), r.get("expires"), state,
                r.get("reason", "")[:60]))
    return 1 if (a.expired and sel) else 0


def releases_in(root, since=None, until=None):
    out = []
    for v, man, rd in nl.list_releases(root):
        d = nl.parse_date((man or {}).get("generated", ""))
        if since and (not d or d < nl.parse_date(since)):
            continue
        if until and (not d or d > nl.parse_date(until)):
            continue
        out.append((v, man, rd))
    return out


def cmd_releases(a, root, choices):
    rows = []
    for v, man, rd in releases_in(root, a.since, a.until):
        man = man or {}
        rows.append({"version": v, "date": (man.get("generated") or "")[:10],
                     "checks": (man.get("checks") or {}).get("status", "onbekend"),
                     "approver": (man.get("release") or {}).get("approver") or "",
                     "zip_sha256": man.get("zip_sha256", ""), "complete": man.get("complete"),
                     "evidence_complete": (man.get("status") or {}).get("evidence_complete"),
                     "release_criteria_met": (man.get("status") or {}).get("release_criteria_met"),
                     "independently_approved": (man.get("status") or {}).get("independently_approved")})
    if a.json:
        out_json(rows)
        return 0
    print("Releases%s: %d" % (" vanaf %s" % a.since if a.since else "", len(rows)))
    for r in rows:
        jn = lambda v: {True: "ja", False: "nee", None: "?"}.get(v, str(v))
        print("%-12s %s  checks %-15s goedkeurder %-15s bewijs %-3s eisen %-3s onafh. %-8s zip %s" % (
            r["version"], r["date"] or "?", r["checks"], r["approver"] or "ONTBREEKT", jn(r["evidence_complete"]),
            jn(r["release_criteria_met"]), jn(r["independently_approved"]), r["zip_sha256"][:16] or "-"))
    return 0


def sample_checks(v, man, rd, zip_dir=None):
    res = []
    zp = os.path.join(zip_dir, v, "evidence.zip") if zip_dir else None
    if zp and not os.path.isfile(zp):
        zp = os.path.join(zip_dir, "%s-evidence.zip" % v)
    res += nl.verify_release(rd, zp if zp and os.path.isfile(zp) else None)
    man = man or {}
    c = man.get("checks") or {}
    st = c.get("status")
    if st == "passed":
        res.append(("PASS", "checks geslaagd of onder uitzondering", "0 fouten, %s onder uitzondering" % c.get("excepted")))
    else:
        res.append(("FAIL", "checks geslaagd of onder uitzondering",
                    "status %s%s" % (st or "onbekend", ", %s fouten" % c["errors"] if c.get("errors") else "")))
    if (man.get("exceptions") or {}).get("expired"):
        res.append(("FAIL", "geen verlopen uitzonderingen", "%d verlopen" % man["exceptions"]["expired"]))
    r = man.get("release") or {}
    res.append(("PASS" if r.get("approver") else "FAIL", "goedkeurder vastgelegd", r.get("approver") or "ontbreekt"))
    res.append(("PASS" if r.get("rollback") else "FAIL", "terugdraaiplan vastgelegd",
                (r.get("rollback") or "ontbreekt")[:60]))
    ch = man.get("changes") or {}
    if ch.get("prs"):
        ok = ch.get("prs_meeting_review_requirement", 0) == ch.get("prs")
        res.append(("PASS" if ok else "WARN", "PR's met vereiste reviewers",
                    "%s van %s (bron: %s)" % (ch.get("prs_meeting_review_requirement"), ch.get("prs"), man.get("review_source"))))
    return res


def cmd_steekproef(a, root, choices):
    frm, _, to = (a.period or "..").partition("..")
    pool = releases_in(root, frm or None, to or None)
    if not pool:
        print("Steekproef: geen releases in periode %s." % a.period)
        return 1
    seed = a.seed if a.seed is not None else random.SystemRandom().randrange(1, 10 ** 6)
    pick = sorted(random.Random(seed).sample(pool, min(a.n, len(pool))), key=lambda r: r[0])
    print("Steekproef: %d van %d releases in %s (seed %d; herhaal met --seed %d)" % (
        len(pick), len(pool), a.period, seed, seed))
    fails, report = 0, []
    for v, man, rd in pick:
        res = sample_checks(v, man, rd, a.zip_dir)
        verdict = "FAIL" if any(s == "FAIL" for s, _, _ in res) else "PASS"
        fails += verdict == "FAIL"
        report.append({"version": v, "result": verdict, "items": [{"status": s, "item": i, "detail": d} for s, i, d in res]})
        if not a.json:
            print("\n%s  %s" % (v, verdict))
            for s, i, d in res:
                print("  %-4s %-40s %s" % (s, i, d))
    if a.json:
        out_json({"period": a.period, "seed": seed, "population": len(pool), "sample": report})
    else:
        print("\nResultaat: %d PASS, %d FAIL van %d getrokken releases." % (len(pick) - fails, fails, len(pick)))
    return 1 if fails else 0


def cmd_verify(a, root, choices):
    rd = os.path.join(nl.releases_dir(root), a.version)
    if not os.path.isdir(rd):
        nl.die("verify: no docs/releases/%s" % a.version)
    res = nl.verify_release(rd, a.zip)
    bad = any(s == "FAIL" for s, _, _ in res)
    if a.json:
        out_json({"version": a.version, "result": "FAIL" if bad else "PASS",
                  "items": [{"status": s, "item": i, "detail": d} for s, i, d in res]})
    else:
        print("Verificatie %s: %s" % (a.version, "FAIL" if bad else "PASS"))
        for s, i, d in res:
            print("  %-4s %-40s %s" % (s, i, d))
    return 1 if bad else 0


def cmd_sessions(a, root, choices):
    since = a.since + "T00:00:00+00:00" if a.since and len(a.since) == 10 else a.since
    until = a.until + "T23:59:59+00:00" if a.until and len(a.until) == 10 else a.until
    ss = nl.agent_sessions(root, since=since, until=until)
    rows = [{"file": n, "session_id": s.get("session_id"), "tool": s.get("tool"), "started": s.get("started"),
             "ended": s.get("ended"), "models": s.get("models") or [], "turns": s.get("turns"),
             "tool_calls": sum((s.get("tool_counts") or {}).values()), "files_touched": len(s.get("files_touched") or []),
             "denials": s.get("denials") or 0, "stop_hook_returns": s.get("stop_hook_returns") or 0,
             "git_head_end": s.get("git_head_end")} for n, s, _ in ss]
    tot = nl.session_totals(ss)
    if a.json:
        out_json({"sessions": rows, "totals": tot})
        return 0
    print("AI-agentsessies%s: %d (bron docs/agent-sessions/)" % (" vanaf %s" % a.since if a.since else "", len(rows)))
    for r in rows:
        print("%-16s %-8s %-28s beurten %-4s tools %-5s bestanden %-4s weigeringen %-3s stop-hook %-3s head %s" % (
            (r["ended"] or "")[:16], (r["session_id"] or "")[:8], ",".join(r["models"])[:28] or "-", r["turns"],
            r["tool_calls"], r["files_touched"], r["denials"], r["stop_hook_returns"], (r["git_head_end"] or "-")[:10]))
    print("Totaal: %d toolaanroepen, %d bestanden, %d weigeringen, %d stop-hook-terugmeldingen; modellen: %s" % (
        tot["tool_calls"], tot["files_touched"], tot["denials"], tot["stop_hook_returns"], ", ".join(tot["models"]) or "-"))
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(prog="tools/audit", description="Query git history and docs/releases/ the way a NEN "
                                 "7510 auditor samples: changes, AI share, agent sessions, exceptions, releases, steekproef, verify.")
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("changes", help="changes to a path (glob) or to all critical paths, with reviewers")
    p.add_argument("--path", default="critical", help="glob like 'javasource/*', or 'critical' (REVIEW.md tier + model)")
    p.add_argument("--since"), p.add_argument("--until")
    p = sub.add_parser("ai", help="AI-assisted commits (Assisted-by or AI co-author) and their review count")
    p.add_argument("--since"), p.add_argument("--until")
    p = sub.add_parser("sessions", help="AI agent sessions recorded in docs/agent-sessions/ (SessionEnd hook)")
    p.add_argument("--since"), p.add_argument("--until")
    p = sub.add_parser("exceptions", help="rows of checks/exceptions.tsv (exit 1 with --expired when any expired)")
    p.add_argument("--expired", action="store_true")
    p = sub.add_parser("releases", help="releases with check status, approver and evidence hash")
    p.add_argument("--since"), p.add_argument("--until")
    p = sub.add_parser("steekproef", help="random sample of releases, each verified like an auditor would")
    p.add_argument("--period", default="..", help="<from>..<to> (YYYY-MM-DD; either side may be empty)")
    p.add_argument("--n", type=int, default=5)
    p.add_argument("--seed", type=int, help="seed for a reproducible sample (printed on every run)")
    p.add_argument("--zip-dir", help="folder with downloaded evidence zips (<dir>/<version>/evidence.zip or <dir>/<version>-evidence.zip)")
    p = sub.add_parser("verify", help="recompute every hash of one release")
    p.add_argument("version")
    p.add_argument("--zip", help="path to evidence.zip when it is not in docs/releases/<version>/")
    for sp in sub.choices.values():
        sp.add_argument("--json", action="store_true", help="machine-readable output")
    a = ap.parse_args(argv)
    root = nl.project_root()
    if a.cmd in ("changes", "ai") and not nl.git_ok(root):
        nl.die("audit: %s is not a git repository" % root)
    choices = nl.read_choices(root)
    return {"changes": cmd_changes, "ai": cmd_ai, "sessions": cmd_sessions, "exceptions": cmd_exceptions, "releases": cmd_releases,
            "steekproef": cmd_steekproef, "verify": cmd_verify}[a.cmd](a, root, choices)


if __name__ == "__main__":
    sys.exit(main())
