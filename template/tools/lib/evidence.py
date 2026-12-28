"""tools/evidence <version>: build the release evidence pack (docs/CONTRACTS.md, "Release evidence").

Writes docs/releases/<version>/summary.md + manifest.json (committed) and docs/releases/<version>/evidence.zip (attach
to the release; a .gitignore next to it keeps it out of git). Every file in the zip is hashed into manifest.json; the
sha256 of evidence.zip and of manifest.json are stated in summary.md, so a later change to either is detectable.

Only the official Mendix CLI (`mendix`) is used for the model, read-only (`mendix script run`, never save!).
Exit 0 = release criteria met (docs/CONTRACTS.md), 1 = pack written but not release-eligible (unmet criteria on
stderr), 2 = usage or tool error.
"""
import argparse
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

sys.dont_write_bytecode = True  # keep tools/ clean (protected path, checked by hash)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import nenlib as nl  # noqa: E402

LIB = os.path.dirname(os.path.abspath(__file__))
FIXED_ZIP_TIME = (2020, 1, 1, 0, 0, 0)


def jdump(o):
    return (json.dumps(o, indent=2, ensure_ascii=False, sort_keys=False) + "\n").encode("utf-8")


# --- checks ----------------------------------------------------------------------------------------------------------

def run_checks(root, a, work):
    """(checks dict, sarif bytes or None). Reuses --checks-json/--checks-sarif when given (CI already ran them)."""
    if a.checks_json:
        try:
            data = json.loads(nl.read_text(a.checks_json) or "")
        except ValueError:
            return {"status": "niet uitgevoerd", "reason": "--checks-json is geen geldige JSON"}, None
        sarif = open(a.checks_sarif, "rb").read() if a.checks_sarif and os.path.isfile(a.checks_sarif) else None
        return data, sarif
    script = os.path.join(root, "checks", "check.sh")
    if not os.path.isfile(script):
        return {"status": "niet uitgevoerd", "reason": "checks/check.sh niet gevonden"}, None
    jf, sf = os.path.join(work, "checks.json"), os.path.join(work, "checks.sarif")
    p = subprocess.run(["bash", script, "--json", jf, "--sarif", sf, root], capture_output=True, text=True)
    sarif = open(sf, "rb").read() if os.path.isfile(sf) else None
    if os.path.isfile(jf):
        try:
            data = json.loads(nl.read_text(jf))
            data.setdefault("exit_code", p.returncode)
            return data, sarif
        except ValueError:
            pass
    tail = (p.stderr or p.stdout).strip().splitlines()[-5:]
    return {"status": "niet uitgevoerd", "reason": "checks/check.sh gaf geen JSON (exit %d)" % p.returncode,
            "exit_code": p.returncode, "output_tail": tail}, sarif


def checks_status(data):
    """'passed', 'failed' or 'niet uitgevoerd' plus counts."""
    s = data.get("summary")
    if not isinstance(s, dict):
        return {"status": data.get("status", "niet uitgevoerd"), "errors": None, "warnings": None, "excepted": None,
                "reason": data.get("reason")}
    st = "passed" if (s.get("errors") or 0) == 0 and data.get("exit_code", 0) in (0, 1) else "failed"
    if data.get("exit_code") == 2:
        st = "failed"
    return {"status": st, "errors": s.get("errors"), "warnings": s.get("warnings"), "excepted": s.get("excepted")}


# --- model inventory (official Mendix CLI) ---------------------------------------------------------------------------

def mendix_inventory(root, skip):
    """Role matrix, modules, widgets and Mendix version via `mendix script run` (read-only)."""
    if skip:
        return {"status": "niet beschikbaar", "reason": "overgeslagen met --no-mendix"}
    mprs = sorted(f for f in os.listdir(root) if f.endswith(".mpr"))
    if not mprs:
        return {"status": "niet beschikbaar", "reason": "geen app (.mpr) in de projectmap"}
    mendix = shutil.which("mendix") or os.path.expanduser("~/.local/bin/mendix")
    if not os.path.isfile(mendix):
        return {"status": "niet beschikbaar", "reason": "officiële Mendix CLI 'mendix' niet geïnstalleerd"}
    mpr = os.path.join(root, mprs[0])
    script = nl.read_text(os.path.join(LIB, "inventory.scm"))
    script += '\n(inv-line "mendix" (inv-assq-val \'version (cddr (app-version %s))))\n"inventory-done"\n' % json.dumps(mpr)
    with tempfile.NamedTemporaryFile("w", suffix=".scm", delete=False) as f:
        f.write(script)
        sp = f.name
    try:
        env = dict(os.environ, DENO_NO_UPDATE_CHECK="1")
        p = subprocess.run([mendix, "script", "run", mpr, sp, "--lines-only", "--value", "--output-limit", "20000000",
                            "--time", "600", "--fuel", "1000000000"], capture_output=True, text=True, env=env)
    finally:
        os.unlink(sp)
    if p.returncode != 0 or '"inventory-done"' not in p.stdout:
        return {"status": "niet beschikbaar", "reason": "mendix script run faalde (exit %d): %s" %
                (p.returncode, " ".join((p.stderr or p.stdout).strip().splitlines()[-3:]))}
    inv = {"status": "ok", "source": "mendix script run (read-only)", "mendix_version": None, "security_level": None,
           "anonymous_role": None, "user_roles": {}, "access": [], "modules": [], "widgets": []}
    for line in p.stdout.splitlines():
        line = line.strip()
        if not line.startswith('"NENINV|'):
            continue
        try:
            s = json.loads(line)
        except ValueError:
            s = line.strip('"')
        f = s.split("|")[1:]
        kind = f[0]
        if kind == "level":
            inv["security_level"] = f[1]
        elif kind == "anonymous":
            inv["anonymous_role"] = f[1]
        elif kind == "userrole":
            inv["user_roles"][f[1]] = f[2].split() if len(f) > 2 else []
        elif kind == "access":
            inv["access"].append({"entity": f[1], "role": f[2], "rights": f[3].split(), "xpath": "|".join(f[4:])})
        elif kind == "module":
            inv["modules"].append({"name": f[1], "marketplace": f[2] == "true", "version": f[3] or None})
        elif kind == "widget":
            inv["widgets"].append({"id": f[1], "name": f[2], "version": f[3], "package": f[4] if len(f) > 4 else ""})
        elif kind == "mendix":
            inv["mendix_version"] = f[1]
    return inv


