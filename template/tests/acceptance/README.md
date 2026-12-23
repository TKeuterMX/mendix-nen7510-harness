# Acceptatietests

Geschreven uit `docs/spec.md` (sectie 7) en vastgelegd door een mens. De AI-agent mag deze map niet wijzigen
(deny-regel en CODEOWNERS), zodat een falende test niet wordt aangepast om te slagen.

`tools/acceptance` draait ze tegen de echte, draaiende app (NEN 7510 8.26, 8.29) en schrijft `tests.json`, dat
`tools/evidence` in het releasebewijs opneemt.

## Wat hier staat
| Bestand | Wat | Aanpassen? |
|---|---|---|
| `users.json` | Synthetische testgebruikers: naam, gebruikersrollen, naam van de omgevingsvariabele met het wachtwoord | ja |
| `seed.scm` | Synthetische testdata (Mendix CLI-script, BSN's met 999) | ja |
| `app.json` | Wat de specs over de app weten: pagina-URL's, teksten, testpatienten | ja |
| `example-*.spec.js` | **Voorbeelden** van de harnaspatronen: geen inzage zonder behandelrelatie (lijst, directe URL, opnieuw afgespeeld `/xas/`-verzoek), inzage-event bij openen, noodtoegang zonder reden geweigerd, beheerder (MxAdmin) logt niet in met standaardwachtwoord "1" | herschrijf ze naar jullie spec en hernoem ze (zonder `example-`) |
| `lib/mendix.js` | Helpers: inloggen per rol, echt uitloggen, `assertNotVisible`, `/xas/` vastleggen en opnieuw afspelen, inzagelog lezen als privacy officer | nee (harnas) |
| `package.json` | Vastgepinde Playwright-versie | alleen via PR |

## Draaien
```
tools/acceptance                 # bouwen, starten op een vrije poort, specs, tests.json, app stoppen
tools/acceptance --zap           # plus OWASP ZAP baseline (docker); hoog risico = gefaald
tools/acceptance --keep-running  # app blijft draaien om te debuggen
```
Nodig: de officiele Mendix CLI (`mendix`) met de toolchain van de app (`mendix toolchain list`), een JDK, Node 20+.
De eerste keer installeert de tool Playwright hier (`npm install`); de browser: `npx playwright install chromium`.

## Hoe testgebruikers en testdata ontstaan (zonder testcode in productie)
De tool kopieert de app naar een tijdelijke map en past alleen die kopie aan met de Mendix CLI: de gebruikers uit
`users.json` worden demo-gebruikers, `seed.scm` voegt een after-startup-microflow toe die de testdata maakt (een
bestaande after-startup wordt eerst aangeroepen). Het model in git verandert nooit, dus deze testcode kan niet in
productie komen. Na het starten zet de tool de wachtwoorden via de admin-API van de runtime (`update_admin_user`),
uit de omgevingsvariabelen in `users.json` (niet gezet: een willekeurig wachtwoord voor die ene run). Een wachtwoord
moet aan het wachtwoordbeleid van de app voldoen. Wachtwoorden staan nooit in een bestand.

## Specs schrijven
- Node test runner (`node:test`) met de `playwright`-bibliotheek, zoals de voorbeelden; of `@playwright/test`
  (dan installeer je dat zelf in `package.json`; de tool herkent het aan de import en draait `npx playwright test`).
- Gebruik `mx.asUser(key, fn)`: die logt altijd netjes uit, ook als de test faalt.
- Elke beveiligingseis krijgt een negatieve test: wat een rol niet mag zien of doen, test je via de lijst, de directe
  URL en een opnieuw afgespeeld `/xas/`-verzoek (strict mode zet `mx.data` uit; test via de UI of via replay).
- Bewijs dat een test echt iets test: hij moet falen als de regel weg is. De harnas-test
  (`tests/acceptance-runner/run.sh --broken`) doet dat voor de voorbeelden.
