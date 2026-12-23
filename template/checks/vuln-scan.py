#!/usr/bin/env python3
"""Vulnerability scan (NEN 7510 8.8): known vulnerabilities in the third-party code of a Mendix app, via OSV.

Inventory (read-only):
  - JARs in userlib/ and vendorlib/: groupId:artifactId:version from every META-INF/maven/**/pom.properties inside the
    jar (shaded libraries count too); without one, from the file name (artifactId-version.jar) plus a small table of
    well-known groupIds, plus userlib/*.RequiredLib; vendorlib/vendorlib-sbom.json (CycloneDX) when present.
  - Widget packages widgets/*.mpk: a package.json with a valid npm name is queried as npm; a package.xml-only widget
    has no public ecosystem and is listed as "not scanned".
  - Marketplace modules (name, version) via a read-only `mendix script run`: OSV has no Mendix ecosystem, so they
    are listed as "not scanned" (their JARs in userlib/ are scanned).
Query: OSV (POST <osv-url>/v1/querybatch, then GET /v1/vulns/<id>), answers cached for 24 hours in
<project>/.nen7510-cache/osv/. --offline <dir> matches against OSV records on disk instead (one OSV JSON per file, as in
https://osv-vulnerabilities.storage.googleapis.com/Maven/all.zip): for tests and air-gapped use.
Findings:
  VULN000 warning  OSV not reachable (proxy, offline): the scan was NOT done. Never a silent pass.
  VULN001 error    vulnerability with CVSS >= 7, or rated HIGH/CRITICAL, or not rated at all (treated as high
                   until a person reviews it)
  VULN002 warning  vulnerability rated lower
  VULN003 info     components that could not be scanned (no groupId, no public ecosystem)
Target = groupId:artifactId@version (npm: name@version), so checks/exceptions.tsv can except a finding.

Usage: vuln-scan.py [--json] [--offline DIR] [--osv-url URL] [--cache-dir DIR] [--no-cache] [--mpr FILE] [--no-mendix]
                    [project-dir]
Exit 0 = nothing above info, 1 = findings, 2 = tool error.
"""
import glob, hashlib, json, math, os, re, shutil, socket, subprocess, sys, tempfile, time, urllib.error
import urllib.request, zipfile
import xml.etree.ElementTree as ET

CONTROL = "8.8"
CACHE_TTL = 24 * 3600
TIMEOUT = 20
NPM_NAME = re.compile(r"^(@[a-z0-9][a-z0-9._~-]*/)?[a-z0-9][a-z0-9._~-]*$")
JAR_NAME = re.compile(r"^(.+?)-(\d[\w.\-]*?)(?:-(?:sources|javadoc|jar-with-dependencies))?\.jar$")
# artifactId -> groupId for jars without pom.properties (common in Mendix userlib folders).
KNOWN_GROUPS = {
    "commons-io": "commons-io", "commons-lang3": "org.apache.commons", "commons-text": "org.apache.commons",
    "commons-collections4": "org.apache.commons", "commons-compress": "org.apache.commons",
    "commons-codec": "commons-codec", "commons-fileupload": "commons-fileupload", "commons-logging": "commons-logging",
    "commons-beanutils": "commons-beanutils", "commons-collections": "commons-collections",
    "guava": "com.google.guava", "gson": "com.google.code.gson", "jsoup": "org.jsoup",
    "jackson-core": "com.fasterxml.jackson.core", "jackson-databind": "com.fasterxml.jackson.core",
    "jackson-annotations": "com.fasterxml.jackson.core", "log4j-core": "org.apache.logging.log4j",
    "log4j-api": "org.apache.logging.log4j", "log4j": "log4j", "slf4j-api": "org.slf4j",
    "httpclient": "org.apache.httpcomponents", "httpcore": "org.apache.httpcomponents", "httpmime": "org.apache.httpcomponents",
    "poi": "org.apache.poi", "poi-ooxml": "org.apache.poi", "pdfbox": "org.apache.pdfbox", "fontbox": "org.apache.pdfbox",
    "xmlsec": "org.apache.santuario", "bcprov-jdk18on": "org.bouncycastle", "bcprov-jdk15on": "org.bouncycastle",
    "bcpkix-jdk18on": "org.bouncycastle", "snakeyaml": "org.yaml", "json": "org.json", "okhttp": "com.squareup.okhttp3",
    "nimbus-jose-jwt": "com.nimbusds", "netty-all": "io.netty", "xstream": "com.thoughtworks.xstream",
    "dom4j": "org.dom4j", "spring-core": "org.springframework", "spring-web": "org.springframework",
}


