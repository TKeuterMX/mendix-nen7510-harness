// VOORBEELD - pas aan aan docs/spec.md (sectie 7). NEN 7510 8.3, 8.26: een zorgverlener zonder behandelrelatie ziet de
// patient niet: niet in de lijst, niet via een directe URL, en niet door een opgenomen /xas/-verzoek opnieuw af te spelen.
'use strict';
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const mx = require('./lib/mendix');

const P = mx.config.patients;
let detailUrl; let openRequest;

after(mx.closeBrowser);

test('zorgverlener met behandelrelatie ziet en opent de patient', async () => {
  await mx.asUser('zorgverlener', async (page) => {
    await page.goto(mx.url(mx.config.pages.patients));
    await mx.assertVisible(page, P.withRelation);
    // The request that loads the patient on the detail page (microflow data source with the patient's id):
    // replayed below in the session of a care provider without a treatment relationship.
    openRequest = await mx.clickAndCapture(page, mx.row(page, P.withRelation).getByRole('button').first(), P.withRelation);
    await page.waitForURL(/\/p\/patient\//);
    await mx.assertVisible(page, P.withRelation);
    detailUrl = new URL(page.url()).pathname;
    assert.ok(openRequest, 'no /xas/ request returned the patient');
    await page.goto(mx.url(mx.config.pages.patients));
    await mx.assertVisible(page, P.withRelation);
    await mx.assertNotVisible(page, P.withoutRelation, 'patient list');
  });
});

test('zonder behandelrelatie: niet in de lijst', async () => {
  await mx.asUser('zorgverlener2', async (page) => {
    await page.goto(mx.url(mx.config.pages.patients));
    await mx.idle(page);
    await mx.assertNotVisible(page, P.withRelation, 'patient list');
    await mx.assertNotVisible(page, P.withoutRelation, 'patient list');
  });
});

test('zonder behandelrelatie: niet via de directe URL', async () => {
  assert.ok(detailUrl, 'first test did not record the detail URL');
  await mx.asUser('zorgverlener2', async (page) => {
    await page.goto(mx.url(detailUrl));
    await mx.idle(page);
    await mx.assertNotVisible(page, P.withRelation, 'detail page opened by URL');
    await mx.assertNotVisible(page, '999990019', 'detail page opened by URL');
  });
});

test('zonder behandelrelatie: niet via een opnieuw afgespeeld /xas/-verzoek', async () => {
  assert.ok(openRequest, 'first test did not record the request');
  await mx.asUser('zorgverlener2', async (page) => {
    await page.goto(mx.url(mx.config.pages.patients));
    await mx.idle(page);
    const r = await mx.replayXas(page, openRequest);
    assert.ok(!r.text.includes(P.withRelation) && !r.text.includes('999990019'),
      `replayed request returned the patient (HTTP ${r.status})`);
  });
});