def role_matrix(inv):
    if inv.get("status") != "ok":
        return {"status": inv["status"], "reason": inv.get("reason")}
    return {"status": "ok", "source": inv["source"], "mendix_version": inv["mendix_version"],
            "security_level": inv["security_level"], "anonymous_role": inv["anonymous_role"],
            "user_roles": inv["user_roles"], "access": inv["access"]}


def access_key(r):
    return "%s / %s" % (r["entity"], r["role"] or "(geen rol)")


def role_matrix_diff(cur, prev, prev_name):
    L = ["# Wijzigingen in rollen en toegang\n"]
    if cur.get("status") != "ok":
        L.append("Rolmatrix van deze release niet beschikbaar: %s. Leg de rolmatrix handmatig vast." % cur.get("reason"))
        return "\n".join(L) + "\n", None
    if prev is None:
        L.append("Geen vorige rolmatrix gevonden%s: deze release is de nulmeting. Controleer de volledige matrix in "
                 "`role-matrix.json`." % (" (%s)" % prev_name if prev_name else ""))
        return "\n".join(L) + "\n", None
    if prev.get("status") != "ok":
        L.append("Vorige rolmatrix (%s) was niet beschikbaar; vergelijk handmatig." % prev_name)
        return "\n".join(L) + "\n", None
    changes = []
    if cur.get("security_level") != prev.get("security_level"):
        changes.append(["beveiligingsniveau", prev.get("security_level"), cur.get("security_level")])
    if cur.get("anonymous_role") != prev.get("anonymous_role"):
        changes.append(["anonieme rol", prev.get("anonymous_role") or "-", cur.get("anonymous_role") or "-"])
    pu, cu = prev.get("user_roles", {}), cur.get("user_roles", {})
    for u in sorted(set(pu) | set(cu)):
        if pu.get(u) != cu.get(u):
            changes.append(["gebruikersrol " + u, " ".join(pu.get(u, [])) or "(bestond niet)",
                            " ".join(cu.get(u, [])) or "(verwijderd)"])
    fmt = lambda r: " ".join(r["rights"]) + (" XPath " + r["xpath"] if r.get("xpath") else "") if r else "(geen)"
    pa = {access_key(r): r for r in prev.get("access", [])}
    ca = {access_key(r): r for r in cur.get("access", [])}
    for k in sorted(set(pa) | set(ca)):
        if fmt(pa.get(k)) != fmt(ca.get(k)):
            changes.append(["toegang " + k, fmt(pa.get(k)), fmt(ca.get(k))])
    L.append("Vergeleken met %s.\n" % prev_name)
    if changes:
        L.append(nl.md_table(["Onderdeel", "Was", "Wordt"], changes))
        L.append("\nElke wijziging hier is tier *critical* (REVIEW.md): controleer dat de pull request twee reviewers had.")
    else:
        L.append("Geen wijzigingen in beveiligingsniveau, gebruikersrollen of entiteitstoegang.")
    return "\n".join(L) + "\n", len(changes)


def load_previous_matrix(root, prev, a, choices):
    """role-matrix.json from the previous release's evidence.zip (local, --previous-zip, or gh release download)."""
    cands = [a.previous_zip] if a.previous_zip else []
    if prev:
        cands.append(os.path.join(nl.releases_dir(root), prev, "evidence.zip"))
    for zp in cands:
        if zp and os.path.isfile(zp):
            try:
                with zipfile.ZipFile(zp) as z:
                    return json.loads(z.read("role-matrix.json")), "release %s (%s)" % (prev, os.path.relpath(zp, root))
            except (KeyError, ValueError, zipfile.BadZipFile):
                continue
    if prev and nl.gh_available(choices):
        tmp = tempfile.mkdtemp()
        p = subprocess.run(["gh", "release", "download", prev, "-p", "evidence.zip", "-D", tmp], capture_output=True,
                           cwd=root)
        zp = os.path.join(tmp, "evidence.zip")
        if p.returncode == 0 and os.path.isfile(zp):
            with zipfile.ZipFile(zp) as z:
                return json.loads(z.read("role-matrix.json")), "GitHub-release %s" % prev
    return None, None


# --- SBOM --------------------------------------------------------------------------------------------------------------

JAR = re.compile(r"^(.+?)-(\d[\w.\-]*)\.jar$")


def worktree_version(root):
    """Commit and dirty state of the work tree the inventory was read from. Dirty = tracked changes anywhere, or
    untracked model files (new MPR v2 documents)."""
    try:
        head = nl.git("rev-parse", "HEAD", root=root).strip()
        dirty = bool(nl.git("status", "--porcelain", "--untracked-files=no", root=root).strip() or
                     nl.git("status", "--porcelain", "--", "*.mpr", "mprcontents", root=root).strip())
        return {"commit": head, "dirty": dirty}
    except RuntimeError:
        return {"commit": None, "dirty": None}