# --- inventory ------------------------------------------------------------------------------------------------------

def jar_coordinates(path):
    """All (groupId, artifactId, version) found in pom.properties inside the jar."""
    out = []
    try:
        with zipfile.ZipFile(path) as z:
            for n in z.namelist():
                if n.startswith("META-INF/maven/") and n.endswith("/pom.properties"):
                    props = {}
                    for line in z.read(n).decode("utf-8", "replace").splitlines():
                        if "=" in line and not line.lstrip().startswith("#"):
                            k, v = line.split("=", 1)
                            props[k.strip()] = v.strip()
                    if props.get("groupId") and props.get("artifactId") and props.get("version"):
                        out.append((props["groupId"], props["artifactId"], props["version"]))
    except (OSError, zipfile.BadZipFile, KeyError):
        pass
    return out


def required_libs(root):
    """userlib/*.RequiredLib: jar file name -> (name, version)."""
    libs = {}
    for p in glob.glob(os.path.join(root, "userlib", "*.RequiredLib")):
        try:
            for el in ET.parse(p).getroot().iter():
                a = {k.lower(): v for k, v in el.attrib.items()}
                if a.get("filename") and a.get("version"):
                    libs[a["filename"]] = (a.get("name") or "", a["version"])
        except (OSError, ET.ParseError):
            continue
    return libs


def inventory(root, mpr, use_mendix):
    comps, unscanned = [], {"jar": [], "widget": [], "module": []}
    seen = set()

    def add(eco, name, version, where):
        key = (eco, name, version)
        if key not in seen:
            seen.add(key)
            comps.append({"ecosystem": eco, "name": name, "version": version, "where": where})

    reqlibs = required_libs(root)
    for d in ("userlib", "vendorlib"):
        for p in sorted(glob.glob(os.path.join(root, d, "**", "*.jar"), recursive=True)):
            rel = os.path.relpath(p, root)
            coords = jar_coordinates(p)
            for g, a, v in coords:
                add("Maven", "%s:%s" % (g, a), v, rel)
            if coords:
                continue
            base = os.path.basename(p)
            m = JAR_NAME.match(base)
            art, ver = (m.group(1), m.group(2)) if m else (None, None)
            if base in reqlibs:
                art, ver = (reqlibs[base][0] or art), reqlibs[base][1]
            if art and ver and art in KNOWN_GROUPS:
                add("Maven", "%s:%s" % (KNOWN_GROUPS[art], art), ver, rel + " (from file name)")
            else:
                unscanned["jar"].append(base)
    sbom = os.path.join(root, "vendorlib", "vendorlib-sbom.json")
    if os.path.exists(sbom):
        try:
            for c in json.load(open(sbom, encoding="utf-8")).get("components", []):
                g, a, v = c.get("group"), c.get("name"), c.get("version")
                if g and a and v:
                    add("Maven", "%s:%s" % (g, a), v, "vendorlib/vendorlib-sbom.json")
        except (OSError, ValueError):
            pass
    for p in sorted(glob.glob(os.path.join(root, "widgets", "*.mpk"))):
        base = os.path.basename(p)
        name = version = None
        npm = False
        try:
            with zipfile.ZipFile(p) as z:
                names = z.namelist()
                pj = [n for n in names if n.split("/")[-1] == "package.json" and n.count("/") <= 1]
                if pj:
                    d = json.loads(z.read(pj[0]).decode("utf-8", "replace"))
                    name, version = d.get("name"), d.get("version")
                    npm = bool(name and version and NPM_NAME.match(name))
                elif "package.xml" in names:
                    r = ET.fromstring(z.read("package.xml"))
                    for el in r.iter():
                        if el.tag.endswith("clientModule") or el.tag.endswith("widgetModule"):
                            name, version = el.attrib.get("name"), el.attrib.get("version")
                            break
        except (OSError, zipfile.BadZipFile, ValueError, ET.ParseError):
            pass
        if npm:
            add("npm", name, version, "widgets/" + base)
        else:
            unscanned["widget"].append("%s %s" % (name or base, version or "?"))
    if use_mendix and mpr:
        unscanned["module"] = marketplace_modules(mpr)
    return comps, unscanned


