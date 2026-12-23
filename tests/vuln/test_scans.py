#!/usr/bin/env python3
"""Unit and integration tests for template/checks/vuln-scan.py and secret-scan.py (and their report.py merge).
Run: python3 -I tests/vuln/test_scans.py

The jars, OSV records and fake tokens are all built at run time, so this repository never holds a token-like literal
for a secret scanner (ours, gitleaks, GitHub push protection) to trip on.
"""
import http.server, importlib.util, json, os, random, shutil, stat, string, subprocess, sys, tempfile, threading
import unittest, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
CHECKS = os.path.join(HERE, "..", "..", "template", "checks")
VULN = os.path.join(CHECKS, "vuln-scan.py")
SECRET = os.path.join(CHECKS, "secret-scan.py")
REPORT = os.path.join(CHECKS, "report.py")


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


vuln_scan = load("vuln_scan", VULN)
secret_scan = load("secret_scan", SECRET)
rnd = random.Random(7510)


def rand(n, alphabet=string.ascii_letters + string.digits):
    return "".join(rnd.choice(alphabet) for _ in range(n))


def run(*cmd, env=None):
    p = subprocess.run([sys.executable, "-I"] + list(cmd), capture_output=True, text=True, env=env)
    return p.returncode, p.stdout, p.stderr


def make_jar(path, group, artifact, version):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("META-INF/MANIFEST.MF", "Manifest-Version: 1.0\n")
        z.writestr("META-INF/maven/%s/%s/pom.properties" % (group, artifact),
                   "#Generated\ngroupId=%s\nartifactId=%s\nversion=%s\n" % (group, artifact, version))


HIGH = {"id": "GHSA-test-high", "aliases": ["CVE-2099-0001"], "summary": "Remote code execution in hi",
        "severity": [{"type": "CVSS_V3", "score": "CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H"}],
        "affected": [{"package": {"ecosystem": "Maven", "name": "org.example:hi"},
                      "ranges": [{"type": "ECOSYSTEM", "events": [{"introduced": "0"}, {"fixed": "1.2.0"}]}]}]}
LOW = {"id": "GHSA-test-low", "aliases": ["CVE-2099-0002"], "summary": "Information exposure in lo",
       "database_specific": {"severity": "LOW"},
       "affected": [{"package": {"ecosystem": "Maven", "name": "org.example:lo"}, "versions": ["2.0"]}]}
OLD = {"id": "GHSA-test-old", "summary": "fixed long ago", "database_specific": {"severity": "CRITICAL"},
       "affected": [{"package": {"ecosystem": "Maven", "name": "org.example:clean"},
                     "ranges": [{"type": "ECOSYSTEM", "events": [{"introduced": "1.0"}, {"fixed": "3.0.1"}]}]}]}


def make_project(root):
    make_jar(os.path.join(root, "userlib", "hi-1.0.0.jar"), "org.example", "hi", "1.0.0")
    make_jar(os.path.join(root, "userlib", "lo-2.0.jar"), "org.example", "lo", "2.0")
    make_jar(os.path.join(root, "vendorlib", "clean-3.1.0.jar"), "org.example", "clean", "3.1.0")
    with zipfile.ZipFile(os.path.join(root, "userlib", "mystery.jar"), "w") as z:
        z.writestr("a.txt", "no pom here")
    os.makedirs(os.path.join(root, "widgets"))
    with zipfile.ZipFile(os.path.join(root, "widgets", "Badge.mpk"), "w") as z:
        z.writestr("package.xml", '<package xmlns="http://www.mendix.com/package/1.0/"><clientModule name="Badge" '
                                  'version="3.2.2" xmlns="http://www.mendix.com/clientModule/1.0/"/></package>')


def make_osv_dir(d):
    os.makedirs(d, exist_ok=True)
    for rec in (HIGH, LOW, OLD):
        json.dump(rec, open(os.path.join(d, rec["id"] + ".json"), "w"))


