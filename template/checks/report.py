#!/usr/bin/env python3
"""Merge the parts of check.sh into readable lines, and optionally one SARIF 2.1.0 file and one JSON file.

Usage: report.py <workdir> [--root app-root] [--mode fast|full] [--sarif out.sarif] [--json out.json]
<workdir> holds appcheck.sarif (mendix app check), nen.txt (the rule run's show lines), bsn.json (bsn-scan.py) and
optionally vuln.json (vuln-scan.py, full mode), secrets.json (secret-scan.py), timing.json, version.txt and
incomplete.txt (one "source|reason" line per part that could not run). From <app-root>/checks it reads:
  exceptions.tsv         accepted findings (docs/CONTRACTS.md): reported with excepted: true, they do not fail the run.
                         An expired row is an EXC001 error, a row with an empty field an EXC002 error; neither excepts.
  dossier-entities.txt   must equal the set of persistent [NEN7513]-tagged entities the rule run printed ("#dossier|...";
                         non-persistent copies and input forms inherit their classification and are not listed):
                         every difference is an NEN013 error. A line "<Entity> identity" marks the patient identity
                         entity; that set must equal the [PATIENT-IDENTITY]-marked entities ("#identity|...").
Prints one line per finding: CODE severity Location: message (control X). Notes and info are left out.
Exit 0 = no error (excepted ones do not count), 1 = at least one error finding, 2 = a part is missing or unreadable,
or a part could not run (incomplete.txt): then the summary says INCOMPLETE, never "0 errors", because the findings
are partial and a count would read as a pass.
"""
import datetime, json, os, re, sys

NEN_RULES_URI = "checks/nen-rules/"
CW8437 = re.compile(r"The entity '([^']+)' has no access rule")
EXC_FIELDS = ["rule", "target", "reason", "owner", "approved_by", "expires"]


def finding(code, severity, loc, message, control, source, **extra):
    f = {"code": code, "severity": severity, "loc": loc, "message": message, "control": control, "source": source}
    f.update(extra)
    return f


def load_appcheck(path, own_modules):
    if not os.path.exists(path):
        return None, []
    log = json.load(open(path, encoding="utf-8"))
    out = []
    for run in log.get("runs", []):
        for r in run.get("results", []):
            sev = r.get("properties", {}).get("severity") or r.get("level", "note")
            if sev not in ("error", "warning"):
                continue
            mod = r.get("properties", {}).get("module")
            if sev == "warning" and own_modules and mod and mod not in own_modules:
                continue  # a warning in a Marketplace module: not yours to fix
            loc = "app"
            for l in r.get("locations", []):
                for ll in l.get("logicalLocations", []):
                    loc = ll.get("fullyQualifiedName") or ll.get("name") or loc
            out.append(finding(r.get("ruleId", "?"), sev, loc, r.get("message", {}).get("text", ""), None, "appcheck"))
    return log, out


def load_nen(path):
    out, modules, dossier, identity = [], set(), None, None
    seen = set()
    for raw in open(path, encoding="utf-8"):
        raw = raw.strip()
        if not raw:
            continue
        if raw.startswith('"') and raw.endswith('"'):
            raw = json.loads(raw)  # the run prints each finding as a Scheme string; its escapes are JSON's
        if raw.startswith("#modules|"):
            modules |= set(raw.split("|", 1)[1].split())
            continue
        if raw.startswith("#dossier|"):
            dossier = set(raw.split("|", 1)[1].split()) | (dossier or set())
            continue
        if raw.startswith("#identity|"):
            identity = set(raw.split("|", 1)[1].split()) | (identity or set())
            continue
        parts = raw.split("|")
        if len(parts) != 5 or raw in seen:
            continue
        seen.add(raw)
        code, sev, loc, msg, control = parts
        out.append(finding(code, sev, loc, msg, control, "nen"))
    return out, modules, dossier, identity


def read_lines(path):
    rows = []
    for n, line in enumerate(open(path, encoding="utf-8"), 1):
        s = line.rstrip("\n").rstrip("\r")
        if s.strip() and not s.lstrip().startswith("#"):
            rows.append((n, s))
    return rows