def marketplace_modules(mpr):
    """Marketplace modules via a read-only `mendix script run` (no save!). Returns ["Name version", ...]."""
    mendix = shutil.which("mendix") or os.path.expanduser("~/.local/bin/mendix")
    if not os.path.isfile(mendix):
        return []
    script = ('(import (scheme base) (mendix))\n'
              '(define (s x) (cond ((string? x) x) ((symbol? x) (symbol->string x)) ((eq? x #t) "true") ((not x) "")'
              ' (else (datum->string x))))\n'
              '(for-each (lambda (m) (if (eq? (property m \'fromAppStore #f) #t) (show (string-append "VULNMOD|"'
              ' (s (property m \'name)) "|" (s (property m \'appStoreVersion #f)))))) (modules))\n"vuln-modules-done"\n')
    fd, sp = tempfile.mkstemp(suffix=".scm")
    with os.fdopen(fd, "w") as f:
        f.write(script)
    try:
        p = subprocess.run([mendix, "script", "run", mpr, sp, "--lines-only", "--value", "--time", "300"],
                           capture_output=True, text=True, env=dict(os.environ, DENO_NO_UPDATE_CHECK="1"))
    except OSError:
        return []
    finally:
        os.unlink(sp)
    out = []
    for line in p.stdout.splitlines():
        line = line.strip()
        if line.startswith('"VULNMOD|'):
            f = json.loads(line).split("|")
            out.append("%s %s" % (f[1], f[2] or "?"))
    return out


# --- versions and severity ------------------------------------------------------------------------------------------

QUAL = {"alpha": 1, "a": 1, "beta": 2, "b": 2, "milestone": 3, "m": 3, "rc": 4, "cr": 4, "snapshot": 5,
        "": 6, "ga": 6, "final": 6, "release": 6, "sp": 7}


def vkey(v):
    return [int(t) if t.isdigit() else t.lower() for t in re.findall(r"\d+|[A-Za-z]+", v or "")]


def vcmp(a, b):
    ka, kb = vkey(a), vkey(b)
    for i in range(max(len(ka), len(kb))):
        x = ka[i] if i < len(ka) else (0 if i < len(kb) and isinstance(kb[i], int) else "")
        y = kb[i] if i < len(kb) else (0 if isinstance(x, int) else "")
        if x == y:
            continue
        if isinstance(x, int) and isinstance(y, int):
            return -1 if x < y else 1
        if isinstance(x, int):
            return 1 if y not in QUAL or QUAL[y] <= 6 else -1
        if isinstance(y, int):
            return -1 if x not in QUAL or QUAL[x] <= 6 else 1
        rx, ry = QUAL.get(x, 8), QUAL.get(y, 8)
        if rx != ry:
            return -1 if rx < ry else 1
        return -1 if x < y else 1
    return 0


def affected_entries(rec, eco, name):
    return [a for a in rec.get("affected", []) if (a.get("package") or {}).get("ecosystem") == eco
            and (a.get("package") or {}).get("name") == name]


def is_affected(rec, eco, name, version):
    for a in affected_entries(rec, eco, name):
        if version in (a.get("versions") or []):
            return True
        for r in a.get("ranges") or []:
            if r.get("type") not in ("ECOSYSTEM", "SEMVER"):
                continue
            hit = False
            for e in r.get("events") or []:
                if "introduced" in e and (e["introduced"] == "0" or vcmp(version, e["introduced"]) >= 0):
                    hit = True
                elif "fixed" in e and vcmp(version, e["fixed"]) >= 0:
                    hit = False
                elif "last_affected" in e and vcmp(version, e["last_affected"]) > 0:
                    hit = False
            if hit:
                return True
    return False


def fixed_versions(rec, eco, name, version):
    fx = set()
    for a in affected_entries(rec, eco, name):
        for r in a.get("ranges") or []:
            for e in r.get("events") or []:
                if "fixed" in e and vcmp(e["fixed"], version) > 0:
                    fx.add(e["fixed"])
    return sorted(fx, key=lambda v: vkey(v))


def _roundup(x):
    i = int(round(x * 100000))
    return i / 100000.0 if i % 10000 == 0 else (math.floor(i / 10000) + 1) / 10.0


def cvss3_score(vector):
    """CVSS v3.x base score from a vector string, or None."""
    m = dict(p.split(":", 1) for p in vector.split("/")[1:] if ":" in p)
    try:
        scope_changed = m["S"] == "C"
        cia = {"H": 0.56, "L": 0.22, "N": 0.0}
        iss = 1 - (1 - cia[m["C"]]) * (1 - cia[m["I"]]) * (1 - cia[m["A"]])
        impact = 7.52 * (iss - 0.029) - 3.25 * (iss - 0.02) ** 15 if scope_changed else 6.42 * iss
        pr = {"N": 0.85, "L": 0.68 if scope_changed else 0.62, "H": 0.5 if scope_changed else 0.27}[m["PR"]]
        expl = 8.22 * {"N": 0.85, "A": 0.62, "L": 0.55, "P": 0.2}[m["AV"]] * {"L": 0.77, "H": 0.44}[m["AC"]] * pr \
            * {"N": 0.85, "R": 0.62}[m["UI"]]
    except KeyError:
        return None
    if impact <= 0:
        return 0.0
    return _roundup(min((1.08 if scope_changed else 1.0) * (impact + expl), 10))