def sbom(root, inv, harness_version):
    comps = []
    for d, kind in (("userlib", "jar"), ("widgets", "mpk")):
        p = os.path.join(root, d)
        if not os.path.isdir(p):
            continue
        for f in sorted(os.listdir(p)):
            fp = os.path.join(p, f)
            if not os.path.isfile(fp) or not f.endswith("." + kind):
                continue
            if kind == "jar":
                m = JAR.match(f)
                name, ver = (m.group(1), m.group(2)) if m else (f[:-4], None)
                comps.append({"type": "library", "name": name, "version": ver, "purl": None,
                              "hashes": [{"alg": "SHA-256", "content": nl.sha256_file(fp)}],
                              "properties": [{"name": "mendix:file", "value": "userlib/" + f}]})
            else:
                w = next((x for x in inv.get("widgets", []) if x.get("package") == "widgets/" + f), None)
                comps.append({"type": "library", "name": (w or {}).get("id") or f[:-4],
                              "version": (w or {}).get("version"),
                              "hashes": [{"alg": "SHA-256", "content": nl.sha256_file(fp)}],
                              "properties": [{"name": "mendix:file", "value": "widgets/" + f},
                                             {"name": "mendix:kind", "value": "pluggable-widget"}]})
    for m in inv.get("modules", []):
        comps.append({"type": "library" if m["marketplace"] else "application", "name": m["name"],
                      "version": m.get("version"), "properties": [
                          {"name": "mendix:kind", "value": "marketplace-module" if m["marketplace"] else "app-module"}]})
    for c in comps:
        if c.get("purl") is None:
            c.pop("purl", None)
        if c.get("version") is None:
            c.pop("version", None)
    return {"bomFormat": "CycloneDX", "specVersion": "1.5", "version": 1,
            "metadata": {"timestamp": nl.now_iso(),
                         "component": {"type": "application", "name": os.path.basename(root),
                                       "version": inv.get("mendix_version") and "Mendix " + inv["mendix_version"]},
                         "tools": [{"name": "nen7510-harness tools/evidence", "version": harness_version}],
                         "properties": [{"name": "mendix:modules-source",
                                         "value": "mendix script run" if inv.get("status") == "ok" else
                                         "niet beschikbaar: %s" % inv.get("reason")}]},
            "components": comps}


# --- changes -----------------------------------------------------------------------------------------------------------

def release_ref(root, version):
    """The release tag when it exists, else HEAD (evidence built before tagging)."""
    try:
        nl.git("rev-parse", "--verify", "-q", "refs/tags/%s^{commit}" % version, root=root)
        return version
    except RuntimeError:
        return "HEAD"


def collect_changes(root, version, prev, choices):
    ref = release_ref(root, version)
    rng = "%s..%s" % (prev, ref) if prev else ref
    commits = nl.git_commits(rev_range=rng, root=root)
    since = None
    if prev:
        try:
            since = nl.git("log", "-1", "--format=%aI", prev, root=root).strip()[:10]
        except RuntimeError:
            since = None
    source, prs = nl.review_data(commits, choices, since)
    shas = {c["sha"] for c in commits}
    if source == "github":
        prs = [p for p in prs if p.get("merge_commit") in shas]
    for p in prs:
        p["meets_requirement"] = len(p["approvers"]) >= p["required_reviewers"]
    non_merge = [c for c in commits if not c["merge"]]
    out = {"range": rng, "previous_release": prev, "review_source": source,
           "review_note": {"github": "PR- en reviewgegevens uit GitHub (gh)",
                           "trailers": "reviewers uit Reviewed-by/Approved-by-trailers in de commits (handmatige vastlegging)",
                           "none": "niet beschikbaar, leg handmatig vast (geen gh/GitHub en geen Reviewed-by-trailers)"}[source],
           "commits": commits, "pull_requests": prs,
           "stats": {"commits": len(non_merge), "merges": len(commits) - len(non_merge),
                     "ai_assisted": sum(1 for c in non_merge if c["ai"]),
                     "critical": sum(1 for c in non_merge if c["tier"] == "critical"),
                     "model_changes": sum(1 for c in non_merge if c["model_change"]),
                     "authors": sorted({c["author"] for c in non_merge}),
                     "prs": len(prs), "prs_meeting_review_requirement": sum(1 for p in prs if p["meets_requirement"])}}
    return out


# --- main --------------------------------------------------------------------------------------------------------------

def ask(label, value, interactive):
    if value is not None:
        return value
    if interactive:
        try:
            return input("%s: " % label).strip()
        except EOFError:
            return ""
    return ""


def harness_version(root):
    for line in (nl.read_text(os.path.join(root, ".nen7510-harness")) or "").splitlines():
        if line.startswith("version="):
            return line.split("=", 1)[1].strip()
    return "onbekend"


# --- acceptance tests (tools/acceptance) and agent sessions -----------------------------------------------------------

def tests_source(root, a):
    """--tests, else docs/releases/_current/tests.json (tools/acceptance), else tests/results.json (older layout)."""
    if a.tests:
        return a.tests
    for rel in (os.path.join("docs", "releases", "_current", "tests.json"), os.path.join("tests", "results.json")):
        p = os.path.join(root, rel)
        if os.path.isfile(p):
            return p
    return None


