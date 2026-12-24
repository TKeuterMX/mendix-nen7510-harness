# RACI informatiebeveiliging van de app

"Niet duidelijk wie verantwoordelijk is" is het risico dat alle partijen noemen. Vul in met namen uit `keuzes.md`.
R = voert uit, A = eindverantwoordelijk, C = geraadpleegd, I = geïnformeerd.

| Activiteit | Product owner | Ontwikkelteam / partner | Security officer | Privacy officer | Mendix (platform) | Directie |
|---|---|---|---|---|---|---|
| Eisen per wijziging (intent/spec) | A | R | C | C | | |
| Toegangsmodel en rollen | A | R | C | C | | |
| Review en vrijgave release | A | R | C | | | I |
| Uitzonderingen goedkeuren | C | R | A | C | | |
| Controle inzagelog en noodtoegang | I | | C | A/R | | |
| Hercertificering gebruikers | A | | C | I | | |
| IdP-configuratie, MFA- en aanmeldbeleid | C | C (SSO-module in de app) | A | I | C (platform) | |
| Joiner/mover/leaver, tijdelijke en externe medewerkers | A | | C | I | | I |
| Service-identiteiten (koppelingen, beheeraccounts) | C | R | A | | C | |
| Applicatierisicoanalyse (`docs/risicoanalyse.md`) | A | R | C | C | | I |
| Autorisatiemodel zorg (`docs/autorisatiemodel.md`) | A | C | C | C | | |
| Bewaartermijn inzagelog (juridisch getoetst) | C | | C | A/R | | I |
| Hersteltest en continuïteit | A | R | C | | C | I |
| Incidentafhandeling en Cbw-melding | C | R | A | R (datalek) | C | I |
| Leveranciersbeoordeling | C | | A/R | C | I | |
| Directiebeoordeling | I | | R | C | | A |

## Identiteit en toegang: wat telt als bewijs
De keuze voor een identity provider (`idp` in `keuzes.md`) is een voornemen. Bewijs is:
- de uitgerolde configuratie van IdP en app (export of schermafdruk met datum);
- het beleid dat echt wordt toegepast, zoals MFA en voorwaardelijke toegang;
- verslagen van de periodieke rolreview (hercertificering);
- het proces voor in dienst, van functie wisselen en uit dienst (joiner/mover/leaver), ook voor tijdelijke en externe medewerkers;
- een lijst van service-identiteiten met eigenaar en laatste controle.

Mendix levert het platform en de SSO-module. De IdP en het beleid liggen bij de eigen infrastructuur. Het proces en de rolkeuzes liggen bij de organisatie.