def rating(rec):
    """('high'|'low'|'unrated', text)."""
    labels = []
    for src in [rec.get("database_specific") or {}] + [a.get("database_specific") or {} for a in rec.get("affected", [])] \
            + [a.get("ecosystem_specific") or {} for a in rec.get("affected", [])]:
        s = src.get("severity") if isinstance(src, dict) else None
        if isinstance(s, str) and s:
            labels.append(s.upper())
    scores = []
    for s in rec.get("severity") or []:
        sc = str(s.get("score", ""))
        try:
            scores.append(float(sc))
            continue
        except ValueError:
            pass
        if sc.startswith("CVSS:3"):
            v = cvss3_score(sc)
            if v is not None:
                scores.append(v)
    if any(l in ("HIGH", "CRITICAL") for l in labels) or any(x >= 7 for x in scores):
        return "high", ("CVSS %.1f" % max(scores) if scores else "") or "/".join(sorted(set(labels)))
    if labels or scores:
        return "low", ("CVSS %.1f" % max(scores) if scores else "/".join(sorted(set(labels))))
    return "unrated", "not rated"


# --- OSV ------------------------------------------------------------------------------------------------------------

class OsvError(Exception):
    pass


class Osv:
    def __init__(self, url, cache_dir):
        self.url, self.cache = url.rstrip("/"), cache_dir

    def _cached(self, key):
        if not self.cache:
            return None
        p = os.path.join(self.cache, key + ".json")
        if os.path.exists(p) and time.time() - os.path.getmtime(p) < CACHE_TTL:
            try:
                return json.load(open(p, encoding="utf-8"))
            except ValueError:
                return None
        return None

    def _store(self, key, data):
        if self.cache:
            os.makedirs(self.cache, exist_ok=True)
            with open(os.path.join(self.cache, key + ".json"), "w", encoding="utf-8") as f:
                json.dump(data, f)

    def _http(self, path, body=None):
        req = urllib.request.Request(self.url + path, data=None if body is None else json.dumps(body).encode(),
                                     headers={"Content-Type": "application/json", "User-Agent": "nen7510-harness"})
        try:
            with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
                return json.loads(r.read().decode("utf-8"))
        except (urllib.error.URLError, socket.timeout, OSError, ValueError) as e:
            raise OsvError(str(getattr(e, "reason", e)))

    def vulns_for(self, comps):
        """{index: [OSV record]} per component."""
        ids, todo = {}, []
        for i, c in enumerate(comps):
            key = "q-" + hashlib.sha256(("%s|%s|%s" % (c["ecosystem"], c["name"], c["version"])).encode()).hexdigest()[:32]
            hit = self._cached(key)
            if hit is None:
                todo.append((i, key))
            else:
                ids[i] = hit
        for start in range(0, len(todo), 500):
            chunk = todo[start:start + 500]
            body = {"queries": [{"package": {"ecosystem": comps[i]["ecosystem"], "name": comps[i]["name"]},
                                 "version": comps[i]["version"]} for i, _ in chunk]}
            res = self._http("/v1/querybatch", body).get("results")
            if not isinstance(res, list) or len(res) != len(chunk):
                raise OsvError("unexpected answer from %s/v1/querybatch" % self.url)
            for (i, key), r in zip(chunk, res):
                ids[i] = sorted(v["id"] for v in (r or {}).get("vulns", []) if v.get("id"))
                self._store(key, ids[i])
        out = {}
        for i, vids in ids.items():
            recs = []
            for vid in vids:
                key = "v-" + re.sub(r"[^A-Za-z0-9._-]", "_", vid)
                rec = self._cached(key)
                if rec is None:
                    rec = self._http("/v1/vulns/" + vid)
                    self._store(key, rec)
                recs.append(rec)
            out[i] = recs
        return out


