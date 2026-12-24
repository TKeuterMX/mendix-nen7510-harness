# Leveranciersregister (NEN 7510 5.19–5.23, AVG art. 28, Cyberbeveiligingswet ketenzorgplicht)

Een gesprek met een leverancier is geen bewijs; een assurance-rapport of certificaat wel. Herbeoordeling jaarlijks en bij elke wijziging.

| Leverancier / dienst | Wat levert of verwerkt het | Gegevens | Locatie | Bewijs (certificaat, ISAE 3402 / SOC 2, verklaring) | Geldig tot | Verwerkersovereenkomst | Beoordeeld door | Datum |
|---|---|---|---|---|---|---|---|---|
| Mendix (Mendix Cloud) | hosting en platform | alle app-data | <regio> | NEN 7510, ISO 27001, SOC 2 Type II, ISAE 3402 (op aanvraag) | | | | |
| <AI-tool / modelleverancier> | AI-assistentie bij ontwikkelen | broncode, model; geen patiëntdata | | | | | | |
| <Bouwpartner> | ontwikkeling | broncode, testdata | | NEN 7510/ISO 27001, contract met auditrecht | | | | |
| <Add-on, bijv. Advanced Audit Trail / QSM> | | | | | | | | |

## AI-diensten (één blok per tool en model)
Vul dit in voor elke AI-tool en elk model dat het team gebruikt (`ai_tool` en `model_access` in `keuzes.md`). Vul het opnieuw in bij een nieuw model of een nieuwe versie.

| Veld | Invulling | Waarom |
|---|---|---|
| Aanbieder, rechtspersoon, product en model | | verantwoording, herhaalbaarheid |
| Modelversie | | wijzigingsbeheer |
| Verwerkingslocaties (ook bij storing of piekbelasting) | | doorgifte buiten de EER |
| Bewaring van invoer en uitvoer; training op onze invoer (ja/nee, bron in het contract) | | privacy, vertrouwelijkheid |
| Subverwerkers en contracten (verwerkersovereenkomst, DPA, ZDR-afspraak) | | keten- en juridische zekerheid |
| Toegestane gegevensclassificaties (bijv. broncode ja, synthetische testdata ja, patiëntgegevens nee) | | grenzen van gebruik |
| Tools en rechten van de agent (bestanden, shell, netwerk, MCP-servers) | | operationele verantwoordelijkheid |
| Menselijk toezicht (wie beoordeelt AI-wijzigingen, zie `REVIEW.md`) | | verantwoording |
| Laatste evaluatie (evals gedraaid) en vervaldatum goedkeuring | | herbeoordeling |
| Exitstrategie (wat als de dienst stopt of de voorwaarden wijzigen) | | continuïteit |
| Goedgekeurd door, datum | | |

**Directe modeltoegang of een eigen gateway.** Beide routes hebben zekerheid nodig op basis van het werkelijke contract en de werkelijke configuratie. Een gateway verandert niets aan wat de modelleverancier met de invoer doet; een ZDR-afspraak of EU-regio geldt alleen als het contract en de instellingen dat bevestigen. Bewaar beide als bewijs.
