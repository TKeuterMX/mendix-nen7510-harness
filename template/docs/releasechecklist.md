# Releasechecklist (NEN 7510 8.29, 8.32, 5.30)

- [ ] Alle PR's in deze release hebben de vereiste reviews (REVIEW.md) en groene checks.
- [ ] Acceptatietests gedraaid en geslaagd; resultaat in `tests.json`. "Niet aangeleverd" is niet geslaagd.
- [ ] De vrijgavecriteria uit `docs/risicoanalyse.md` zijn gehaald; restrisico's hebben een eigenaar en zijn niet verlopen.
- [ ] De geteste versie is de versie die wordt uitgerold.
- [ ] Geen verlopen uitzonderingen (`tools/audit exceptions --expired` is leeg).
- [ ] Wijzigingen in rollen en toegang bekeken (`role-matrix-diff.md` in het releasebewijs).
- [ ] SSO/MFA en services met patiëntgegevens zijn **in gebruik genomen**, niet alleen voorbereid: een groene NEN038/NEN035 is voorbereid. Voor productie: export van het IdP-beleid (MFA/voorwaardelijke toegang voor deze app) en akkoord van de ontvanger met een geslaagde uitwisseling, meegegeven met `tools/evidence --commissioned sso-mfa=<bestand> --commissioned exchange=<bestand>`.
- [ ] Documentatiepaden `/rest-doc/`, `/api-doc/`, `/odata-doc/` en `/ws-doc/` zijn dicht in deze omgeving (toegangsbeperking per pad); gecontroleerd zonder in te loggen.
- [ ] Beheerderswachtwoord (MxAdmin) per omgeving zelf gezet bij de deploy, niet het modelwachtwoord; vastgelegd per omgeving (wie, wanneer; nooit het wachtwoord zelf).
- [ ] Datamigraties: terugdraaibaar of hersteltest gedaan.
- [ ] Terugdraaiplan vastgelegd.
- [ ] Releasebewijs gemaakt: `tools/evidence <versie> --approver <naam> --target <omgeving> --rollback "<plan>"`.
- [ ] `evidence.zip` als bijlage bij de release; `docs/releases/<versie>/` gecommit.
- [ ] Deploy naar productie door een mens, na akkoord van de product owner.
- [ ] De verificatie door de tester-agent (`docs/verify/report.md`) telt als ontwikkelaarsverificatie, niet als onafhankelijke goedkeuring.