def offline_vulns(comps, d):
    index = {}
    for p in glob.glob(os.path.join(d, "**", "*.json"), recursive=True):
        try:
            rec = json.load(open(p, encoding="utf-8"))
        except (OSError, ValueError):
            continue
        for a in rec.get("affected", []) if isinstance(rec, dict) else []:
            pk = a.get("package") or {}
            index.setdefault((pk.get("ecosystem"), pk.get("name")), []).append(rec)
    out = {}
    for i, c in enumerate(comps):
        recs = index.get((c["ecosystem"], c["name"]), [])
        seen, hits = set(), []
        for r in recs:
            if r.get("id") not in seen and is_affected(r, c["ecosystem"], c["name"], c["version"]):
                seen.add(r.get("id"))
                hits.append(r)
        out[i] = hits
    return out


# --- main -----------------------------------------------------------------------------------------------------------

def short_list(xs, n=12):
    return ", ".join(xs[:n]) + (", ... (%d more)" % (len(xs) - n) if len(xs) > n else "")


def main(argv):
    as_json = "--json" in argv
    opts, args, i = {}, [], 0
    while i < len(argv):
        a = argv[i]
        if a in ("--offline", "--osv-url", "--cache-dir", "--mpr"):
            if i + 1 >= len(argv):
                sys.stderr.write("vuln-scan: %s needs a value\n" % a)
                return 2
            opts[a] = argv[i + 1]
            i += 2
            continue
        if a.startswith("--"):
            opts[a] = True
        else:
            args.append(a)
        i += 1
    root = os.path.abspath(args[0] if args else ".")
    if not os.path.isdir(root):
        sys.stderr.write("vuln-scan: no such directory: %s\n" % root)
        return 2
    mpr = opts.get("--mpr") or next(iter(sorted(glob.glob(os.path.join(root, "*.mpr")))), None)
    comps, unscanned = inventory(root, mpr, "--no-mendix" not in opts)
    findings = []
    vulns, engine = {}, ""
    if comps:
        if "--offline" in opts:
            if not os.path.isdir(opts["--offline"]):
                sys.stderr.write("vuln-scan: no such directory: %s\n" % opts["--offline"])
                return 2
            vulns, engine = offline_vulns(comps, opts["--offline"]), "OSV offline (%s)" % opts["--offline"]
        else:
            url = opts.get("--osv-url") or "https://api.osv.dev"
            cache = None if "--no-cache" in opts else (opts.get("--cache-dir") or os.path.join(root, ".nen7510-cache", "osv"))
            try:
                vulns, engine = Osv(url, cache).vulns_for(comps), "OSV " + url
            except OsvError as e:
                findings.append({"code": "VULN000", "severity": "warning", "target": "osv",
                                 "message": "OSV not reachable (%s), vulnerability scan not done for %d components: "
                                            "allow %s through the proxy, or run with --offline <OSV dump>"
                                            % (e, len(comps), url), "control": CONTROL})
    for i, c in enumerate(comps):
        target = "%s@%s" % (c["name"], c["version"])
        for rec in vulns.get(i, []):
            level, why = rating(rec)
            ids = [rec.get("id", "?")] + [a for a in rec.get("aliases", []) if a.startswith("CVE-")]
            fx = fixed_versions(rec, c["ecosystem"], c["name"], c["version"])
            summary = (rec.get("summary") or "").strip()
            msg = "%s (%s)%s in %s; %s" % (", ".join(ids), why, ": " + summary[:120] if summary else "", c["where"],
                                          "fixed in %s: upgrade" % fx[0] if fx else "no fixed version known: "
                                          "replace it or record an exception with a mitigation")
            if level == "unrated":
                msg += " (not rated: treated as high until a person reviews it)"
            findings.append({"code": "VULN002" if level == "low" else "VULN001",
                             "severity": "warning" if level == "low" else "error", "target": target,
                             "message": msg, "control": CONTROL})
    for kind, label in (("jar", "JARs without groupId (no pom.properties, unknown file name)"),
                        ("widget", "widget packages without a public ecosystem (no npm package.json)"),
                        ("module", "Marketplace modules (OSV has no Mendix ecosystem; their JARs are scanned)")):
        if unscanned[kind]:
            findings.append({"code": "VULN003", "severity": "info", "target": "not-scanned:" + kind,
                             "message": "%d %s, not scanned: %s" % (len(unscanned[kind]), label,
                                                                   short_list(unscanned[kind])), "control": CONTROL})
    sys.stderr.write("vuln-scan: %d components queried (%s), %d not scanned\n"
                     % (len(comps), engine or ("nothing to query" if not comps else "OSV not reached"),
                        sum(len(v) for v in unscanned.values())))
    if as_json:
        print(json.dumps(findings))
    else:
        for f in findings:
            print("%s %s %s: %s (control %s)" % (f["code"], f["severity"], f["target"], f["message"], f["control"]))
    return 1 if any(f["severity"] in ("error", "warning") for f in findings) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
