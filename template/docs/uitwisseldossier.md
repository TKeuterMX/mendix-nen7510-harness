# Uitwisseldossier per koppeling (NEN 7512, NEN 7510-2 5.14)

*Sjabloon. Eén blok per koppeling die gezondheidsgegevens uitwisselt met een andere organisatie. Het overzicht van alle koppelingen staat in `docs/integrations.md`. Dit dossier is ondersteuning voor veilige uitwisseling. Het is nog niet onafhankelijk getoetst aan de eisen van NEN 7512; laat de vertrouwenseisen en het bewijs valideren.*

## Koppeling: <naam>
- **Richting:** inkomend | uitgaand | beide
- **Technisch:** <REST / OData / FHIR / bestand>, endpoint per omgeving in constanten
- **Eigenaar:** <naam, functie>

| # | Onderdeel | Invulling | Bewijs | Goedgekeurd door, datum |
|---|---|---|---|---|
| 1 | Doel van de uitwisseling | | vastgesteld verwerkingsdoel | |
| 2 | Verzendende en ontvangende partij | | geverifieerde identiteit van beide organisaties (bijv. AGB, URA, KvK) | |
| 3 | Gegevenscategorieën | | goedgekeurde gegevensset (alleen wat nodig is) | |
| 4 | Grondslag | | vastgelegde juridische beoordeling (AVG, WGBO, toestemming waar nodig; Wabvpz: uitdrukkelijke toestemming bij beschikbaarstellen via een elektronisch uitwisselingssysteem, te verifiëren bij de jurist) | |
| 5 | Identiteitszekerheid (vertrouwensniveau) | | besluit over het niveau en hoe de authenticatie het haalt (bijv. mutual TLS met UZI- of PKIoverheid-certificaat) | |
| 6 | Autorisatie | | goedgekeurde rollen en rechten aan beide kanten | |
| 7 | Integriteit | | eisen aan uitwisseling en afstemming (volledigheid, dubbele berichten, foutafhandeling) | |
| 8 | Beschikbaarheid | | serviceniveau en terugvaloptie bij uitval | |
| 9 | Logging | | uitwisselingsevents (`Log_Uitwisseling`) gekoppeld aan het bericht (trace id) | |
| 10 | Incidentafhandeling | | wie meldt wat aan wie over de organisatiegrens heen | |
| 11 | Verantwoordelijkheden leverancier | | contract en assurance-bewijs (`beleid/leveranciersregister.md`) | |
| 12 | Beëindiging | | procedure voor intrekken van toegang en verwijderen van gegevens | |
