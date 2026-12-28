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
| Accountbeheer (accounts aanmaken, rollen toekennen) | | | | | |

## Afleiding naar de techniek
De app scheidt twee soorten patiëntgegevens. De **identiteitsentiteit** (naam, BSN, geboortedatum; `[PATIENT-IDENTITY]`) mag een rol lezen met een XPath op de behandelrelatie of noodtoegang. **Dossierinhoud** (notities, uitslagen, afspraken, metingen) is voor geen enkele gebruikersrol leesbaar: schermen tonen een niet-persistente kopie die een microflow maakt na controle van de behandelrelatie, en die microflow schrijft de inzage in de NEN 7513-log. Een leesregel met XPath is niet genoeg: de proeftest op de data-API (december 2026) liet zien dat een gebruiker in strict mode zulke records per object-id uit de browserconsole kan lezen, zonder inzagelog. Welke entiteit identiteit is, beslist een mens (`checks/dossier-entities.txt`, regel `<Entiteit> identity`). Vul in de kolom "Afgedwongen door" per situatie de XPath op de identiteitsentiteit in en de microflows die de inhoud tonen.

| Zakelijke rol | Mendix-gebruikersrol(len) | Module-rollen | Opmerking |
|---|---|---|---|

## Accountbeheer is geen achterdeur
Wie accounts beheert, kan zichzelf of een tweede account een zorgrol geven en zo patiëntgegevens lezen (proefrun december 2026: de beheerder had `Administration.Administrator`). Daarom: de beheerdersrol heeft een eigen modulerol, nooit `Administration.Administrator` en nooit zelf een zorgrol. Een zorgrol toekennen of wijzigen gebeurt alleen in één geauditeerde microflow (`[ROLE-GRANT]`) die vastlegt wie, wanneer, welk account, oude en nieuwe rollen en de reden, in een entiteit waarin niemand kan wijzigen of verwijderen (`[ROLE-AUDIT]`). De privacy officer beoordeelt die wijzigingen op een eigen pagina. Leg hier vast of de beheerder zorgrollen mag toekennen en waarom (bij voorkeur komen zorgrollen uit de identity provider), en of een tweede persoon een toekenning goedkeurt. NEN037 controleert dit.

## Versleuteling is geen autorisatie
Wie een veld mag zien, bepaalt dit model (toegangsregels, `[DOSSIER-VIEW]`-microflows). Veldversleuteling (`beleid/cryptografiebeleid.md`, skill `field-encryption`) beschermt dezelfde gegevens in een databasedump of back-up, niet tegen gebruikers. Gevolg voor dit model: ontsleutelen gebeurt alleen in microflows die de inzage loggen, dus elke rol die versleutelde velden ziet, ziet ze via een gelogde weergave. Zoeken op een volledig BSN werkt, op een deel van een BSN niet; leg vast of dat voor elke situatie hierboven werkbaar is (bijvoorbeeld de balie die alleen een naam heeft).

## Wijzigingen
| Datum | Wijziging | Goedgekeurd door |
|---|---|---|
