# Beleid veilig ontwikkelen met Mendix en AI (NEN 7510 8.25)

*Sjabloon. Neem over in uw ISMS, vul de <velden> in en laat vaststellen door <eigenaar>.*

1. **Toepassingsgebied.** Alle Mendix-apps van <organisatie> die gezondheidsgegevens verwerken, gebouwd door eigen ontwikkelaars of door <bouwpartner>, met of zonder AI-assistentie.
2. **Werkwijze.** Het team werkt met de NEN 7510-harness: `AGENTS.md`, `REVIEW.md`, `keuzes.md`, de checks en de pijplijn. Afwijken kan alleen met een besluit in `docs/decisions/`.
3. **Eisen vooraf.** Elke wijziging begint met een intent en, vanaf risiconiveau routine, een spec met beveiligings-, privacy- en loggingeisen (8.26).
4. **AI-gebruik.** Alleen de AI-tools en modeltoegang uit `keuzes.md` en het AI-toolregister. Geen patiëntgegevens in prompts, ook niet zonder BSN (namen, diagnoses, screenshots, brieven). De AI-agent werkt niet in of met productieomgevingen. Alle AI-wijzigingen worden door een mens beoordeeld en zijn herkenbaar (`Assisted-by:`).
5. **Risicoanalyse.** Elke app heeft een risicoanalyse (`docs/risicoanalyse.md`) met vrijgavecriteria en een eigenaar van het restrisico. Een release gaat alleen live als die criteria gehaald zijn.
6. **Review en vrijgave.** Volgens `REVIEW.md`: routine één reviewer, critical twee, waarvan één CODEOWNER. Alleen mensen mergen naar main en zetten in productie (8.32).
7. **Testen.** Geautomatiseerde checks bij elke wijziging; verificatie door een aparte tester-agent (ontwikkelaarsverificatie, geen onafhankelijke goedkeuring); acceptatietests uit de spec; pentest van de app <frequentie, bijv. jaarlijks en bij grote wijzigingen> (8.29).
8. **Testgegevens.** Alleen synthetische gegevens (8.33).
9. **Uitbesteding.** <Bouwpartner> werkt volgens dit beleid; vastgelegd in het contract, met auditrecht (8.30).
10. **Evaluatie.** Jaarlijks, en bij een nieuw AI-model of nieuwe tool: evals opnieuw draaien en dit beleid toetsen.

Vastgesteld: <naam, functie, datum>
