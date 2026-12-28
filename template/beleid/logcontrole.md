# Controle van de inzagelog (NEN 7513, NEN 7510 8.15–8.16)

Loggen alleen is niet genoeg: de organisatie controleert de log actief op onrechtmatige inzage.

| Wat | Wie | Hoe vaak |
|---|---|---|
| Steekproef inzage zonder behandelrelatie (via noodtoegang) | <privacy officer> | dagelijks (overzicht noodtoegang) |
| Steekproef op opvallende patronen (veel dossiers, VIP's, eigen familie) | <privacy officer> | <maandelijks> |
| Verzoeken van patiënten "wie zag mijn dossier" | <functionaris> | op verzoek, binnen <termijn> |

- Opslag: `log_store` uit `keuzes.md`.
- Bevindingen gaan naar het incidentproces (`beleid/incidentprocedure.md`).

## De log is aantoonbaar ongewijzigd (hashketen)
Alleen-toevoegen in de app houdt gebruikers tegen, niet iemand met toegang tot de database of een back-up. Bij `log_store=app-entity` verzegelt de app elk inzage-event in een hashketen (regel NEN039, skill `inzage-logging`): elk zegel heeft een volgnummer zonder gaten en een HMAC-SHA256 over de velden van het event en het vorige zegel, met een sleutel die per omgeving buiten de database staat. Een controle-microflow meldt de eerste breuk, het eerste gat of events zonder zegel.

| Onderdeel | Invulling |
|---|---|
| Wie draait de ketencontrole en bekijkt de uitkomst | <privacy officer>, dagelijks automatisch, plus bij elke steekproef |
| Waar het laatste zegel dagelijks buiten de database wordt vastgelegd (anker) | <bijv. externe logopslag, write-once opslag, mailbox privacy officer> |
| Wie beheert de ketensleutel (`LogChainKey`) | <security officer>; nooit dezelfde persoon als de databasebeheerder (`beleid/cryptografiebeleid.md`) |
| Wat bij een breuk | Incident (`beleid/incidentprocedure.md`): bewaar de database, vergelijk met het anker en de back-ups |

Kies een externe, onveranderbare opslag (`log_store=advanced-audit-trail` of een SIEM met write-once bewaring) als databasebeheerders niet onafhankelijk zijn van wie gelogd wordt, of als de risicoanalyse dat vraagt.

## De log is zelf gevoelig
Een inzage-event laat zien welke patiënt zorg kreeg, bij welke afdeling, wanneer, en wat er gezocht is. Alleen al de naam van de specialist kan een diagnose verraden (bijvoorbeeld een oncoloog of een psychiater). Noodtoegang bevat vrije tekst met de reden. De log kan dus gezondheidsgegevens bevatten (bijzondere persoonsgegevens, art. 9 AVG): behandel hem zo.

| Onderwerp | Wat u vastlegt |
|---|---|
| DPIA | De logopslag, de exports en het doorsturen naar een SIEM staan in de DPIA. |
| Minimalisatie | Welke velden u logt. Zoektermen en vrije tekst bij noodtoegang alleen als het doel dat vraagt. Geen medische inhoud in de log. |
| Toegang tot de log | Wie de log mag lezen (reviewers, beheerders, SIEM-beheer). Elke raadpleging wordt zelf gelogd. Niemand beoordeelt zijn eigen inzage. |
| Doorsturen | Naar welk systeem, met welke verwerker, en of daar dezelfde toegang en bewaartermijn gelden. |
| Back-ups | Back-ups van de log volgen dezelfde bewaartermijn en toegang. |
| Verzoeken van betrokkenen | Hoe u inzageverzoeken afhandelt, en wat u niet toont (bijvoorbeeld de naam van een medewerker, als daar een reden voor is). |
| Schermweergave | Gemaskeerde identificatie op het scherm is maar één stap. Het geldt niet voor exports, back-ups en doorgestuurde logs. |

## Bewaartermijn: een expliciet besluit
De bewaartermijn van de inzagelog is een eigen besluit. Stel die niet automatisch gelijk aan de bewaartermijn van het medisch dossier. Laat het besluit juridisch toetsen en leg vast:

| Onderdeel | Invulling |
|---|---|
| Doel van de log | <bijv. controle op onrechtmatige inzage, inzageverzoeken van patiënten> |
| Toepasselijke regels | <NEN 7513, AVG, eventuele sectorregels> |
| Wettelijke termijnen | <termijn en bron> |
| Uitzonderingen | <bijv. lopend onderzoek of incident: langer bewaren tot afsluiting> |
| Gekozen termijn | <termijn> |
| Getoetst door | <jurist / FG, datum> |

Pas dezelfde termijn toe op de opslag in de app, exports (`docs/logreview/`, CSV), back-ups en doorgestuurde logs (SIEM).

De module `NEN7513InzageLog` staat standaard op 1825 dagen, met de opschoning uit. Dat is een standaardwaarde, geen besluit. Zet de constanten op de gekozen termijn en zet de opschoning pas aan na het besluit hierboven.

Met de hashketen (`log_store=app-entity`) blijft de opschoning van de module altijd uit (`NEN7513InzageLog.OpschonenAan` = false in elke omgeving): die verwijdert events maar niet hun zegels, waarna de controle een breuk meldt. De app schoont op met een eigen `[LOG-RETENTION]`-flow (regel NEN039, skill `inzage-logging`): die verwijdert de oudste zegels samen met hun events, op volgorde van volgnummer, en legt per run een checkpoint vast (laatste verwijderde volgnummer en hash, met een eigen HMAC). De controle begint bij het laatste checkpoint, en het checkpoint gaat mee in het dagelijkse anker. Zet de termijn van die flow op de gekozen bewaartermijn.
