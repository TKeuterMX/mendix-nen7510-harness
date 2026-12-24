"""tools/kwartaalrapport: write docs/rapportages/<quarter>.md, the "verbetering" (improvement) answer for the auditor.

Sources (no log store of its own): docs/releases/*/manifest.json, git history, checks/exceptions.tsv,
docs/logreview/*.csv, docs/verbeteracties.md, and the profile frequencies in tools/data/profiles.json.

Input contract: docs/logreview/*.csv  (UTF-8, comma-separated, header line required)
    date,type,reviewer,outcome
    2027-01-06,noodtoegang,@privacy,ok
    2027-01-31,steekproef,@privacy,afwijking: medewerker opende dossier familielid; incident INC-12
  date      YYYY-MM-DD on which the review was done
  type      noodtoegang | steekproef | patientverzoek | hercertificering | hersteltest | pentest |
            directiebeoordeling | uitzonderingen   (other values are reported as "overig")
  reviewer  who did the review (name or handle)
  outcome   starts with ok | afwijking | incident; free text may follow after ':'
  The app's log module (or the Advanced Audit Trail / SIEM export) can produce one row per completed review; a person
  may also add rows by hand. One file per month or per type is fine: all *.csv files are read.

Input contract: docs/verbeteracties.md  (a Markdown table; extra columns are kept)
    | id | datum | bron | actie | eigenaar | deadline | status |
  status: open | bezig | gesloten (gesloten/afgerond/done count as closed)
"""
import argparse
import csv
import datetime as dt
import glob
import os
import re
import sys

sys.dont_write_bytecode = True  # keep tools/ clean (protected path, checked by hash)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import nenlib as nl  # noqa: E402

LOGTYPES = ["noodtoegang", "steekproef", "patientverzoek", "hercertificering", "hersteltest", "pentest",
            "directiebeoordeling", "uitzonderingen"]
CLOSED = {"gesloten", "afgerond", "done", "closed"}
VERBETER_TEMPLATE = """# Verbeteracties (NEN 7510-1 10.1, 10.2)

Bevindingen uit logcontrole, steekproef, audit, incidenten, pentest en directiebeoordeling, met eigenaar en deadline.
`tools/kwartaalrapport` toont de open acties.

| id | datum | bron | actie | eigenaar | deadline | status |
|---|---|---|---|---|---|---|
"""
LOGREVIEW_TEMPLATE = "date,type,reviewer,outcome\n"


def quarter_bounds(q):
    m = re.match(r"^(\d{4})Q([1-4])$", q or "")
    if not m:
        nl.die("kwartaalrapport: --quarter must look like 2027Q1")
    y, n = int(m.group(1)), int(m.group(2))
    start = dt.date(y, 3 * n - 2, 1)
    end = (dt.date(y + 1, 1, 1) if n == 4 else dt.date(y, 3 * n + 1, 1)) - dt.timedelta(days=1)
    return start, end


