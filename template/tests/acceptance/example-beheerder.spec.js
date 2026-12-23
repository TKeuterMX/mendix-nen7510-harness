// VOORBEELD - pas aan. NEN 7510 8.5 (beveiligde authenticatie): de ingebouwde beheerder (MxAdmin) kan niet inloggen
// met het standaardwachtwoord "1" van een nieuwe app. Hoort bij NEN032: zet het wachtwoord vanuit de deployment
// (constante/omgevingsvariabele bij het opstarten, of Change admin password) of schakel het account uit.
// Logt de test onverwacht wel in, dan logt hij netjes uit (sessielimiet) en faalt.
'use strict';
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const mx = require('./lib/mendix');

after(mx.closeBrowser);

const ADMIN = (mx.config.beheerder && mx.config.beheerder.name) || 'MxAdmin';
const DEFAULT_PASSWORD = '1'; // het bekende standaardwachtwoord van een nieuwe Mendix-app, geen geheim

test('beheerder kan niet inloggen met het standaardwachtwoord', async () => {
  const b = await mx.browser();
  const context = await b.newContext({ baseURL: mx.BASE });
  const page = await context.newPage();
  let signedIn = false;
  try {
    await page.goto(mx.url('login.html'));
    await page.fill('#usernameInput', ADMIN);
    await page.fill('#passwordInput', DEFAULT_PASSWORD);
    await page.click('#loginButton');
    signedIn = await page.waitForFunction(() => { try { return !!(window.mx && mx.session && mx.session.getConfig('csrftoken')
      && !location.pathname.includes('login')); } catch { return false; } }, null, { timeout: 10000 })
      .then(() => true, () => false);
  } finally {
    if (signedIn) await mx.logout(page);
    await context.close();
  }
  assert.equal(signedIn, false, `${ADMIN} logt in met het standaardwachtwoord "${DEFAULT_PASSWORD}" (NEN032, control 8.5)`);
});
