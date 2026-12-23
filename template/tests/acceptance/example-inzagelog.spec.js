// VOORBEELD - pas aan. NEN 7513 / NEN 7510 8.15: het openen van een patient schrijft een inzage-event dat de privacy
// officer terugziet (wie, wat, welke patient).
'use strict';
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const mx = require('./lib/mendix');

after(mx.closeBrowser);

test('openen van een patient schrijft een inzage-event', async () => {
  const P = mx.config.patients;
  const before = await mx.readInzageLog();
  const u = await mx.asUser('zorgverlener', async (page, { user }) => {
    await page.goto(mx.url(mx.config.pages.patients));
    await mx.assertVisible(page, P.withRelation);
    await mx.row(page, P.withRelation).getByRole('button').first().click();
    await page.waitForURL(/\/p\/patient\//);
    await mx.assertVisible(page, P.withRelation);
    return user;
  });
  const afterText = await mx.readInzageLog();
  const count = (t) => t.split('\n').filter((l) => l.includes(u.name) && l.includes(P.withRelation)).length;
  assert.ok(count(afterText) > count(before),
    `no new inzage line with user ${u.name} and patient ${P.withRelation} in the log`);
});