class Units(unittest.TestCase):
    def test_cvss3(self):
        self.assertEqual(vuln_scan.cvss3_score("CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H"), 9.8)
        self.assertEqual(vuln_scan.cvss3_score("CVSS:3.1/AV:N/AC:L/PR:N/UI:R/S:C/C:L/I:L/A:N"), 6.1)
        self.assertEqual(vuln_scan.cvss3_score("CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:N/I:N/A:N"), 0.0)

    def test_rating(self):
        self.assertEqual(vuln_scan.rating(HIGH)[0], "high")
        self.assertEqual(vuln_scan.rating(LOW)[0], "low")
        self.assertEqual(vuln_scan.rating({"database_specific": {"severity": "MODERATE"}})[0], "low")
        self.assertEqual(vuln_scan.rating({"id": "x"})[0], "unrated")

    def test_versions(self):
        c = vuln_scan.vcmp
        self.assertEqual(c("1.2.0", "1.10.0"), -1)
        self.assertEqual(c("2.0", "2.0.0"), 0)
        self.assertEqual(c("2.0-rc1", "2.0"), -1)
        self.assertEqual(c("2.0.1", "2.0-beta"), 1)
        self.assertTrue(vuln_scan.is_affected(OLD, "Maven", "org.example:clean", "3.0.0"))
        self.assertFalse(vuln_scan.is_affected(OLD, "Maven", "org.example:clean", "3.1.0"))
        self.assertEqual(vuln_scan.fixed_versions(HIGH, "Maven", "org.example:hi", "1.0.0"), ["1.2.0"])