def tests_status(raw):
    """Status of a tests.json: tools/acceptance format ({results, summary, zap}) or a bare {passed, failed} count."""
    if raw is None:
        return {"status": "niet aangeleverd"}
    try:
        d = json.loads(raw.decode("utf-8"))
    except ValueError:
        return {"status": "niet uitgevoerd", "reason": "tests.json is geen geldige JSON"}
    s = d.get("summary") if isinstance(d.get("summary"), dict) else d
    out = {"status": d.get("status"), "passed": s.get("passed"), "failed": s.get("failed"), "skipped": s.get("skipped", 0),
           "generated": d.get("generated"), "zap": (d.get("zap") or {}).get("status") if isinstance(d.get("zap"), dict) else None,
           "reason": d.get("reason"), "commit": d.get("commit"), "dirty": d.get("dirty"), "model_sig": d.get("model_sig"),
           "tool": d.get("tool"), "n_results": len(d.get("results") or [])}
    if out["status"] not in ("passed", "failed", "niet uitgevoerd"):
        out["status"] = "niet uitgevoerd" if s.get("passed") is None else ("failed" if s.get("failed") else "passed")
    if isinstance(d.get("zap"), dict) and d["zap"].get("status") == "uitgevoerd":
        out["zap_counts"] = {k: d["zap"].get(k, 0) for k in ("high", "medium", "low", "info")}
    out["failed_tests"] = [{"spec": r.get("spec"), "test": r.get("test"), "error": (r.get("error") or "").splitlines()[0][:200]
                            if r.get("error") else ""} for r in d.get("results", []) if r.get("status") == "failed"][:20]
    return out


# v0.3.5 (review H06): a green NEN038 (SSO/MFA) or NEN035 (published services with patient data) shows the model is
# prepared; it does not show that the identity provider enforces MFA for this app or that a receiver accepted the mTLS
# exchange. "In gebruik genomen" needs a human-supplied record: --commissioned sso-mfa=<tenant policy export> or
# exchange=<receiver approval>; the file goes into evidence.zip as commissioning/<key>-<name>.
COMMISSION = (("sso-mfa", "NEN038", "SSO en MFA bij de identiteitsprovider",
               "export van het IdP-beleid (voorwaardelijke toegang/MFA voor deze app) uit de doelomgeving"),
              ("exchange", "NEN035", "Gepubliceerde services met patiëntgegevens (mTLS/OAuth)",
               "akkoord van de ontvanger met certificaat/client-id en een geslaagde uitwisseling in de doelomgeving"))


def commissioning(choices, checks, given):
    """Per external control: niet van toepassing / niet voorbereid / voorbereid / in gebruik genomen."""
    choices = choices or {}
    findings = checks.get("findings") if isinstance(checks.get("findings"), list) else None
    out = []
    for key, rule, label, needs in COMMISSION:
        if key == "sso-mfa":
            applies = choices.get("sso_by_agent") != "no" and choices.get("mfa") != "none-with-reason"
        else:
            applies = choices.get("rest_auth_patient_data") not in (None, "", "none")
        if not applies:
            out.append({"control": key, "rule": rule, "label": label, "status": "niet van toepassing", "evidence": None,
                        "needs": needs})
            continue
        if findings is None:
            prepared, why = False, "checks niet uitgevoerd"
        else:
            open_f = [f for f in findings if f.get("rule") == rule and f.get("severity") == "error" and not f.get("excepted")]
            prepared, why = not open_f, ("%s groen" % rule) if not open_f else "%s: %d open fout(en)" % (rule, len(open_f))
        ev = given.get(key)
        if ev and prepared:
            st = "in gebruik genomen"
        elif prepared:
            st = "voorbereid"
        else:
            st = "niet voorbereid"
        out.append({"control": key, "rule": rule, "label": label, "status": st, "detail": why,
                    "evidence": os.path.basename(ev) if ev else None, "needs": needs})
    return out


def load_release_profile(choices):
    """Release criteria of the organisation profile (tools/data/profiles.json, key release_criteria)."""
    prof = (choices or {}).get("profile") or "middel"
    try:
        with open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "data", "profiles.json"),
                  encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        data = {}
    crit = (data.get("release_criteria") or {}).get(prof) or {"acceptance_tests": "required", "zap": "optional"}
    return prof, crit


