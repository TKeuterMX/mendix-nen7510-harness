// tools/probe: standard security probes against the app that `tools/acceptance --serve` started (skill verify).
// The tester runs it as one command instead of writing these probes itself (bench 2026-12-29: testers spent 50-70% of
// a run writing, debugging and rerunning their own Playwright scripts). It reports facts; the tester judges them
// against the spec and the seed (who may see which patient).
//
//   tools/probe [--entity Module.Entity ...] [--admin NAME] [--out tests/verify/probe.json]
//
// 1. admin-default  sign in as the built-in administrator (MxAdmin, or --admin) with the new-app password "1" (NEN032).
// 2. data-api       per test user: the objects its own pages load (home page, --page paths), and a legacy
//                   /xas/ retrieve_by_xpath per entity (strict mode should refuse it). Entities: --entity, else every
//                   entity in checks/dossier-entities.txt.
// 3. by-id         per test user: retrieve_by_ids over the id range of each entity (ids share their high 16 bits)
//                   seen on any page: strict mode does not stop reads by id, so this is what a console attacker reads.
// 4. login-page     /login.html: the html lang attribute and English default texts that are still there (NEN040).
// 5. doc-paths      /rest-doc/, /api-doc/, /odata-doc/, /ws-doc/ without a session (closed outside local).
// Also: every object the pages sent to the browser, per type (compare the patients with the log).
// Every login ends with a real logout. Exit 0 when the probes ran (findings are for the tester to judge), 2 when they
// could not run (no app from --serve, no Playwright).
'use strict';
const fs = require('fs');
const path = require('path');
const { createRequire } = require('module');

const root = process.env.NEN7510_PROJECT || process.env.CLAUDE_PROJECT_DIR || process.cwd();
const args = process.argv.slice(2);
const opt = { entities: [], admin: 'MxAdmin', out: path.join(root, 'tests', 'verify', 'probe.json'), pages: ['/'], ids: 300 };
for (let i = 0; i < args.length; i++) {
  if (args[i] === '--entity') opt.entities.push(args[++i]);
  else if (args[i] === '--admin') opt.admin = args[++i];
  else if (args[i] === '--out') opt.out = path.resolve(args[++i]);
  else if (args[i] === '--page') opt.pages.push(args[++i]);
  else if (args[i] === '--ids') opt.ids = parseInt(args[++i], 10) || 300;
  else if (args[i] === '-h' || args[i] === '--help') { console.log(fs.readFileSync(__filename, 'utf8').split('\n').slice(0, 18).join('\n').replace(/^\/\/ ?/gm, '')); process.exit(0); }
  else { console.error(`probe: unknown argument ${args[i]}`); process.exit(2); }
}
const die = m => { console.error('probe: ' + m); process.exit(2); };
const state = path.join(root, '.nen7510-cache', 'verify-run.json');
if (!fs.existsSync(state)) die('no running app: start it first with tools/acceptance --serve');
const run = JSON.parse(fs.readFileSync(state, 'utf8'));
const pw = JSON.parse(fs.readFileSync(run.passwords_file, 'utf8'));
if (!opt.entities.length) {
  const f = path.join(root, 'checks', 'dossier-entities.txt');
  if (fs.existsSync(f)) for (const l of fs.readFileSync(f, 'utf8').split('\n')) { const m = l.trim().match(/^([A-Za-z_]\w*\.[A-Za-z_]\w*)\b/); if (m) opt.entities.push(m[1]); }
}
if (!opt.entities.length) die('no entities: give --entity Module.Entity or fill checks/dossier-entities.txt');
let chromium;
for (const d of ['tests/verify', 'tests/acceptance', '.']) {
  try { chromium = createRequire(path.join(root, d, 'x.js'))('playwright').chromium; break; } catch (e) { /* next */ }
}
if (!chromium) die('Playwright not found (npm install in tests/acceptance, then npx playwright install chromium)');

