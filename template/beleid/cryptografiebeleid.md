# Cryptografiebeleid (NEN 7510-2 8.24, AVG art. 32)

*Sjabloon. Stel vast met de security officer en de privacy officer. Dit beleid gaat over de versleuteling die de app zelf doet; versleuteling van netwerk, schijven en back-ups door de hosting valt onder het ISMS en het leveranciersbeheer (`beleid/leveranciersregister.md`).*

## Waarom
Een databasedump, back-up of export die buiten de organisatie belandt, mag niet laten zien wie de patiënten zijn of wat er met hen aan de hand is. Toegangsregels en de inzagelog beschermen tegen gebruikers van de app, niet tegen iemand met een kopie van de database. Schijfversleuteling van het platform helpt niet meer zodra de dump eruit is. Daarom versleutelt de app gevoelige velden zelf, en staan de sleutels nooit naast de gegevens.

## Wat versleuteld wordt
Volgens `keuzes.md` (`field_encryption`, `name_search`), afgedwongen door regel NEN036 en gecontroleerd door de tester (databasescan na het seeden):

| Gegeven | `bsn+health+contact` (aanbevolen) | `bsn+health` | `none-with-reason` |
|---|---|---|---|
| BSN (elke persistente entiteit) | versleuteld + blinde index | versleuteld + blinde index | leesbaar (uitzondering) |
| Vrije tekst van dossierinhoud (notities, uitslagen, redenen) | versleuteld | versleuteld | leesbaar (uitzondering) |
| Geboortedatum, adres en contactgegevens | versleuteld | leesbaar | leesbaar (uitzondering) |
| Naam | `name_search=plain`: leesbaar; `exact-hash`: versleuteld + blinde index op achternaam | idem | leesbaar |

Gestructureerde gegevens (keuzelijsten, getallen, tijdstippen van gebeurtenissen) blijven leesbaar; dat restrisico staat in `docs/risicoanalyse.md`.

Gevolg voor gebruikers: zoeken op een volledig BSN werkt (via de blinde index), zoeken op een deel van een BSN niet. Met `exact-hash` alleen exact zoeken op achternaam, niet op een deel van de naam en niet sorteren op naam.

## Algoritmen en middelen
- Veldversleuteling: Marketplace-module **Encryption** (Mendix, Platform-ondersteund, content ID 1011), AES-256 in GCM-modus, prefix `{AES3}`; sleutel van precies 32 tekens.
- Blinde index voor zoeken: HMAC-SHA256 (Community Commons, `GenerateHMAC_SHA256`) over het genormaliseerde BSN, met een **eigen** sleutel. Geen gewone hash: er zijn maar 10^9 BSN's, die zijn zonder sleutel in minuten allemaal te berekenen.
- Wachtwoorden: niet versleutelen maar hashen met BCrypt (platform, NEN031).
- Transport: TLS (Mendix Cloud of hosting; NEN022 voor uitgaande koppelingen).

## Sleutelbeheer
| Sleutel | Waar | Wie zet hem | Wie heeft toegang | Nooit |
|---|---|---|---|---|
| `Encryption.EncryptionKey` (per omgeving) | constante in Mendix Cloud of de kluis van de hosting | <rol> | <rollen> | in het model (standaardwaarde), in git, in een prompt of in een bestand |
| `<Module>.BlindIndexKey` (per omgeving, anders dan de versleutelsleutel) | idem | <rol> | <rollen> | idem |
| Ontwikkel- en testsleutels | per run gegenereerd (`tools/acceptance --const ...=@random`) of lokaal in de run-configuratie | ontwikkelaar | ontwikkelaar | gedeeld met productie, in git |

- Elke omgeving heeft eigen sleutels; productiesleutels komen nooit in ontwikkel- of testomgevingen.
- Back-ups en sleutels worden apart bewaard en apart beheerd: wie een back-up heeft, heeft niet de sleutel.
- Verlies van de sleutel betekent verlies van de gegevens: bewaar een kopie in de kluis met dubbele autorisatie.

## Rotatie
- De versleutelsleutel minstens <jaarlijks> roteren, en direct bij een vermoeden van lekken (incidentprocedure).
- Procedure: skill `field-encryption`, sectie *Key rotation* (her-versleuteljob met de vorige sleutel als aparte constante, eerst getest op een herstelde kopie, aantallen per entiteit vastgelegd).
- De oude sleutel blijft in de kluis zolang er back-ups met die sleutel bestaan; daarna vernietigen.

| Datum | Omgeving | Sleutel (id, nooit de waarde) | Reden | Aantallen her-versleuteld | Uitgevoerd door | Gecontroleerd door |
|---|---|---|---|---|---|---|

## Uitzondering
`field_encryption=none-with-reason` kan alleen met een onderbouwing in `docs/risicoanalyse.md` en een uitzondering in `checks/exceptions.tsv` (regel NEN036, doel `field-encryption`), goedgekeurd door de security officer, met een vervaldatum.

Vastgesteld: <naam, functie>, <datum>
