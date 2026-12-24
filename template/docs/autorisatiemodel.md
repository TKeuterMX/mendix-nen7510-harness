# Autorisatiemodel zorg (NEN 7510-2 5.15, 5.18, 8.3)

*Sjabloon. Dit is het zakelijke autorisatiemodel: wie in de zorgpraktijk recht heeft op welke gegevens, en wanneer. De zorgorganisatie stelt het vast, met zorgprofessionals erbij. De technische rolmatrix (spec sectie 3, `role-matrix.md` in het releasebewijs) moet dit model volgen. Een technisch consistente app kan het recht in de praktijk nog steeds verkeerd uitleggen; daarom staan ze apart.*

- **App:** <naam>
- **Vastgesteld door:** <naam, functie (zorg)>, <naam, functie (privacy officer)>, <datum>
- **Volgende review:** <datum>

## Situaties
Beschrijf voor elke situatie wie toegang krijgt, tot welke gegevens, hoe lang, en hoe de app dat afdwingt. "N.v.t." alleen met een reden.

| Situatie | Wie krijgt toegang | Tot welke gegevens | Hoe lang / tot wanneer | Afgedwongen door (rol, XPath, flow) | Getest in |
|---|---|---|---|---|---|
| Multidisciplinaire zorg (team rond een patiënt) | | | | | |
| Vervanging bij afwezigheid | | | | | |
| Dienst en bereikbaarheid (avond, nacht, weekend) | | | | | |
| Verwijzing naar een andere behandelaar | | | | | |
| Wettelijk vertegenwoordiger (curator, mentor, ouder) | | | | | |
| Minderjarigen (onder 12, 12 tot 16, 16 en ouder) | | | | | |
| Administratieve medewerkers (planning, declaratie) | | | | | |
| Gedeelde behandeling (meerdere afdelingen of instellingen) | | | | | |
| Noodtoegang (break-the-glass) | | | | | |
| Uitwisseling met andere organisaties | | | | | |
| Einde behandelrelatie (wanneer vervalt toegang) | | | | | |
| Toezicht en controle (privacy officer, auditor) | | | | | |

## Afleiding naar de techniek
| Zakelijke rol | Mendix-gebruikersrol(len) | Module-rollen | Opmerking |
|---|---|---|---|

## Wijzigingen
| Datum | Wijziging | Goedgekeurd door |
|---|---|---|
