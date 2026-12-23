// VOORBEELD - pas aan. NEN 7510 8.3 / break-the-glass: noodtoegang zonder reden wordt geweigerd.
'use strict';
const { test, after } = require('node:test');
const mx = require('./lib/mendix');

after(mx.closeBrowser);

test('noodtoegang zonder reden wordt geweigerd', async () => {
  const N = mx.config.noodtoegang;
  await mx.asUser('zorgverlener2', async (page) => {
    await page.goto(mx.url(mx.config.pages.patients));
    await mx.idle(page);
    await page.getByRole('link', { name: N.menu }).or(page.getByText(N.menu, { exact: true })).first().click();
    await page.getByLabel(N.bsnLabel).fill('999990020');
    await page.getByRole('button', { name: N.button }).click();
    await mx.idle(page);
    await mx.assertVisible(page, N.refusedText);
    await mx.assertNotVisible(page, N.grantedText);
  });
});
