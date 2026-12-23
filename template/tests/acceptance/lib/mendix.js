// Helpers for the acceptance specs (tools/acceptance). Node 20+, the `playwright` library (pinned in package.json).
// tools/acceptance sets ACCEPTANCE_URL (the running app) and the password variables named in users.json.
// Every helper that signs in also signs out properly (POST /xas/ logout with the CSRF token, after network idle):
// closing the browser does not end the server session, and runtimes cap concurrent sessions.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');

const DIR = process.env.ACCEPTANCE_DIR || path.join(__dirname, '..');
const BASE = (process.env.ACCEPTANCE_URL || 'http://localhost:8090/').replace(/\/?$/, '/');
const config = JSON.parse(fs.readFileSync(path.join(DIR, 'app.json'), 'utf8'));
const users = JSON.parse(fs.readFileSync(path.join(DIR, 'users.json'), 'utf8')).users;

function url(p) { return new URL(p.replace(/^\//, ''), BASE).toString(); }

function user(key) {
  const u = users.find((x) => x.key === key);
  if (!u) throw new Error(`users.json has no user with key "${key}"`);
  const password = process.env[u.password_env];
  if (!password) throw new Error(`${u.password_env} is not set (run the specs through tools/acceptance)`);
  return { ...u, password };
}

let browserPromise;
async function browser() {
  if (!browserPromise) {
    const { chromium } = require('playwright');
    browserPromise = chromium.launch({ headless: process.env.HEADED !== '1' });
  }
  return browserPromise;
}
async function closeBrowser() {
  if (browserPromise) { const b = await browserPromise; browserPromise = undefined; await b.close(); }
}

// Wait until the Mendix client is idle: page loaded and no /xas/ request in flight.
async function idle(page) {
  await page.waitForLoadState('networkidle').catch(() => {});
  await page.waitForFunction(() => !document.querySelector('.mx-progress'), null, { timeout: 15000 }).catch(() => {});
}

async function login(page, key) {
  const u = user(key);
  await page.goto(url('login.html'));
  await page.fill('#usernameInput', u.name);
  await page.fill('#passwordInput', u.password);
  await Promise.all([
    page.waitForFunction(() => { try { return !!(window.mx && mx.session && mx.session.getConfig('csrftoken')
      && !location.pathname.includes('login')); } catch { return false; } }, null, { timeout: 30000 }),
    page.click('#loginButton'),
  ]);
  await idle(page);
  return u;
}

// Real server-side logout. Must run on an app page (it reads the CSRF token from the client).
async function logout(page) {
  try {
    if (!page.url().startsWith(BASE) || page.url().includes('login.html')) await page.goto(BASE);
    await idle(page);
    const status = await page.evaluate(async () => {
      let token; try { token = window.mx && mx.session && mx.session.getConfig('csrftoken'); } catch { token = null; }
      if (!token) return 'no-session';
      const r = await fetch('/xas/', { method: 'POST', credentials: 'include',
        headers: { 'Content-Type': 'application/json', 'X-Csrf-Token': token },
        body: JSON.stringify({ action: 'logout', params: {} }) });
      return r.status;
    });
    return status;
  } catch (e) {
    return `logout failed: ${e.message}`;
  }
}

// Run fn(page, ctx) signed in as `key`, always signing out and closing afterwards.
async function asUser(key, fn) {
  const b = await browser();
  const context = await b.newContext({ baseURL: BASE });
  const page = await context.newPage();
  const xas = recordXas(page);
  try {
    await login(page, key);
    return await fn(page, { xas, user: user(key) });
  } finally {
    await logout(page);
    await context.close();
  }
}

// Record every /xas/ request body and response text of a page, for replay in negative tests.
function recordXas(page) {
  const log = [];
  page.on('response', async (res) => {
    const req = res.request();
    if (req.method() !== 'POST' || !req.url().includes('/xas/')) return;
    let body = null; let text = '';
    try { body = JSON.parse(req.postData() || 'null'); } catch { /* not JSON */ }
    if (body && body.action === 'login') return; // never keep credentials
    try { text = await res.text(); } catch { /* gone */ }
    log.push({ body, status: res.status(), text });
  });
  return log;
}

// Click `locator` and return the /xas/ request body whose response contains `text` (for example the call that loads
// a patient on the page that opens), to replay it later as another user.
async function clickAndCapture(page, locator, text, timeout = 15000) {
  const [res] = await Promise.all([
    page.waitForResponse(async (r) => r.url().includes('/xas/') && r.request().method() === 'POST'
      && (await r.text().catch(() => '')).includes(text), { timeout }),
    locator.click(),
  ]);
  return JSON.parse(res.request().postData());
}

// Replay a recorded /xas/ body in the CURRENT page's session (another user's), with that session's CSRF token.
async function replayXas(page, body) {
  return page.evaluate(async (b) => {
    const token = mx.session.getConfig('csrftoken');
    const r = await fetch('/xas/', { method: 'POST', credentials: 'include',
      headers: { 'Content-Type': 'application/json', 'X-Csrf-Token': token }, body: JSON.stringify(b) });
    return { status: r.status, text: await r.text() };
  }, body);
}

// The row of a list view or data grid 2 that shows `text`.
function row(page, text) {
  return page.locator('.mx-listview li, .mx-listview-item, [role="row"]', { hasText: text }).first();
}

async function assertNotVisible(page, text, where = 'page') {
  await idle(page);
  const n = await page.getByText(text, { exact: false }).count();
  assert.equal(n, 0, `"${text}" is visible on the ${where}, but must not be`);
}

async function assertVisible(page, text) {
  await page.getByText(text, { exact: false }).first().waitFor({ state: 'visible', timeout: 15000 });
}

// Read the inzage log as the privacy officer (app.json: pages.inzageLog, inzageLogUser). Returns the visible text.
async function readInzageLog() {
  return asUser(config.inzageLogUser, async (page) => {
    await page.goto(url(config.pages.inzageLog));
    await idle(page);
    await page.locator('.mx-listview li, [role="row"], .mx-listview-empty').first()
      .waitFor({ timeout: 15000 }).catch(() => {});
    // List views and grids page their rows: load them all (bounded).
    for (let i = 0; i < 50; i++) {
      const more = page.locator('.mx-listview-loadMore, button:has-text("Load more"), button:has-text("Meer laden")');
      const shown = await more.first().waitFor({ state: 'visible', timeout: 2000 }).then(() => true, () => false);
      if (!shown) break;
      const n = await page.locator('.mx-listview li, [role="row"]').count();
      await more.first().click();
      await page.waitForFunction((c) => document.querySelectorAll('.mx-listview li, [role="row"]').length > c, n,
        { timeout: 15000 }).catch(() => {});
      await idle(page);
    }
    return page.locator('.mx-placeholder, main, body').first().innerText();
  });
}

module.exports = { BASE, config, url, user, browser, closeBrowser, idle, login, logout, asUser, recordXas, replayXas,
  clickAndCapture, row, assertVisible, assertNotVisible, readInzageLog };