def dossier_findings(root, tagged, identity=None):
    """NEN013 (b): the tagged set must equal checks/dossier-entities.txt, and the [PATIENT-IDENTITY]-marked set the
    lines with a second word "identity" (NEN033 skips those entities, so only a person may mark one)."""
    if tagged is None:
        return []
    path = os.path.join(root, "checks", "dossier-entities.txt")
    rel = "checks/dossier-entities.txt"
    if not os.path.exists(path):
        if not tagged:
            return []
        return [finding("NEN013", "error", rel, "missing: list the %d [NEN7513]-tagged entities in it (%s)"
                        % (len(tagged), ", ".join(sorted(tagged))), "5.12/NEN 7513", "nen")]
    rows = [s.split() for _, s in read_lines(path)]
    out = []
    # "none identity" (setup identity_entity=none, v0.3.8): a person chose to store no patient data, the source system
    # leads. Then no persistent [NEN7513] entity and no [PATIENT-IDENTITY] mark may exist at all, so the choice cannot
    # quietly hide stored patient data.
    if any(len(r) > 1 and r[0].lower() == "none" and r[1].lower() == "identity" for r in rows):
        for e in sorted(tagged):
            out.append(finding("NEN013", "error", e, "persistent [NEN7513] entity, while %s says the app stores no patient "
                               "data (identity_entity=none): store nothing, or let a person change that choice by PR "
                               "(setup --set identity_entity=<Module.Entity>)" % rel, "5.12/NEN 7513", "nen"))
        for e in sorted(identity or set()):
            out.append(finding("NEN013", "error", e, "marked [PATIENT-IDENTITY], while %s says identity_entity=none" % rel,
                               "5.12/NEN 7513", "nen"))
        return out
    listed = {r[0] for r in rows}
    if identity is not None:
        listed_id = {r[0] for r in rows if len(r) > 1 and r[1].lower() == "identity"}
        for e in sorted(identity - listed_id):
            out.append(finding("NEN013", "error", e, "marked [PATIENT-IDENTITY] but not listed as \"%s identity\" in %s: "
                               "a person decides by PR (identity entities may be read under an XPath, NEN033)" % (e, rel),
                               "5.12/NEN 7513", "nen"))
        for e in sorted(listed_id - identity):
            out.append(finding("NEN013", "error", e, "listed as identity in %s but not marked [PATIENT-IDENTITY]: put the "
                               "marker back, or change the list by PR" % rel, "5.12/NEN 7513", "nen"))
    for e in sorted(tagged - listed):
        out.append(finding("NEN013", "error", e, "tagged [NEN7513] but not listed in %s: add it by PR" % rel,
                           "5.12/NEN 7513", "nen"))
    for e in sorted(listed - tagged):
        out.append(finding("NEN013", "error", e, "listed in %s but not a persistent [NEN7513]-tagged entity: put the tag "
                           "back, or remove it from the list by PR (a removed tag switches the dossier rules off; a "
                           "non-persistent copy is never listed)" % rel,
                           "5.12/NEN 7513", "nen"))
    return out


def load_exceptions(root, today):
    """Returns (valid exceptions, all rows for the report, EXC findings)."""
    path = os.path.join(root, "checks", "exceptions.tsv")
    rel = "checks/exceptions.tsv"
    if not os.path.exists(path):
        return [], [], []
    valid, rows, out = [], [], []
    for n, line in read_lines(path):
        fields = line.split("\t")
        if [f.strip() for f in fields[:6]] == EXC_FIELDS:
            continue  # header
        fields = (fields + [""] * 6)[:6] if len(fields) < 6 else fields[:6]
        row = dict(zip(EXC_FIELDS, [f.strip() for f in fields]))
        row["used"] = False
        rows.append(row)
        loc = "%s:%d" % (rel, n)
        empty = [k for k in EXC_FIELDS if not row[k]]
        if empty:
            out.append(finding("EXC002", "error", loc, "exception row has empty field(s): %s; it excepts nothing"
                               % ", ".join(empty), "5.36", "exceptions"))
            continue
        try:
            expires = datetime.date.fromisoformat(row["expires"])
        except ValueError:
            out.append(finding("EXC002", "error", loc, "expires is not a date (YYYY-MM-DD): %s; it excepts nothing"
                               % row["expires"], "5.36", "exceptions"))
            continue
        if expires < today:
            out.append(finding("EXC001", "error", loc, "exception %s %s expired on %s (owner %s): renew it by PR with "
                               "a new approval, or fix the finding" % (row["rule"], row["target"], row["expires"],
                                                                      row["owner"]), "5.36", "exceptions"))
            continue
        valid.append(row)
    return valid, rows, out