def current_quarter():
    t = nl.today()
    return "%dQ%d" % (t.year, (t.month - 1) // 3 + 1)


def read_logreviews(root, start, end):
    rows, errors = [], []
    for path in sorted(glob.glob(os.path.join(root, "docs", "logreview", "*.csv"))):
        with open(path, encoding="utf-8", newline="") as f:
            rd = csv.DictReader(f)
            if not rd.fieldnames or not {"date", "type", "reviewer", "outcome"} <= {h.strip() for h in rd.fieldnames}:
                errors.append("%s: kopregel moet date,type,reviewer,outcome zijn" % os.path.basename(path))
                continue
            for i, r in enumerate(rd, 2):
                r = {k.strip(): (v or "").strip() for k, v in r.items() if k}
                d = nl.parse_date(r.get("date"))
                if not d:
                    errors.append("%s:%d: ongeldige datum %r" % (os.path.basename(path), i, r.get("date")))
                    continue
                if start <= d <= end:
                    r["d"] = d
                    r["kind"] = r["type"].lower() if r["type"].lower() in LOGTYPES else "overig"
                    r["result"] = (r["outcome"].split(":")[0].strip().lower() or "?")
                    rows.append(r)
    return rows, errors


def read_actions(root):
    text = nl.read_text(os.path.join(root, "docs", "verbeteracties.md"))
    if text is None:
        return None
    header, rows = None, []
    for line in text.splitlines():
        if not line.strip().startswith("|"):
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if all(re.match(r"^:?-+:?$", c) for c in cells if c):
            continue
        if header is None:
            header = [c.lower() for c in cells]
            continue
        rows.append(dict(zip(header, cells)))
    return rows


def build(root, q, choices, profiles):
    start, end = quarter_bounds(q)
    prof = choices.get("profile")
    rels = []
    for v, man, rd in nl.list_releases(root):
        d = nl.parse_date((man or {}).get("generated", ""))
        if d and start <= d <= end:
            rels.append((v, man or {}))
    commits = nl.git_commits(since=start.isoformat(), until=end.isoformat(), root=root) if nl.git_ok(root) else []
    nm = [c for c in commits if not c["merge"]]
    ai = [c for c in nm if c["ai"]]
    source, prs = nl.review_data(commits, choices, start.isoformat())
    if source == "github":
        prs = [p for p in prs if nl.parse_date(p.get("merged_at")) and start <= nl.parse_date(p["merged_at"]) <= end]
    logs, log_errors = read_logreviews(root, start, end)
    exc = nl.read_exceptions(root)
    actions = read_actions(root)

    L = ["# Kwartaalrapportage informatiebeveiliging ontwikkeling: %s\n" % q,
         "Periode %s t/m %s. Gegenereerd door `tools/kwartaalrapport` op %s uit git-historie, `docs/releases/`, "
         "`checks/exceptions.tsv`, `docs/logreview/*.csv` en `docs/verbeteracties.md`. Profiel: %s.\n" % (
             start, end, nl.today(), profiles["labels"].get(prof, "_niet gekozen_")),
         "## Kerncijfers\n"]
    complete = sum(1 for _, m in rels if m.get("complete"))
    indep = sum(1 for _, m in rels if (m.get("status") or {}).get("independently_approved") is True)
    req_ok = sum(1 for p in prs if len(p["approvers"]) >= p["required_reviewers"])
    L.append(nl.md_table(["Indicator", "Waarde"], [
        ["Releases", "%d (bewijs compleet en release-eisen voldaan: %d; onafhankelijk goedgekeurd: %d)" % (len(rels), complete, indep)],
        ["Commits (zonder merges)", len(nm)],
        ["Aandeel AI-ondersteund (`Assisted-by`)", "%d (%.0f%%)" % (len(ai), 100.0 * len(ai) / len(nm) if nm else 0)],
        ["Wijzigingen tier critical", sum(1 for c in nm if c["tier"] == "critical")],
        ["Pull/merge requests met vereiste reviewers", ("%d van %d" % (req_ok, len(prs))) if prs else
         ("geen" if source != "none" else "niet beschikbaar, leg handmatig vast")],
        ["Reviewbron", {"github": "GitHub (gh)", "trailers": "Reviewed-by-trailers", "none": "geen"}[source]],
        ["Uitgevoerde log- en beheercontroles", len(logs)],
    ]))
    L.append("\n## Trend checks per release (8.28)\n")
    if rels:
        L.append(nl.md_table(["Release", "Datum", "Checks", "Fouten", "Waarschuwingen", "Onder uitzondering",
                              "Verlopen uitzonderingen", "Goedkeurder"],
                             [[v, m.get("generated", "")[:10], (m.get("checks") or {}).get("status"),
                               (m.get("checks") or {}).get("errors"), (m.get("checks") or {}).get("warnings"),
                               (m.get("checks") or {}).get("excepted"), (m.get("exceptions") or {}).get("expired"),
                               (m.get("release") or {}).get("approver") or "**ontbreekt**"] for v, m in rels]))
    else:
        L.append("Geen releases in dit kwartaal.")
    L.append("\n## Review-dekking (8.4, 8.32)\n")
    if prs:
        short = [p for p in prs if len(p["approvers"]) < p["required_reviewers"]]
        L.append("%d van %d wijzigingsverzoeken hadden de vereiste reviewers (critical 2, routine 1)." % (req_ok, len(prs)))
        if short:
            L.append("")
            L.append(nl.md_table(["PR/merge", "Titel", "Tier", "Goedgekeurd door", "Vereist"],
                                 [["#%s" % p["number"] if p["number"] else p["merge_commit"][:8], p["title"], p["tier"],
                                   ", ".join(p["approvers"]) or "-", p["required_reviewers"]] for p in short]))
    else:
        L.append("Geen reviewgegevens: %s." % ("geen merges in dit kwartaal" if source != "none" else
                                               "geen gh/GitHub en geen Reviewed-by-trailers; leg reviews handmatig vast"))
    L.append("\n## AI-gebruik (8.25)\n")
    unrev = [c for c in ai if c["tier"] != "exploration" and not c["reviewed_by"] and source == "none"]
    L.append("%d van %d commits zijn AI-ondersteund. Tools en modellen: %s." % (
        len(ai), len(nm), ", ".join(sorted({x for c in ai for x in (c["assisted_by"] or c["co_authored_by"])})) or "-"))
    if unrev:
        L.append("Voor %d AI-commits is geen review vastgelegd." % len(unrev))
    L.append("\n## Uitzonderingen (8.28)\n")
    if exc is None:
        L.append("Geen `checks/exceptions.tsv`.")
    else:
        exp = [e for e in exc if nl.parse_date(e.get("expires")) and nl.parse_date(e["expires"]) < end]
        soon = [e for e in exc if nl.parse_date(e.get("expires")) and end <= nl.parse_date(e["expires"]) < end + dt.timedelta(days=90)]
        L.append("Actief: %d. Verlopen op %s: %d. Vervallen in het volgende kwartaal: %d." % (
            len(exc) - len(exp), end, len(exp), len(soon)))
        if exp:
            L.append("")
            L.append(nl.md_table(["Regel", "Doel", "Eigenaar", "Vervallen"],
                                 [[e.get("rule"), e.get("target"), e.get("owner"), e.get("expires")] for e in exp]))
    L.append("\n## Log- en beheercontroles (8.15, 8.16, NEN 7513)\n")
    acts = profiles["activities"]
    prow = []
    for key, act in acts.items():
        done = [r for r in logs if r["kind"] == act["logtype"]]
        exp_n = (profiles["profiles"].get(prof, {}).get(key) or {}).get("per_quarter")
        if exp_n is None:
            status = "n.v.t. dit kwartaal" if not done else "uitgevoerd"
        else:
            status = "voldoet" if len(done) >= exp_n else "**achter**"
        prow.append([act["name"], len(done), "-" if exp_n is None else ">= %d" % exp_n,
                     sum(1 for r in done if r["result"] in ("afwijking", "incident")), status])
    pv = [r for r in logs if r["kind"] == "patientverzoek"]
    prow.append(["Verzoeken van patiënten (wie zag mijn dossier)", len(pv), "-",
                 sum(1 for r in pv if r["result"] in ("afwijking", "incident")), "op verzoek"])
    L.append(nl.md_table(["Controle", "Uitgevoerd", "Verwacht (profiel, voorstel)", "Afwijkingen/incidenten", "Status"], prow))
    dev = [r for r in logs if r["result"] in ("afwijking", "incident")]
    if dev:
        L.append("\nAfwijkingen en incidenten:\n")
        L.append(nl.md_table(["Datum", "Type", "Door", "Uitkomst"], [[r["d"], r["type"], r["reviewer"], r["outcome"]] for r in dev]))
    if not logs:
        L.append("\nGeen regels in `docs/logreview/*.csv` voor dit kwartaal. Exporteer de uitgevoerde controles uit de "
                 "logmodule of leg ze handmatig vast (kolommen date,type,reviewer,outcome).")
    for e in log_errors:
        L.append("- Invoerfout: %s" % e)
    L.append("\n## Open verbeteracties (NEN 7510-1 10.1)\n")
    if actions is None:
        L.append("Geen `docs/verbeteracties.md` (maak aan met `tools/kwartaalrapport --init`).")
    else:
        op = [r for r in actions if (r.get("status") or "").lower() not in CLOSED]
        late = [r for r in op if nl.parse_date(r.get("deadline")) and nl.parse_date(r["deadline"]) < nl.today()]
        L.append("Open: %d, waarvan over de deadline: %d. Gesloten totaal: %d." % (len(op), len(late), len(actions) - len(op)))
        if op:
            L.append("")
            L.append(nl.md_table(["id", "actie", "eigenaar", "deadline", "status"],
                                 [[r.get("id"), r.get("actie"), r.get("eigenaar"),
                                   (r.get("deadline") or "") + (" (**te laat**)" if r in late else ""), r.get("status")] for r in op]))
    L.append("\n## Directiebeoordeling (NEN 7510-1 9.3)\n")
    L.append("In te vullen door de directie met de security officer. Datum: ____  Aanwezig: ____\n")
    L.append("**Inputs (9.3.2)**\n")
    L.append(nl.md_table(["Onderwerp", "Bron in dit rapport", "Toelichting"], [
        ["a. Status acties uit vorige directiebeoordelingen", "Open verbeteracties", ""],
        ["b. Wijzigingen in externe en interne kwesties", "Wijzigingen in `keuzes.md` (tools/audit changes --path keuzes.md)", ""],
        ["c. Wijzigingen in behoeften en verwachtingen van belanghebbenden", "-", ""],
        ["d. Feedback over de prestaties: afwijkingen en corrigerende maatregelen", "Log- en beheercontroles, uitzonderingen", ""],
        ["d. Resultaten van monitoring en meting", "Kerncijfers, trend checks per release, review-dekking", ""],
        ["d. Auditresultaten", "Steekproef: tools/audit steekproef --period %s..%s" % (start, end), ""],
        ["d. Vervulling van de doelstellingen", "-", ""],
        ["e. Feedback van belanghebbenden", "Patiëntverzoeken, meldingen", ""],
        ["f. Resultaten risicobeoordeling en status risicobehandelplan", "ISMS van de organisatie", ""],
        ["g. Kansen voor continue verbetering", "AI-gebruik, review-dekking", ""],
    ]))
    L.append("\n**Outputs (9.3.3)**\n")
    L.append(nl.md_table(["Besluit", "Eigenaar", "Deadline", "Naar verbeteracties (id)"],
                         [["Kansen voor verbetering: ", "", "", ""], ["Wijzigingen in het ISMS of de harnaskeuzes: ", "", "", ""],
                          ["Benodigde middelen: ", "", "", ""]]))
    L.append("\nAkkoord directie: ____________________  Datum: ________")
    return "\n".join(L) + "\n"


def main(argv=None):
    ap = argparse.ArgumentParser(prog="tools/kwartaalrapport", description="Write docs/rapportages/<quarter>.md: trends, "
                                 "review coverage, AI share, log reviews, open improvement actions, management review.")
    ap.add_argument("--quarter", help="e.g. 2027Q1 (default: the current quarter)")
    ap.add_argument("--stdout", action="store_true", help="print instead of writing the file")
    ap.add_argument("--init", action="store_true", help="create docs/verbeteracties.md and docs/logreview/ templates if missing")
    a = ap.parse_args(argv)
    root = nl.project_root()
    if a.init:
        p = os.path.join(root, "docs", "verbeteracties.md")
        if not os.path.exists(p):
            nl.write_text(p, VERBETER_TEMPLATE)
            print("written docs/verbeteracties.md")
        p = os.path.join(root, "docs", "logreview", "logreview.csv")
        if not glob.glob(os.path.join(root, "docs", "logreview", "*.csv")):
            nl.write_text(p, LOGREVIEW_TEMPLATE)
            print("written docs/logreview/logreview.csv")
        return 0
    q = a.quarter or current_quarter()
    text = build(root, q, nl.read_choices(root), nl.load_data("profiles.json"))
    if a.stdout:
        sys.stdout.write(text)
        return 0
    out = os.path.join(root, "docs", "rapportages", "%s.md" % q)
    nl.write_text(out, text)
    print("written %s" % os.path.relpath(out, root))
    return 0


if __name__ == "__main__":
    sys.exit(main())
