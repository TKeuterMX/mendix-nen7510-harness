# Koppelingen (NEN 7512, NEN 7510 5.14)

Per koppeling met een andere organisatie hoort een blok in `docs/uitwisseldossier.md`.

| Koppeling | Richting | Partij | Gegevens | Vertrouwensniveau NEN 7512 | Authenticatie | Logging uitwisseling | Uitwisseldossier compleet |
|---|---|---|---|---|---|---|---|

## SSO (identiteitsprovider uit `keuzes.md`, `idp`)

Vul dit in als `sso_by_agent` op `yes` of `prepare` staat (skill `user-lifecycle`). Bij `prepare` bereidt de agent alles voor en rondt een mens de koppeling af; tot dan is SSO niet actief.

| Onderdeel | Waarde |
|---|---|
| Identiteitsprovider | (bijv. Microsoft Entra ID, tenant ...) |
| Discovery-URL | constante `SSO_DiscoveryUrl`, per omgeving gezet |
| Client-id / secret | constanten `SSO_ClientId`, `SSO_ClientSecret`, zonder standaardwaarde (NEN008) |
| Redirect-URL | `<app-url>/oauth/v2/callback` (OIDC SSO-module) |
| Claims | `sub`, `email`, `name`, `groups` (of `roles`) |
| Groep -> gebruikersrol | `SSO_Group_<Rol>` per rol: ... |
| Lokaal inloggen | blijft aan voor: ... (reden) |
| Wie registreert de app bij de IdP | ... |

Open stappen voor een mens: OIDC SSO-module installeren, client invoeren op de beheerpagina van de module, constanten per omgeving zetten, per rol één aanmelding testen.