def apply_exceptions(findings, valid):
    for f in findings:
        f["excepted"] = False
        for x in valid:
            if x["rule"] == f["code"] and x["target"] in ("*", f["loc"]):
                f["excepted"] = True
                f["exception"] = x
                x["used"] = True
                break


def rule_file(code):
    if code in ("NEN003", "NEN004", "NEN005", "NEN006"):
        return NEN_RULES_URI + "NEN003-006.scm"
    if code.startswith("EXC"):
        return "checks/exceptions.tsv"
    if code.startswith("VULN"):
        return "checks/vuln-scan.py"
    if code.startswith("SECR"):
        return "checks/secret-scan.py"
    return NEN_RULES_URI + code + ".scm" if code.startswith("NEN") else "checks/bsn-scan.py"


def sarif_result(f):
    res = {"ruleId": f["code"], "level": f["severity"] if f["severity"] in ("error", "warning") else "note",
           "message": {"text": f["message"] + (" (control %s)" % f["control"] if f["control"] else "")},
           "properties": {"severity": f["severity"], "control": f["control"], "source": f["source"]}}
    if f.get("file"):
        res["locations"] = [{"physicalLocation": {"artifactLocation": {"uri": f["file"]},
                                                  "region": {"startLine": f["line"]}}}]
    else:
        res["locations"] = [{"logicalLocations": [{"name": f["loc"], "fullyQualifiedName": f["loc"], "kind": "document"}]}]
    if f.get("excepted"):
        x = f["exception"]
        res["suppressions"] = [{"kind": "external", "status": "accepted",
                                "justification": "%s (owner %s, approved by %s, until %s; checks/exceptions.tsv)"
                                % (x["reason"], x["owner"], x["approved_by"], x["expires"])}]
    return res


