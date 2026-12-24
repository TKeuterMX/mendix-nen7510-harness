# Incidentprocedure voor de app (NEN 7510 5.24–5.28, AVG art. 33/34, Cyberbeveiligingswet)

Eén gebeurtenis kan drie aparte beoordelingen nodig hebben. Doe ze alle drie, los van elkaar, en leg elke uitkomst vast. Registreer incidenten apart van gewone storingen.

| Signaal uit de app | Waar | Eerste beoordeling door |
|---|---|---|
| Inzage zonder behandelrelatie of opvallend patroon | inzagelog, reviewwachtrij | privacy officer |
| Noodtoegang zonder geldige reden | reviewwachtrij noodtoegang | privacy officer |
| Mislukte aanmeldingen, misbruik van API's | app- en platformlogs | security officer |
| Kwetsbaarheid in model of component | checks, SBOM-scan, melding leverancier | security officer |
| Patiëntgegevens in een AI-prompt, ticket of screenshot | melding ontwikkelaar, BSN-guard | privacy officer |

## Beoordeling 1: informatiebeveiligingsincident (NEN 7510)
- Is de vertrouwelijkheid, integriteit of beschikbaarheid van informatie geraakt?
- Wat is de impact op de zorg? Is er een klinische terugvalprocedure nodig (zie `docs/risicoanalyse.md`)?
- Eigenaar: security officer. Afhandeling volgens het incidentproces van de organisatie.

## Beoordeling 2: datalek (AVG art. 33 en 34)
- **Rol.** Is de organisatie verwerkingsverantwoordelijke of verwerker? Een verwerker meldt het lek zonder onnodige vertraging aan de verwerkingsverantwoordelijke. Alleen de verwerkingsverantwoordelijke meldt aan de Autoriteit Persoonsgegevens (AP).
- **Melden aan de AP:** binnen 72 uur nadat de verwerkingsverantwoordelijke het lek ontdekte, tenzij het lek waarschijnlijk geen risico oplevert voor de rechten en vrijheden van betrokkenen. Niet elk lek hoeft dus naar de AP; de afweging wel vastleggen.
- **Later dan 72 uur:** meld toch, met de reden van de vertraging.
- **Betrokkenen informeren:** bij een waarschijnlijk hoog risico, zonder onnodige vertraging.
- **Documenteren:** elk datalek, ook als het niet gemeld wordt: feiten, gevolgen, genomen maatregelen en de redenering.
- Eigenaar: privacy officer of FG.

## Beoordeling 3: significant incident (Cyberbeveiligingswet / NIS2)
- **Valt de organisatie onder de wet?** *Te verifiëren bij de jurist:* de inwerkingtreding, of de organisatie onder de wet valt, en de drempels voor een significant incident.
- **Termijnen volgens NIS2 art. 23:** vroegtijdige waarschuwing binnen 24 uur, incidentmelding binnen 72 uur, eindrapport uiterlijk één maand na de incidentmelding. *Te verifiëren bij de jurist:* of de Nederlandse uitvoering deze termijnen ongewijzigd overneemt, en de meldroute.
- **Z-CERT** is de CERT voor de zorg en kan ondersteunen bij de afhandeling.
- Eigenaar: security officer, met de bestuurder voor de melding.

## Registratie
| Datum ontdekt | Beschrijving | Impact op zorg | 1. Beveiligingsincident (ja/nee, ernst) | 2. Datalek (rol, AP gemeld ja/nee en waarom, betrokkenen geïnformeerd, reden vertraging) | 3. Significant incident (ja/nee/n.v.t., gemeld wanneer) | Maatregel | Afgesloten |
|---|---|---|---|---|---|---|---|
