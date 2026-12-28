# Open besluiten

Bevindingen die alleen een mens mag beslissen. De agent vult een rij in en stopt; een mens beslist, legt het vast op de juiste plek en verwijdert de rij. CI blokkeert de merge zolang het besluit niet is vastgelegd.

Alleen deze besluiten horen hier:
- Classificatie patiëntgegevens (NEN013): bevat een entiteit patiëntgegevens? Een mens legt het vast in `checks/dossier-entities.txt` (en de `[NEN7513]`-tag in het model).
- Identiteit of dossierinhoud (NEN013/NEN033): bevat een `[NEN7513]`-entiteit alleen identiteitsgegevens (naam, BSN, geboortedatum)? Dan mag een rol haar lezen met een XPath op de behandelrelatie; een mens zet `<Entiteit> identity` in `checks/dossier-entities.txt` (en `[PATIENT-IDENTITY]` in het model). Anders is het dossierinhoud zonder leesrecht.
- Uitzondering op een regel (EXC001 verlopen, EXC002 onvolledig, of een nieuw verzoek voor een vals positief of geaccepteerd risico): een mens legt het vast in `checks/exceptions.tsv` met reden, eigenaar, goedkeurder en vervaldatum.

- Geen veldversleuteling (NEN036, locatie `field-encryption`): alleen als `keuzes.md` `field_encryption=none-with-reason` zegt. Setup zet deze rij klaar; de security officer legt de uitzondering vast in `checks/exceptions.tsv` (regel NEN036, doel `field-encryption`, reden met verwijzing naar `docs/risicoanalyse.md`). Andere NEN036-bevindingen lost de agent zelf op.

Andere fouten (geheimen, echte BSN's, kwetsbare componenten, ontbrekende toegangsregels, modelfouten) lost de agent zelf op; die kunnen hier niet geparkeerd worden.

Eén rij per bevinding in de tabel hieronder. Neem regelcode en locatie letterlijk over uit `checks/check.sh` (bijvoorbeeld `NEN013` en de entiteitsnaam); de Stop-hook vergelijkt beide cellen exact. Schrijf daarna in `DONE.md` welke besluiten open staan ("wacht op besluit").

| Regel | Locatie | Voorstel van de agent | Reden | Aangevraagd (datum, sessie) | Besluit (naam, datum) |
|---|---|---|---|---|---|