def main(argv):
    if not argv:
        sys.stderr.write(__doc__)
        return 2
    work = argv[0]
    opt = lambda name, default=None: argv[argv.index(name) + 1] if name in argv and argv.index(name) + 1 < len(argv) else default
    sarif_out, json_out = opt("--sarif"), opt("--json")
    root, mode = opt("--root", os.path.dirname(work)), opt("--mode", "full")
    today = datetime.date.today()
    try:
        nen, modules, tagged, identity = load_nen(os.path.join(work, "nen.txt"))
        log, app = load_appcheck(os.path.join(work, "appcheck.sarif"), modules)
        bsn = json.load(open(os.path.join(work, "bsn.json"), encoding="utf-8"))
        extra = []
        for part, source in (("vuln.json", "vuln"), ("secrets.json", "secrets")):
            p = os.path.join(work, part)
            for x in (json.load(open(p, encoding="utf-8")) if os.path.exists(p) else []):
                x["source"] = source
                extra.append(x)
        valid, exc_rows, exc_findings = load_exceptions(root, today)
        incomplete = []
        ip = os.path.join(work, "incomplete.txt")
        if os.path.exists(ip):
            for line in open(ip, encoding="utf-8"):
                if line.strip():
                    src, _, why = line.strip().partition("|")
                    incomplete.append({"source": src, "reason": why})
    except (OSError, ValueError) as e:
        sys.stderr.write("report: cannot read a part: %s\n" % e)
        return 2
    for b in bsn:
        b["loc"] = "%s:%d" % (b["file"], b["line"])
        b["source"] = "bsn"
    nen = nen + dossier_findings(root, tagged, identity)
    content = (tagged or set()) - (identity or set())
    for f in app:   # expected: dossier content entities get no access rule (NEN033); say so, so nobody adds one
        m = CW8437.search(f["message"]) if f["code"] == "CW8437" else None
        if m and m.group(1) in content:
            f["message"] += (" [expected: dossier content entity without access rule (NEN033); do not add a rule, show "
                             "copies from a [DOSSIER-VIEW] microflow]")
    order = {"error": 0, "warning": 1}
    for x in extra:
        x["loc"] = x.get("target") or "%s:%d" % (x["file"], x["line"])
    vuln = [x for x in extra if x["source"] == "vuln"]
    secrets = [x for x in extra if x["source"] == "secrets"]
    own = sorted(nen, key=lambda f: (f["code"], f["loc"])) + bsn + secrets + vuln
    everything = sorted(app, key=lambda f: (order.get(f["severity"], 2), f["code"])) + own
    apply_exceptions(everything, valid)
    for f in exc_findings:
        f["excepted"] = False
    everything += exc_findings
    own += exc_findings
    rank = lambda f: (1 if f["excepted"] else 0, order.get(f["severity"], 2))
    for f in sorted(everything, key=rank):   # errors first: a long warning list never hides them
        ctl = " (control %s)" % f["control"] if f["control"] else ""
        if f["excepted"]:
            x = f["exception"]
            print("%s excepted(%s) %s: %s%s [exception until %s, owner %s: %s]"
                  % (f["code"], f["severity"], f["loc"], f["message"], ctl, x["expires"], x["owner"], x["reason"]))
        else:
            print("%s %s %s: %s%s" % (f["code"], f["severity"], f["loc"], f["message"], ctl))
    live = [f for f in everything if not f["excepted"]]
    errors = sum(1 for f in live if f["severity"] == "error")
    warnings = sum(1 for f in live if f["severity"] == "warning")
    excepted = sum(1 for f in everything if f["excepted"])
    if sarif_out:
        merged = log or {"version": "2.1.0", "$schema": "https://json.schemastore.org/sarif-2.1.0.json", "runs": []}
        for run in merged.get("runs", []):  # app check results that an exception covers
            for r in run.get("results", []):
                for f in app:
                    if f["excepted"] and r.get("ruleId") == f["code"] and f["loc"] in json.dumps(r.get("locations", [])):
                        r["suppressions"] = sarif_result(f)["suppressions"]
        codes = sorted({f["code"] for f in own})
        merged.setdefault("runs", []).append({
            "tool": {"driver": {"name": "nen7510-harness", "informationUri": "https://www.nen.nl/nen-7510-1-2024-nl-325059",
                                "rules": [{"id": c, "helpUri": rule_file(c)} for c in codes]}},
            "results": [sarif_result(f) for f in own]})
        with open(sarif_out, "w", encoding="utf-8") as fh:
            json.dump(merged, fh, indent=1)
    if json_out:
        timing = {}
        if os.path.exists(os.path.join(work, "timing.json")):
            timing = json.load(open(os.path.join(work, "timing.json"), encoding="utf-8"))
        version = "dev"
        if os.path.exists(os.path.join(work, "version.txt")):
            version = open(os.path.join(work, "version.txt"), encoding="utf-8").read().strip() or "dev"
        doc = {"harness_version": version, "app": root,
               "generated": datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat(),
               "mode": mode, "summary": {"errors": errors, "warnings": warnings, "excepted": excepted},
               "findings": [{"rule": f["code"], "severity": f["severity"], "target": f["loc"], "message": f["message"],
                             "control": f["control"], "source": f["source"], "excepted": f["excepted"]}
                            for f in everything],
               "exceptions": exc_rows, "timing_s": timing, "incomplete": incomplete}
        with open(json_out, "w", encoding="utf-8") as fh:
            json.dump(doc, fh, indent=1, ensure_ascii=False)
    counts = ("%d errors, %d warnings, %d excepted (app check %d, NEN rules %d, BSN scan %d, secret scan %d, "
              "vuln scan %d, exceptions %d)" % (errors, warnings, excepted, len(app), len(nen), len(bsn), len(secrets),
                                                len(vuln), len(exc_findings)))
    if incomplete:
        print("summary: INCOMPLETE - %s; findings below are partial (%d listed, not a pass)"
              % ("; ".join("%s could not run (%s)" % (i["source"], i["reason"] or "tool error") for i in incomplete),
                 len(live)))
        return 2
    print("summary: " + counts)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
