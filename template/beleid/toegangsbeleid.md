# Toegangs- en authenticatiebeleid (NEN 7510-2 5.15–5.18, 8.2, 8.5)

*Sjabloon. Stel vast met de security officer en de privacy officer. Dit beleid gaat over hoe medewerkers in deze app inloggen en wie rollen toekent; het identiteitsbeheer in de identity provider (in- en uitdienst, groepen) valt onder het ISMS van de organisatie (`beleid/raci.md`).*

## Waarom
Een wachtwoord alleen is voor een app met patiëntgegevens niet genoeg: een gelekt of geraden wachtwoord opent dan elk dossier waar die medewerker bij mag. In de proefrun van december 2026 draaiden de apps op lokale wachtwoorden en kon de beheerder zichzelf een zorgrol geven. Daarom: inloggen via de identity provider met meerdere factoren (MFA), lokale wachtwoorden alleen lokaal en in test, en rollen toekennen alleen geauditeerd.

## Inloggen
Volgens `keuzes.md` (`idp`, `sso_by_agent`, `mfa`), afgedwongen door regel NEN038 en gecontroleerd door de tester:

| Omgeving | Hoe medewerkers inloggen | Lokale wachtwoorden |
|---|---|---|
| Lokaal (ontwikkelaar) en de testrun van de tester | Lokale testaccounts (synthetisch) | Ja: constante `LokaalInloggenToegestaan` = `true` |
| Test, acceptatie, productie | Identity provider (`idp`) met SSO en MFA | Nee: `LokaalInloggenToegestaan` = `false` (standaard); lokale accounts worden bij het opstarten gedeactiveerd |
| Ingebouwde beheerder (`MxAdmin`) | Alleen voor noodgevallen, willekeurig wachtwoord per omgeving | Gebruik wordt gelogd en beoordeeld |

- **MFA** wordt afgedwongen bij de identity provider met voorwaardelijke toegang (Entra ID: Conditional Access) voor alle gebruikers van deze app. Waar de identity provider het meestuurt (`amr` met `mfa`, of `acr`), weigert de app een aanmelding zonder MFA.
- **Bewijs per release:** een export of schermafdruk van het beleid voor voorwaardelijke toegang van deze app-registratie, met datum, in het releasebewijs. De app kan niet zien hoe de identity provider is ingesteld; dit bewijs is de controle.
- **Afwijken** (`mfa=none-with-reason` of `sso_by_agent=no`) kan alleen met een verwijzing naar de risicoanalyse en een uitzondering die de security officer goedkeurt (`checks/exceptions.tsv`, met eigenaar en vervaldatum). Leg vast wanneer de overstap komt.

| Onderdeel | Invulling |
|---|---|
| Identity provider en tenant | <bijv. Entra ID, tenant> |
| Beleid voor voorwaardelijke toegang (naam, scope) | <naam, alle gebruikers van de app-registratie> |
| Toegestane MFA-methoden | <bijv. authenticator-app, FIDO2; geen sms> |
| Wie beheert het beleid | <IdP-beheerder> |
| Hoe vaak gecontroleerd | <per release en bij wijziging> |

## Rollen toekennen
- Zorgrollen komen bij voorkeur uit groepen in de identity provider (tabel groep → rol in `docs/integrations.md`).
- De accountbeheerder heeft een eigen rol, nooit `Administration.Administrator` en nooit zelf een zorgrol. Een zorgrol toekennen of wijzigen gaat alleen via de geauditeerde flow; de privacy officer beoordeelt die wijzigingen (`docs/autorisatiemodel.md`, regel NEN037).
- Hercertificering: wie welke rol heeft, met de frequentie uit het profiel (`keuzes.md`, `profile`).

## Wijzigingen
| Datum | Wijziging | Goedgekeurd door |
|---|---|---|