class VulnScan(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.root = os.path.join(self.t, "app")
        make_project(self.root)
        self.osv = os.path.join(self.t, "osv")
        make_osv_dir(self.osv)

    def tearDown(self):
        shutil.rmtree(self.t)

    def scan(self, *extra):
        rc, out, err = run(VULN, "--json", "--no-mendix", *extra, self.root)
        return rc, json.loads(out), err

    def test_offline_high_low_clean(self):
        rc, f, err = self.scan("--offline", self.osv)
        self.assertEqual(rc, 1)
        by = {(x["code"], x["target"]): x for x in f}
        hi = by[("VULN001", "org.example:hi@1.0.0")]
        self.assertEqual(hi["severity"], "error")
        self.assertIn("CVE-2099-0001", hi["message"])
        self.assertIn("fixed in 1.2.0", hi["message"])
        self.assertIn("CVSS 9.8", hi["message"])
        self.assertEqual(by[("VULN002", "org.example:lo@2.0")]["severity"], "warning")
        self.assertFalse([x for x in f if "clean" in x["target"]], "clean jar has no live vulnerability")
        nots = [x for x in f if x["code"] == "VULN003"]
        self.assertTrue(any("mystery.jar" in x["message"] for x in nots))
        self.assertTrue(any("Badge 3.2.2" in x["message"] for x in nots))
        self.assertIn("3 components queried", err)

    def test_network_failure_is_a_warning_not_a_pass(self):
        rc, f, _ = self.scan("--osv-url", "http://127.0.0.1:9", "--no-cache")
        self.assertEqual(rc, 1)
        v0 = [x for x in f if x["code"] == "VULN000"]
        self.assertEqual(len(v0), 1)
        self.assertEqual(v0[0]["severity"], "warning")
        self.assertIn("not reachable", v0[0]["message"])

    def test_online_and_cache(self):
        records = {r["id"]: r for r in (HIGH, LOW, OLD)}
        calls = []

        class H(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def _send(self, obj):
                b = json.dumps(obj).encode()
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(b)))
                self.end_headers()
                self.wfile.write(b)

            def do_POST(self):
                calls.append(self.path)
                q = json.loads(self.rfile.read(int(self.headers["Content-Length"])))["queries"]
                res = []
                for item in q:
                    hits = [r for r in records.values() if vuln_scan.is_affected(
                        r, item["package"]["ecosystem"], item["package"]["name"], item["version"])]
                    res.append({"vulns": [{"id": r["id"]} for r in hits]} if hits else {})
                self._send({"results": res})

            def do_GET(self):
                calls.append(self.path)
                self._send(records[self.path.rsplit("/", 1)[1]])

        srv = http.server.HTTPServer(("127.0.0.1", 0), H)
        th = threading.Thread(target=srv.serve_forever, daemon=True)
        th.start()
        url = "http://127.0.0.1:%d" % srv.server_address[1]
        cache = os.path.join(self.t, "cache")
        try:
            rc, f, _ = self.scan("--osv-url", url, "--cache-dir", cache)
        finally:
            srv.shutdown()
            srv.server_close()
        self.assertEqual(rc, 1)
        self.assertEqual({x["code"] for x in f if x["code"] != "VULN003"}, {"VULN001", "VULN002"})
        self.assertIn("/v1/querybatch", calls)
        # Server gone: the 24h cache answers the same.
        rc2, f2, _ = self.scan("--osv-url", url, "--cache-dir", cache)
        self.assertEqual(sorted(json.dumps(x, sort_keys=True) for x in f2), sorted(json.dumps(x, sort_keys=True) for x in f))

    def report(self, vuln, exceptions=None):
        work = os.path.join(self.t, "work")
        os.makedirs(work, exist_ok=True)
        open(os.path.join(work, "nen.txt"), "w").close()
        open(os.path.join(work, "bsn.json"), "w").write("[]")
        open(os.path.join(work, "secrets.json"), "w").write("[]")
        open(os.path.join(work, "vuln.json"), "w").write(json.dumps(vuln))
        os.makedirs(os.path.join(self.root, "checks"), exist_ok=True)
        exc = os.path.join(self.root, "checks", "exceptions.tsv")
        if exceptions:
            open(exc, "w").write("rule\ttarget\treason\towner\tapproved_by\texpires\n" + exceptions + "\n")
        elif os.path.exists(exc):
            os.unlink(exc)
        out = os.path.join(self.t, "r.json")
        rc, txt, _ = run(REPORT, work, "--root", self.root, "--json", out, "--sarif", out + ".sarif")
        return rc, txt, json.load(open(out)), json.load(open(out + ".sarif"))

    def test_exception_suppresses_vuln001(self):
        _, f, _ = self.scan("--offline", self.osv)
        f = [x for x in f if x["code"] != "VULN002"]
        rc, txt, d, _ = self.report(f)
        self.assertEqual(rc, 1)
        self.assertTrue(any(x["rule"] == "VULN001" and x["source"] == "vuln" and not x["excepted"] for x in d["findings"]))
        rc, txt, d, s = self.report(f, "VULN001\torg.example:hi@1.0.0\tNot reachable: library only used at build time"
                                       "\t@dev\t@ciso\t2099-12-31")
        self.assertEqual(rc, 0, txt)
        self.assertIn("VULN001 excepted(error) org.example:hi@1.0.0", txt)
        self.assertEqual(d["summary"]["excepted"], 1)
        r = [x for run_ in s["runs"] for x in run_["results"] if x["ruleId"] == "VULN001"]
        self.assertTrue(r and r[0].get("suppressions"))
        self.assertTrue(any(x["id"] == "VULN001" and x["helpUri"] == "checks/vuln-scan.py"
                            for run_ in s["runs"] for x in run_["tool"]["driver"]["rules"]))


def tokens():
    """(kind, line) pairs that must be found; built at run time."""
    return [
        ("private key", "-----BEGIN " + "RSA PRIVATE KEY-----\nMIIEow" + rand(40) + "\n-----END RSA PRIVATE KEY-----"),
        ("AWS", "aws_id = " + "AK" + "IA" + rand(16, string.ascii_uppercase + string.digits)),
        ("GitHub", "export GH=" + "gh" + "p_" + rand(36)),
        ("GitLab", "url: https://x/?t=" + "gl" + "pat-" + rand(20)),
        ("Slack", "slack: " + "xo" + "xb-" + rand(12, string.digits) + "-" + rand(24)),
        ("Azure", "DefaultEndpointsProtocol=https;AccountName=x;Account" + "Key=" + rand(86, string.ascii_letters + string.digits + "+/") + "=="),
        ("generic", 'db_password = "' + rand(24, string.ascii_letters + string.digits + "!#%") + '"'),
    ]