def release_status(rel, cstat, tstat, rm, exc, changes, crit, missing, inv=None):
    """The four states of docs/CONTRACTS.md: generated, evidence complete, release criteria met, independently approved.

    Missing, stale, skipped or inconclusive mandatory evidence keeps a pack from release eligibility; the pack itself is
    still written, so it can be used for investigation."""
    zap_req = crit.get("zap") == "required"
    inv = inv or {}
    if rm.get("status") != "ok":
        inv_ok, inv_detail = False, rm.get("status") or "niet beschikbaar"
    elif inv.get("commit") != rel["commit"] or inv.get("dirty") is not False:
        inv_ok, inv_detail = False, "inventaris niet van de vrijgegeven commit (%s%s)" % (
            (inv.get("commit") or "zonder commit")[:12], ", werkmap gewijzigd" if inv.get("dirty") else "")
    else:
        inv_ok, inv_detail = True, "van commit %s" % rel["commit"][:12]
    zc = tstat.get("zap_counts") or {}
    tests_ran = tstat["status"] in ("passed", "failed") and tstat.get("tool") == "tools/acceptance" and bool(tstat.get("n_results"))
    tests_req = crit.get("acceptance_tests") == "required"
    bound = bool(tests_ran and tstat.get("commit") and tstat["commit"] == rel["commit"] and tstat.get("dirty") is False)
    if tstat["status"] in ("passed", "failed") and not tests_ran:
        bound_detail = "tests.json komt niet van tools/acceptance of bevat geen testresultaten"
    elif not tests_ran:
        bound_detail = "geen uitgevoerde acceptatietests"
    elif not tstat.get("commit"):
        bound_detail = "tests.json noemt geen commit (oude tools/acceptance?): niet te koppelen aan de release"
    elif tstat["commit"] != rel["commit"]:
        bound_detail = "getest op %s, vrijgegeven commit is %s" % (tstat["commit"][:12], rel["commit"][:12])
    elif tstat.get("dirty") is not False:
        bound_detail = "getest met niet-gecommitte wijzigingen in de werkmap"
    else:
        bound_detail = "getest op de vrijgegeven commit %s" % rel["commit"][:12]
    crits = [
        ("Modelchecks uitgevoerd en geslaagd", cstat["status"] == "passed", cstat["status"]),
        ("Acceptatietests uitgevoerd en geslaagd", (tests_ran and tstat["status"] == "passed") or (not tests_ran and not tests_req),
         (tstat["status"] if tests_ran else bound_detail) if tests_ran or tests_req else "niet vereist"),
        ("Geteste versie = vrijgegeven versie", bound or (not tests_ran and not tests_req), bound_detail),
        ("OWASP ZAP baseline zonder hoog risico" + (" (vereist voor dit profiel)" if zap_req else ""),
         (not zap_req) or (tstat.get("zap") == "uitgevoerd" and not zc.get("high")),
         "niet vereist" if not zap_req else (tstat.get("zap") or "niet uitgevoerd") + (", hoog %d" % zc.get("high", 0) if zc else "")),
        ("Rolmatrix en componenteninventaris van de vrijgegeven versie", inv_ok, inv_detail),
        ("Uitzonderingen volledig ingevuld en niet verlopen",
         not any(e["expired"] or e.get("incomplete") for e in (exc or [])),
         "%d verlopen, %d onvolledig" % (sum(1 for e in (exc or []) if e["expired"]),
                                         sum(1 for e in (exc or []) if e.get("incomplete")))),
        ("Doelomgeving en terugdraaiplan vastgelegd", bool(rel["target"] and rel["rollback"]),
         "ontbreekt: " + ", ".join(m for m in missing if m != "goedkeurder") if [m for m in missing if m != "goedkeurder"] else "ja"),
    ]
    complete = (cstat["status"] in ("passed", "failed") and (tests_ran or crit.get("acceptance_tests") != "required")
                and (not zap_req or tstat.get("zap") == "uitgevoerd") and inv_ok and not missing)
    met = all(ok for _, ok, _ in crits)
    st = changes["stats"]
    norm = lambda x: re.sub(r"[^a-z0-9]", "", (x or "").lower().split("@")[0].lstrip("@"))
    tokens = lambda x: {t for t in re.split(r"[^a-z0-9]+", (x or "").lower().lstrip("@")) if len(t) >= 3}
    ids = set()
    for c in changes.get("commits", []):
        ids |= {norm(c.get("author")), norm(c.get("email"))}
    ids.discard("")
    ap = rel["approver"]
    ap_tok = tokens(ap)
    near = [c.get("author") for c in changes.get("commits", []) if ap_tok & (tokens(c.get("author")) | tokens((c.get("email") or "").split("@")[0]))]
    if not ap:
        approved, adetail = False, "geen goedkeurder vastgelegd"
    elif norm(ap) in ids:
        approved, adetail = False, "goedkeurder %s is ook auteur van wijzigingen in deze release" % ap
    elif near:
        approved, adetail = "onbekend", "goedkeurder %s lijkt op auteur %s: controleer handmatig of het een ander persoon is" % (ap, near[0])
    elif changes["review_source"] == "none":
        approved, adetail = "onbekend", "goedkeurder vastgelegd; reviews niet te controleren (geen GitHub of trailers)"
    elif st.get("model_changes") and not st["prs"]:
        approved, adetail = "onbekend", "modelwijzigingen zonder PR- of reviewgegevens"
    elif st["prs"] and st["prs_meeting_review_requirement"] < st["prs"]:
        approved, adetail = False, "%d van %d PR's zonder het vereiste aantal reviewers" % (
            st["prs"] - st["prs_meeting_review_requirement"], st["prs"])
    else:
        approved, adetail = True, "goedkeurder %s is geen auteur; reviews voldoen" % rel["approver"]
    return {"generated": True, "evidence_complete": complete, "release_criteria_met": met,
            "independently_approved": approved, "approval_detail": adetail,
            "criteria": [{"criterion": c, "met": ok, "detail": d} for c, ok, d in crits]}


def tag_date(tag, root):
    if not tag:
        return None
    try:
        return nl.git("for-each-ref", "--format=%(creatordate:iso-strict)", "refs/tags/" + tag, root=root).strip() or None
    except RuntimeError:
        return None