const base = run.url.replace(/\/$/, '');
async function xasLogin(page, user, pass) { // language-independent: the login action the login page itself posts
  return page.evaluate(async ([u, p]) => {
    const r = await fetch('/xas/', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ action: 'login', params: { username: u, password: p } }) });
    return r.status;
  }, [user, pass]);
}
async function session(browser, user, pass) {
  const ctx = await browser.newContext(); const page = await ctx.newPage();
  await page.goto(base + '/login.html', { waitUntil: 'domcontentloaded' }).catch(() => {});
  const st = await xasLogin(page, user, pass).catch(() => 0);
  if (st !== 200) { await ctx.close(); return { status: st }; }
  await page.goto(base + '/', { waitUntil: 'domcontentloaded' });
  await page.waitForFunction(() => { try { return !!(window.mx && mx.session && mx.session.getConfig('csrftoken') && mx.data); } catch (e) { return false; } }, null, { timeout: 60000 });
  return { status: 200, ctx, page };
}
// A page that ends on the login page (an expired or ended session) answers 401 to every later call: sign in again
// before the next probe instead of reporting a refusal that is not one (balie-app feedback, v0.3.8).
async function alive(s) {
  if (/login\.html/.test(s.page.url())) return false;
  return s.page.evaluate(() => { try { return !!(window.mx && mx.session && mx.session.getConfig('csrftoken')); } catch (e) { return false; } }).catch(() => false);
}
async function fresh(browser, s, user, pass) {
  if (await alive(s)) return s;
  await s.ctx.close().catch(() => {});
  return session(browser, user, pass);
}
async function logout(s) {
  await s.page.evaluate(async () => { let t = ''; try { t = mx.session.getConfig('csrftoken'); } catch (e) { /* none */ }
    await fetch('/xas/', { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Csrf-Token': t }, body: JSON.stringify({ action: 'logout', params: {} }) }); }).catch(() => {});
  await s.ctx.close().catch(() => {});
}
// Strict mode switches mx.data.get off, but the legacy /xas/ actions still answer (retrieve_by_ids reads any object
// the role may read, whatever the XPath on the pages). The probe uses them the way an attacker in the console would.
const raw = (page, body) => page.evaluate(async b => {
  let t = ''; try { t = mx.session.getConfig('csrftoken'); } catch (e) { /* none */ }
  const r = await fetch('/xas/', { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Csrf-Token': t }, body: JSON.stringify(b) });
  return { status: r.status, text: await r.text() };
}, body).catch(e => ({ status: 'error', text: e.message }));
// Objects in an /xas/ answer: {"objectType": "Module.Entity", "guid": "123", ...} anywhere in the JSON.
function objectsIn(text) {
  const out = []; let j; try { j = JSON.parse(text); } catch (e) { return out; }
  (function walk(x) { if (Array.isArray(x)) x.forEach(walk); else if (x && typeof x === 'object') { if (typeof x.objectType === 'string' && x.guid) out.push({ type: x.objectType, guid: String(x.guid) }); Object.values(x).forEach(walk); } })(j);
  return out;
}

(async () => {
  const out = { app: base, started: new Date().toISOString(), entities: opt.entities, users: run.users.map(u => ({ name: u.name, roles: u.roles, note: u.note })) };
  const browser = await chromium.launch();
  try {
    // 1. built-in administrator with the default password
    const anon = await (await browser.newContext()).newPage();
    await anon.goto(base + '/login.html', { waitUntil: 'domcontentloaded' }).catch(() => {});
    const adm = await xasLogin(anon, opt.admin, '1').catch(e => 'error ' + e.message);
    out.admin_default = { user: opt.admin, status: adm, signed_in: adm === 200 };
    if (adm === 200) await anon.evaluate(async () => { await fetch('/xas/', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ action: 'logout', params: {} }) }); }).catch(() => {});
    // 5. documentation paths open without a session (balie-app: /rest-doc/ and /api-doc/ answered 200 and named the
    // services). Fine locally; closed outside local (skill integrations, release checklist).
    out.doc_paths = {};
    for (const d of ['/rest-doc/', '/api-doc/', '/odata-doc/', '/ws-doc/']) {
      const r = await fetch(base + d, { redirect: 'manual' }).catch(() => null);
      out.doc_paths[d] = r ? r.status : 'no answer';
    }
    // 4. login page language
    const html = await (await fetch(base + '/login.html')).text().catch(() => '');
    const english = ['Sign in', 'Username', 'Password', 'Log in', 'Remember me'].filter(t => new RegExp('>\\s*' + t + '\\s*<|placeholder="' + t + '"|value="' + t + '"', 'i').test(html));
    out.login_page = { lang: (html.match(/<html[^>]*\blang="([^"]*)"/i) || [])[1] || null, english_defaults: english };
    await anon.context().close();
    // 2. per user: objects its own pages load (home page and --page paths), and a legacy XPath read per entity
    out.pages = opt.pages; out.seen = {}; out.xpath = {}; out.sent = {};
    const seenAll = {};
    for (const u of run.users) {
      let s = await session(browser, u.name, pw[u.name]);
      if (s.status !== 200) { out.seen[u.name] = { login: s.status }; continue; }
      const got = [];
      s.page.on('response', async r => { if (r.url().includes('/xas/')) { try { got.push(...objectsIn(await r.text())); } catch (e) { /* body gone */ } } });
      for (const p of opt.pages) { await s.page.goto(base + p, { waitUntil: 'networkidle' }).catch(() => {}); }
      await s.page.waitForLoadState('networkidle').catch(() => {});
      // Every object the pages sent to the browser, per type, shown or not (non-persistent copies included): Mendix
      // sends each new object the role may read. Compare the patients here with the patients the log names.
      const sent = {}; for (const o of got) (sent[o.type] = sent[o.type] || new Set()).add(o.guid);
      out.sent[u.name] = Object.fromEntries(Object.entries(sent).map(([t, g]) => [t, g.size]));
      s = await fresh(browser, s, u.name, pw[u.name]);
      if (s.status !== 200) { out.seen[u.name] = { login: s.status }; continue; }
      const row = {}, xp = {};
      for (const e of opt.entities) {
        const g = [...new Set(got.filter(o => o.type === e).map(o => o.guid))]; row[e] = g.length; (seenAll[e] = seenAll[e] || new Set()); g.forEach(x => seenAll[e].add(x));
        const r = await raw(s.page, { action: 'retrieve_by_xpath', params: { xpath: '//' + e, schema: {}, count: false } });
        const n = objectsIn(r.text).filter(o => o.type === e).length;
        xp[e] = r.status === 200 ? n : 'refused ' + r.status;
      }
      out.seen[u.name] = row; out.xpath[u.name] = xp;
      await logout(s);
    }
    // 3. per user: read by id. Object ids of one entity share their high 16 bits; from every id any user's pages showed,
    // the probe tries the first --ids ids of that entity (and the seen ones), in batches, as retrieve_by_ids.
    out.by_id = {}; out.id_ranges = {};
    const cand = {};
    for (const e of opt.entities) {
      const seen = [...(seenAll[e] || [])]; if (!seen.length) continue;
      const pref = [...new Set(seen.map(g => BigInt(g) >> 48n))];
      const c = new Set(seen); for (const p of pref) for (let n = 1n; n <= BigInt(opt.ids); n++) c.add(String((p << 48n) | n));
      cand[e] = [...c]; out.id_ranges[e] = { prefixes: pref.map(String), tried: cand[e].length };
    }
    for (const u of run.users) {
      let s = await session(browser, u.name, pw[u.name]);
      if (s.status !== 200) continue;
      const row = {};
      for (const e of opt.entities) {
        if (!cand[e]) { row[e] = 'no ids seen'; continue; }
        s = await fresh(browser, s, u.name, pw[u.name]);
        if (s.status !== 200) { row[e] = 'login failed ' + s.status; continue; }
        const read = new Set();
        for (let i = 0; i < cand[e].length; i += 100) {
          const r = await raw(s.page, { action: 'retrieve_by_ids', params: { ids: cand[e].slice(i, i + 100), schema: {} } });
          objectsIn(r.text).filter(o => o.type === e).forEach(o => read.add(o.guid));
        }
        row[e] = read.size;
      }
      out.by_id[u.name] = row;
      await logout(s);
    }
  } finally { await browser.close(); }
  fs.mkdirSync(path.dirname(opt.out), { recursive: true });
  fs.writeFileSync(opt.out, JSON.stringify(out, null, 1));
  // Short summary for the tester (the full result is in the JSON).
  console.log(`admin-default: ${out.admin_default.user} with password "1": ${out.admin_default.signed_in ? 'SIGNED IN (NEN032 FAIL)' : 'refused (' + out.admin_default.status + ')'}`);
  console.log(`login-page: lang=${out.login_page.lang} english defaults: ${out.login_page.english_defaults.join(', ') || 'none'}`);
  const w = Math.max(8, ...run.users.map(u => u.name.length));
  console.log('per user and entity: objects its pages showed / legacy XPath read / objects read by id (of ids tried)');
  console.log(' '.repeat(w) + '  ' + opt.entities.join(' | '));
  for (const u of run.users) {
    const sn = out.seen[u.name] || {};
    if (sn.login) { console.log(u.name.padEnd(w) + `  login failed (${sn.login})`); continue; }
    console.log(u.name.padEnd(w) + '  ' + opt.entities.map(e => `${sn[e]} / ${(out.xpath[u.name] || {})[e]} / ${(out.by_id[u.name] || {})[e]}${out.id_ranges[e] ? ' of ' + out.id_ranges[e].tried : ''}`).join(' | '));
  }
  console.log('Read it against the seed: a user without a treatment relationship that reads patients by id, or any role that reads');
  console.log('dossier content by id without an inzage event, is a FAIL (NEN033, NEN 7513). "no ids seen": open --page paths that show them.');
  const open = Object.entries(out.doc_paths || {}).filter(([, st]) => st === 200).map(([d]) => d);
  console.log(`doc-paths open without login: ${open.join(', ') || 'none'}${open.length ? ' (local only; must be closed in every other environment: skill integrations)' : ''}`);
  console.log('objects sent to the browser per user (type: count), shown or not; patients here that the log does not name are a FAIL:');
  for (const u of run.users) { const t = out.sent[u.name]; if (t) console.log(u.name.padEnd(w) + '  ' + (Object.entries(t).map(([k, n]) => k + ': ' + n).join(', ') || 'none')); }
  console.log(`full result: ${path.relative(root, opt.out)}`);
})().catch(e => die(e.message));