NEGATIVES = [
    'password = "${DB_PASSWORD}_${ENVIRONMENT}"',
    'token: "changeme_changeme_1234"',
    "aws = " + "AK" + "IA" + "IOSFODNN7" + "EXAMPLE",
    'apiKey = "aaaaaaaaaaaaaaaaaaaaaaaa"',
    'secret = "short1A"',
    "the token endpoint returns a password reset link",
]


class SecretScan(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp()
        subprocess.run(["git", "init", "-q", self.root], check=True)
        self.toks = tokens()
        open(os.path.join(self.root, "config.txt"), "w").write("\n".join(l for _, l in self.toks) + "\n")
        open(os.path.join(self.root, "clean.txt"), "w").write("\n".join(NEGATIVES) + "\n")
        open(os.path.join(self.root, "untracked.txt"), "w").write(self.toks[2][1] + "\n")
        open(os.path.join(self.root, ".env"), "w").write("API_TOKEN=" + rand(32) + "\n")
        subprocess.run(["git", "-C", self.root, "add", "config.txt", "clean.txt", ".env"], check=True)

    def tearDown(self):
        shutil.rmtree(self.root)

    def scan(self, env=None, *extra):
        rc, out, err = run(SECRET, "--json", *extra, self.root, env=env)
        return rc, json.loads(out), err

    def test_positives_negatives_masking(self):
        rc, hits, err = self.scan(None, "--no-gitleaks")
        self.assertEqual(rc, 1)
        lines = {h["line"] for h in hits if h["file"] == "config.txt"}
        self.assertEqual(lines, {1, 4, 5, 6, 7, 8, 9}, hits)  # one per token (the key block spans lines 1-3)
        self.assertFalse([h for h in hits if h["file"] == "clean.txt"], "negatives must not hit")
        self.assertFalse([h for h in hits if h["file"] == "untracked.txt"], "only git-tracked files")
        self.assertTrue([h for h in hits if h["file"] == ".env"], "unquoted key=value in .env")
        self.assertTrue(all(h["code"] == "SECR001" and h["severity"] == "error" for h in hits))
        dump = json.dumps(hits)
        for _, line in self.toks:
            secret = line.split("=", 1)[-1].split(": ", 1)[-1].strip().strip('"')
            self.assertNotIn(secret[-12:], dump, "value must be masked")
        self.assertIn("engines builtin,", err)

    def test_allowlist(self):
        os.makedirs(os.path.join(self.root, "checks"))
        open(os.path.join(self.root, "checks", "secret-allowlist.txt"), "w").write("# checked\nconfig.txt\n*.env\n.env\n")
        subprocess.run(["git", "-C", self.root, "add", "checks"], check=True)
        rc, hits, _ = self.scan(None, "--no-gitleaks")
        self.assertEqual((rc, hits), (0, []))

    def test_gitleaks_merge(self):
        bindir = tempfile.mkdtemp()
        fake = os.path.join(bindir, "gitleaks")
        open(fake, "w").write(
            "#!/bin/sh\n[ \"$1\" = version ] && { echo 8.30.1; exit 0; }\n"
            "while [ $# -gt 0 ]; do [ \"$1\" = --report-path ] && out=$2; shift; done\n"
            "printf '[{\"RuleID\":\"generic-api-key\",\"File\":\"clean.txt\",\"StartLine\":6},"
            "{\"RuleID\":\"x\",\"File\":\"untracked.txt\",\"StartLine\":1}]' > \"$out\"\n")
        os.chmod(fake, os.stat(fake).st_mode | stat.S_IEXEC)
        env = dict(os.environ, PATH=bindir + os.pathsep + os.environ["PATH"])
        try:
            rc, hits, err = self.scan(env)
        finally:
            shutil.rmtree(bindir)
        self.assertIn("engines builtin + gitleaks 8.30.1", err)
        self.assertTrue(any(h["file"] == "clean.txt" and "gitleaks generic-api-key" in h["message"] for h in hits))
        self.assertFalse([h for h in hits if h["file"] == "untracked.txt"])


if __name__ == "__main__":
    unittest.main(verbosity=1, warnings="ignore")