def main(argv=None):
    ap = argparse.ArgumentParser(prog="tools/evidence", description="Build the NEN 7510 release evidence pack: "
                                 "docs/releases/<version>/summary.md, manifest.json and evidence.zip.")
    ap.add_argument("version", help="release version or tag, e.g. v1.4.0")
    ap.add_argument("--since", help="previous release tag (default: latest earlier tag that is an ancestor of HEAD)")
    ap.add_argument("--approver", help="who approved the release (name or handle)")
    ap.add_argument("--target", help="deploy target, e.g. 'Mendix Cloud productie'")
    ap.add_argument("--rollback", help="rollback plan (text or a link)")
    ap.add_argument("--checks-json", help="reuse a checks/check.sh --json result instead of running the checks")
    ap.add_argument("--checks-sarif", help="reuse a checks/check.sh --sarif result")
    ap.add_argument("--tests", help="acceptance test results to include as tests.json")
    ap.add_argument("--previous-zip", help="evidence.zip of the previous release (for the role-matrix diff)")
    ap.add_argument("--no-mendix", action="store_true", help="skip the model inventory (role matrix, modules); the pack "
                    "is then not release-eligible")
    ap.add_argument("--inventory", help="reuse a saved model inventory (inventory.json of an earlier run) instead of "
                    "running the official Mendix CLI")
    ap.add_argument("--commissioned", action="append", default=[], metavar="sso-mfa|exchange=FILE",
                    help="record that an external control is in use in the target environment, with the proof: "
                    "sso-mfa=<IdP policy export>, exchange=<receiver approval>; without it a green check counts as "
                    "'voorbereid' only (repeatable)")
    ap.add_argument("--force", action="store_true", help="overwrite an existing docs/releases/<version>/")
    a = ap.parse_args(argv)
    given = {}
    for item in a.commissioned:
        k, _, path = item.partition("=")
        if k not in [c[0] for c in COMMISSION] or not path:
            nl.die("evidence: --commissioned expects sso-mfa=FILE or exchange=FILE, not %r" % item)
        if not os.path.isfile(path):
            nl.die("evidence: --commissioned %s: file not found: %s" % (k, path))
        given[k] = path
    root = nl.project_root()
    if not nl.git_ok(root):
        nl.die("evidence: %s is not a git repository" % root)
    if not re.match(r"^[\w.\-+]+$", a.version) or a.version.startswith("_"):
        nl.die("evidence: version may hold letters, digits, '.', '-', '_' and '+' only")
    rd = os.path.join(nl.releases_dir(root), a.version)
    if os.path.exists(os.path.join(rd, "manifest.json")) and not a.force:
        nl.die("evidence: %s already exists (use --force to rebuild)" % os.path.relpath(rd, root))
    choices = nl.read_choices(root)
    interactive = sys.stdin.isatty()
    rel = {"version": a.version, "approver": ask("Goedgekeurd door", a.approver, interactive),
           "target": ask("Doelomgeving", a.target, interactive),
           "rollback": ask("Terugdraaiplan", a.rollback, interactive),
           "generated": nl.now_iso(), "generated_by": os.environ.get("GITHUB_ACTOR") or os.environ.get("USER", ""),
           "commit": nl.git("rev-parse", release_ref(root, a.version) + "^{commit}", root=root).strip()}
    prev = a.since or nl.previous_tag(a.version, root)
    hv = harness_version(root)
    work = tempfile.mkdtemp(prefix="nen-evidence-")
    try:
        checks, sarif = run_checks(root, a, work)
        cstat = checks_status(checks)
        if a.inventory:
            with open(a.inventory, encoding="utf-8") as f:
                inv = json.load(f)
        else:
            inv = mendix_inventory(root, a.no_mendix)
            if inv.get("status") == "ok":
                inv.update(worktree_version(root))
        rm = role_matrix(inv)
        prev_rm, prev_src = load_previous_matrix(root, prev, a, choices)
        diff_md, n_diff = role_matrix_diff(rm, prev_rm, prev_src or prev)
        changes = collect_changes(root, a.version, prev, choices)
        exc = nl.read_exceptions(root)
        files = {
            "checks.json": jdump(checks),
            "checks.sarif": sarif if sarif is not None else jdump({"status": "niet beschikbaar",
                                                                   "reason": cstat.get("reason") or "geen SARIF"}),
            "role-matrix.json": jdump(rm), "role-matrix-diff.md": diff_md.encode("utf-8"),
            "changes.json": jdump(changes), "sbom.json": jdump(sbom(root, inv, hv)),
            "release.json": jdump(rel), "inventory.json": jdump(inv),
        }
        for name, src in (("components.md", "docs/components.md"), ("exceptions.tsv", "checks/exceptions.tsv"),
                          ("keuzes.md", "keuzes.md")):
            p = os.path.join(root, src)
            files[name] = open(p, "rb").read() if os.path.isfile(p) else (
                "# niet aanwezig: %s ontbreekt in het project\n" % src).encode("utf-8")
        comm = commissioning(choices, checks, given)
        for k, path in given.items():
            files["commissioning/%s-%s" % (k, os.path.basename(path))] = open(path, "rb").read()
        tsrc = tests_source(root, a)
        if tsrc:
            files["tests.json"] = open(tsrc, "rb").read()
        tstat = tests_status(files.get("tests.json"))
        sessions = nl.agent_sessions(root, since=tag_date(prev, root), until=rel["generated"])
        for n, _, raw in sessions:
            files["agent-sessions/" + n] = raw
        stot = nl.session_totals(sessions)
        names = sorted(files)
        buf = io.BytesIO()
        with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
            for n in names:
                zi = zipfile.ZipInfo(n, FIXED_ZIP_TIME)
                zi.compress_type = zipfile.ZIP_DEFLATED
                z.writestr(zi, files[n])
        zbytes = buf.getvalue()
        zsha = nl.sha256_bytes(zbytes)
        missing = [lbl for k, lbl in (("approver", "goedkeurder"), ("rollback", "terugdraaiplan"), ("target", "doelomgeving"))
                   if not rel[k]]
        expired = [e for e in (exc or []) if e["expired"]]
        profile, crit = load_release_profile(choices)
        status = release_status(rel, cstat, tstat, rm, exc, changes, crit, missing, inv)
        status["profile"] = profile
        manifest = {"version": a.version, "generated": rel["generated"], "commit": rel["commit"],
                    "previous_release": prev, "harness_version": hv, "zip": "evidence.zip", "zip_sha256": zsha,
                    "files": [{"name": n, "sha256": nl.sha256_bytes(files[n]), "bytes": len(files[n])} for n in names],
                    "release": {"approver": rel["approver"], "target": rel["target"], "rollback": rel["rollback"]},
                    "checks": cstat, "role_matrix": {"status": rm["status"], "changes_since_previous": n_diff},
                    "changes": changes["stats"], "review_source": changes["review_source"],
                    "exceptions": {"active": sum(1 for e in (exc or []) if not e["expired"]), "expired": len(expired)},
                    "tests": {k: v for k, v in tstat.items() if k != "failed_tests"},
                    "agent_sessions": stot,
                    "commissioning": comm,
                    "status": status,
                    "complete": status["evidence_complete"] and status["release_criteria_met"]}
        os.makedirs(rd, exist_ok=True)
        man_bytes = jdump(manifest)
        with open(os.path.join(rd, "manifest.json"), "wb") as f:
            f.write(man_bytes)
        with open(os.path.join(rd, "evidence.zip"), "wb") as f:
            f.write(zbytes)
        nl.write_text(os.path.join(rd, ".gitignore"), "evidence.zip\n")
        nl.write_text(os.path.join(rd, "summary.md"),
                      summary(a.version, rel, prev, cstat, checks, rm, n_diff, changes, exc, inv, manifest,
                              nl.sha256_bytes(man_bytes), missing, choices, tstat, sessions, stot))
    finally:
        shutil.rmtree(work, ignore_errors=True)
    print("written %s/summary.md, manifest.json, evidence.zip (sha256 %s)" % (os.path.relpath(rd, root), zsha))
    print("bewijs compleet: %s; release-eisen: %s; onafhankelijk goedgekeurd: %s" % (
        "ja" if status["evidence_complete"] else "nee", "voldaan" if status["release_criteria_met"] else "NIET voldaan",
        {True: "ja", False: "nee"}.get(status["independently_approved"], status["independently_approved"])))
    problems = ["%s ontbreekt" % m for m in missing] + [
        "%s: %s" % (c["criterion"], c["detail"]) for c in status["criteria"] if not c["met"]]
    if problems:
        print("evidence: niet vrijgeefbaar: " + "; ".join(problems), file=sys.stderr)
        return 1
    return 0


