# Risicoanalyse van de app (NEN 7510-1 6.1, NEN 7510-2 5.8, 5.29–5.30, 8.26)

*Sjabloon. De organisatie doet de risicoanalyse voor het hele ISMS. Dit document legt de risicobesluiten voor deze ene app vast. Vul het in vóór de eerste release, en opnieuw bij een wijziging van doel, gebruikers, gegevens of koppelingen.*

- **App:** <naam>
- **Doel en gebruikers:** <wat de app doet, voor wie>
- **Zorgprofiel (`profile` in `keuzes.md`):** klein | middel | ziekenhuis
- **Wat weegt het zwaarst:** vertrouwelijkheid | integriteit en patiëntveiligheid | beschikbaarheid | (meerdere)

Voorbeelden: een afsprakenplanner draait om vertrouwelijkheid en beschikbaarheid; medicatietoediening om integriteit en patiëntveiligheid; een GGZ-dossier om extra gevoelige gegevens; een SEH-dashboard om beschikbaarheid; een patiëntportaal om identiteit en vertegenwoordiging; thuiszorg om mobiele apparaten en offline gebruik.

## 1. Vragen
Beantwoord elke vraag. Een "ja" vraagt de maatregelen, het bewijs en de vrijgavecriteria in dezelfde rij. "Nee" en "n.v.t." alleen met een reden.

| # | Vraag | Antwoord en reden | Maatregelen (controls, skills, regels) | Vereist bewijs | Vrijgavecriterium |
|---|---|---|---|---|---|
| 1 | Kan uitval van de app directe zorg onderbreken? | | 5.29/5.30, skill `continuity`, RTO/RPO | hersteltest, klinische terugvalprocedure | terugvalprocedure geoefend; RTO/RPO gemeten |
| 2 | Kan onjuiste of onvolledige informatie in de app een patiënt schaden? | | 8.26, 8.29; klinisch relevante bedrijfsregels goedgekeurd door een zorgprofessional | acceptatietests op die regels; akkoord zorgprofessional | tests geslaagd; akkoord vastgelegd |
| 3 | Bevat de app extra gevoelige gegevens (GGZ, verslaving, seksuele gezondheid, erfelijkheid, VIP's)? | | 8.3, NEN 7513, extra logcontrole, DPIA | DPIA; steekproef VIP-dossiers | DPIA vastgesteld |
| 4 | Wisselt de app gegevens uit met andere organisaties? | | 5.14, NEN 7512, skill `integrations` | `docs/uitwisseldossier.md` per koppeling | dossier compleet en goedgekeurd |
| 5 | Is informatie offline of op mobiele apparaten beschikbaar? | | NEN019, apparaatbeheer (MDM) | besluit offline-gegevens; MDM-beleid | geen dossierdata offline zonder besluit |
| 6 | Is noodtoegang (break-the-glass) nodig? | | skill `break-the-glass`, NEN012/NEN027 | review van elke noodtoegang binnen de termijn van het profiel | noodtoegang getest: met reden, zonder reden geweigerd, verloopt, gelogd |
| 7 | Gaat het om minderjarigen of wettelijk vertegenwoordigers? | | `docs/autorisatiemodel.md` | goedgekeurd autorisatiemodel | regels voor vertegenwoordiging getest |
| 8 | Doet de app automatische aanbevelingen of beslissingen (ook met AI)? | | menselijke beoordeling; AI Act-toets; MDR-toets | besluit over toepasselijkheid AI Act en MDR | besluit vastgelegd; mens beslist |
| 9 | Belandt een databasedump, back-up of export buiten de organisatie, wat is dan leesbaar? | <keuze `field_encryption` en `name_search` in `keuzes.md`; bij `none-with-reason`: hier de onderbouwing> | 8.24, skill `field-encryption`, NEN036, `beleid/cryptografiebeleid.md` | databasescan van de tester (geen test-BSN leesbaar); sleutels per omgeving buiten git | NEN036 geslaagd of uitzondering goedgekeurd; sleutels gezet en geroteerd volgens beleid |
| 10 | Hoeveel mensen raakt één incident (patiënten, medewerkers)? | <aantal of orde van grootte> | profiel, monitoring, incidentprocedure | — | — |

## 2. Integriteit en beschikbaarheid: bewijs per profiel
Kies per regel wat voor deze app nodig is. Het profiel geeft de minimale frequentie (README, sectie 4).

| Bewijs | klein | middel | ziekenhuis | Voor deze app | Laatst gedaan | Resultaat |
|---|---|---|---|---|---|---|
| Hersteltest (restore van een back-up) | jaarlijks | halfjaarlijks | per kwartaal | | | |
| Herstel van gegevens tot een tijdstip (RPO) | bij de hersteltest | bij de hersteltest | bij de hersteltest | | | |
| Consistentie na herstel (tellingen, koppelingen, logs kloppen) | steekproef | controle | controle met afstemming | | | |
| Klinische terugvalprocedure (werken zonder de app) | beschreven | geoefend | geoefend per kwartaal | | | |
| Omgaan met onvolledige informatie na herstel | beschreven | beschreven | geoefend | | | |
| Afstemming na migratie of storing (reconciliatie) | bij migratie | bij migratie | bij migratie en storing | | | |
| Uitval van een koppeling of afhankelijkheid | beschreven | getest | getest | | | |

**RTO en RPO: afgesproken tegenover gemeten.**

| | Afgesproken (`keuzes.md`) | Gemeten bij laatste hersteltest | Datum | Actie als gemeten > afgesproken |
|---|---|---|---|---|
| RTO (maximale uitval) | | | | |
| RPO (maximaal gegevensverlies) | | | | |

## 3. Vrijgavecriteria voor deze app
Voorstel voor apps met herleidbare patiëntgegevens. De organisatie stelt ze vast.

- [ ] Modelchecks gedraaid en geslaagd.
- [ ] Verplichte functionele en beveiligingsacceptatietests gedraaid en geslaagd (niet: "niet aangeleverd").
- [ ] Nul openstaande kritieke bevindingen.
- [ ] Rolmatrix en componentenlijst actueel.
- [ ] Vereiste goedkeuringen door mensen vastgelegd.
- [ ] Uitzonderingen geldig, goedgekeurd en niet verlopen.
- [ ] Terugdraai- en herstelinformatie aanwezig.
- [ ] De geteste versie is de versie die wordt uitgerold.
- [ ] De criteria uit de vragen hierboven zijn gehaald.

## 4. Restrisico
| Restrisico | Waarom geaccepteerd | Eigenaar | Geldig tot |
|---|---|---|---|
| Voorbeeld: gestructureerde gegevens (afspraaktijden, keuzelijsten, meetwaarden) en, bij `name_search=plain`, namen staan leesbaar in een databasedump | <zoeken en rekenen moeten werken; zonder BSN en vrije tekst beperkt herleidbaar> | <security officer> | <datum> |

Vastgesteld: <naam, functie (eigenaar restrisico), datum>