def yn(v):
    return v if v else "**ONTBREEKT**"


def summary(version, rel, prev, cstat, checks, rm, n_diff, ch, exc, inv, man, man_sha, missing, choices,
            tstat=None, sessions=(), stot=None):
    s = ch["stats"]
    L = ["# Releasebewijs %s\n" % version,
         "Gegenereerd door `tools/evidence` op %s, commit `%s`. Vorige release: %s.\n" % (
             rel["generated"], rel["commit"][:12], "`%s`" % prev if prev else "geen (eerste release)"),
         "## Vrijgave (NEN 7510 8.32)\n",
         nl.md_table(["Onderdeel", "Waarde"], [["Goedgekeurd door", yn(rel["approver"])], ["Doelomgeving", yn(rel["target"])],
                                             ["Terugdraaiplan", yn(rel["rollback"])],
                                             ["Bewijspakket volledig", "ja" if man["status"]["evidence_complete"] else "**nee**"],
                                             ["Release-eisen (profiel %s)" % man["status"]["profile"],
                                              "voldaan" if man["status"]["release_criteria_met"] else "**niet voldaan**"],
                                             ["Onafhankelijk goedgekeurd", "%s (%s)" % (
                                                 {True: "ja", False: "**nee**"}.get(man["status"]["independently_approved"],
                                                                                   "onbekend"),
                                                 man["status"]["approval_detail"])]]),
         "\n## Release-eisen\n",
         "Een pakket kan gegenereerd zijn zonder vrijgeefbaar te zijn: ontbrekend, verouderd, overgeslagen of onbeslist "
         "verplicht bewijs telt als niet voldaan. Voorstel-eisen per profiel in `tools/data/profiles.json` "
         "(`release_criteria`); de organisatie stelt ze vast.\n",
         nl.md_table(["Eis", "Voldaan", "Toelichting"], [[c["criterion"], "ja" if c["met"] else "**nee**", c["detail"] or ""]
                                                         for c in man["status"]["criteria"]]),
         "\n## Checks (8.3, 8.5, 8.9, 8.15, 8.28, 5.34)\n"]
    if cstat["status"] == "niet uitgevoerd":
        L.append("**Niet uitgevoerd:** %s. Draai `checks/check.sh` en maak het bewijs opnieuw." % (cstat.get("reason") or ""))
    else:
        L.append("Status: **%s**. Fouten: %s, waarschuwingen: %s, onder uitzondering: %s." % (
            "geslaagd" if cstat["status"] == "passed" else "niet geslaagd", cstat["errors"], cstat["warnings"],
            cstat["excepted"]))
        errs = [f for f in checks.get("findings", []) if f.get("severity") == "error" and not f.get("excepted")]
        if errs:
            L.append("")
            L.append(nl.md_table(["Regel", "Doel", "Melding", "Maatregel"],
                                 [[f.get("rule"), f.get("target"), f.get("message"), f.get("control")] for f in errs[:20]]))
    L.append("\n## Acceptatietests en DAST (8.29)\n")
    tstat = tstat or {"status": "niet aangeleverd"}
    if tstat["status"] == "niet aangeleverd":
        L.append("Niet aangeleverd: geen `tests.json` (draai `tools/acceptance`, of geef `--tests`).")
    elif tstat["status"] == "niet uitgevoerd" and tstat.get("passed") is None:
        L.append("**Niet uitgevoerd:** %s." % (tstat.get("reason") or "onbekende reden"))
    else:
        L.append("Status: **%s**. Geslaagd: %s, gefaald: %s, overgeslagen: %s%s." % (
            {"passed": "geslaagd", "failed": "niet geslaagd"}.get(tstat["status"], tstat["status"]), tstat.get("passed"),
            tstat.get("failed"), tstat.get("skipped") or 0, ", gedraaid op %s" % tstat["generated"] if tstat.get("generated") else ""))
        if tstat.get("zap"):
            zc = tstat.get("zap_counts")
            L.append("- OWASP ZAP baseline: %s%s." % (tstat["zap"], " (hoog %d, middel %d, laag %d, info %d)" % (
                zc["high"], zc["medium"], zc["low"], zc["info"]) if zc else ""))
        if tstat.get("failed_tests"):
            L.append("")
            L.append(nl.md_table(["Spec", "Test", "Fout"], [[t["spec"], t["test"], t["error"]] for t in tstat["failed_tests"]]))
    L.append("\n## Wijzigingen sinds de vorige release (8.25, 8.32)\n")
    L.append("- Commits: %d (waarvan %d met AI-ondersteuning, `Assisted-by`), merges: %d." % (s["commits"], s["ai_assisted"], s["merges"]))
    L.append("- Tier *critical*: %d commits, waarvan %d modelwijzigingen (.mpr/mprcontents)." % (s["critical"], s["model_changes"]))
    L.append("- Auteurs: %s." % (", ".join(s["authors"]) or "-"))
    L.append("- Review: %s." % ch["review_note"])
    if ch["pull_requests"]:
        L.append("")
        L.append(nl.md_table(["PR", "Titel", "Tier", "Goedgekeurd door", "Vereist", "Voldoet"],
                             [["#%s" % p["number"] if p["number"] else p["merge_commit"][:8], p["title"], p["tier"],
                               ", ".join(p["approvers"]) or "-", p["required_reviewers"],
                               "ja" if p["meets_requirement"] else "**nee**"] for p in ch["pull_requests"]]))
    L.append("\n## AI-agentsessies (8.25, 8.28)\n")
    if not sessions:
        L.append("Geen sessiebestanden in `docs/agent-sessions/` sinds de vorige release.")
    else:
        L.append(nl.md_table(["Sessies", "Modellen", "Toolaanroepen", "Bestanden aangeraakt", "Weigeringen", "Stop-hook terug"],
                             [[stot["sessions"], ", ".join(stot["models"]) or "-", stot["tool_calls"], stot["files_touched"],
                               stot["denials"], stot["stop_hook_returns"]]]))
        L.append("\nDe sessiebestanden zitten in `evidence.zip` onder `agent-sessions/`.")
    L.append("\n## Rollen en toegang (8.2, 8.3)\n")
    if rm["status"] == "ok":
        L.append("Beveiligingsniveau: `%s`; anonieme rol: %s; %d gebruikersrollen; %d toegangsregels. Wijzigingen sinds "
                 "vorige release: %s (zie `role-matrix-diff.md`)." % (
                     rm["security_level"], rm["anonymous_role"] or "geen", len(rm["user_roles"]), len(rm["access"]),
                     "nulmeting" if n_diff is None else n_diff))
    else:
        L.append("**Niet beschikbaar:** %s. Leg de rolmatrix handmatig vast." % rm.get("reason"))
    L.append("\n## Ingebruikname externe beveiliging (8.5, 8.21, NEN 7512)\n")
    L.append("Een groene check betekent **voorbereid** (het model is klaar), niet **in gebruik genomen**: dat vraagt bewijs "
             "uit de doelomgeving (`tools/evidence --commissioned`).\n")
    L.append(nl.md_table(["Onderdeel", "Status", "Toelichting", "Bewijs"],
                         [[c["label"], c["status"] if c["status"] in ("in gebruik genomen", "niet van toepassing") else "**%s**" % c["status"],
                           c.get("detail") or "", c["evidence"] or ("nodig: " + c["needs"] if c["status"] != "niet van toepassing" else "")]
                          for c in man.get("commissioning", [])]))
    L.append("\n## Componenten (5.9, 8.8)\n")
    L.append("Mendix-versie: %s. Modules: %d (Marketplace: %d). Widgets: %d. Java-bibliotheken: zie `sbom.json` (CycloneDX 1.5)." % (
        inv.get("mendix_version") or "onbekend", len(inv.get("modules", [])),
        sum(1 for m in inv.get("modules", []) if m["marketplace"]), len(inv.get("widgets", []))))
    L.append("\n## Uitzonderingen (8.28)\n")
    if exc is None:
        L.append("Geen `checks/exceptions.tsv`.")
    else:
        L.append("Actief: %d, verlopen: %d." % (man["exceptions"]["active"], man["exceptions"]["expired"]))
        if exc:
            L.append("")
            L.append(nl.md_table(["Regel", "Doel", "Reden", "Eigenaar", "Goedgekeurd door", "Vervalt"],
                                 [[e.get("rule"), e.get("target"), e.get("reason"), e.get("owner"), e.get("approved_by"),
                                   e.get("expires") + (" (**verlopen**)" if e["expired"] else "")] for e in exc]))
    L.append("\n## Bestanden in evidence.zip\n")
    L.append(nl.md_table(["Bestand", "sha256"], [[f["name"], "`%s`" % f["sha256"]] for f in man["files"]]))
    L.append("\n## Integriteit\n")
    L.append("- sha256 van evidence.zip: `%s`" % man["zip_sha256"])
    L.append("- sha256 van manifest.json: `%s`" % man_sha)
    L.append("\nControleer met `tools/audit verify %s` (met evidence.zip lokaal of via `--zip <pad>`)." % version)
    return "\n".join(L) + "\n"


if __name__ == "__main__":
    sys.exit(main())
