# Testdatabeleid (NEN 7510 8.33)

- Ontwikkel-, test- en acceptatieomgevingen bevatten alleen synthetische gegevens (skill `test-data`).
- Test-BSN's beginnen met 999 en voldoen aan de elfproef.
- Productiegegevens (ook "geanonimiseerd") alleen met schriftelijk akkoord van de privacy officer, vastgelegd in `docs/decisions/`, met dezelfde beveiliging als productie en verwijdering na <termijn>.
- Controle: de bsn-guard en `checks/bsn-scan.py` blokkeren echte BSN-achtige nummers in bestanden en commits.
- Let op: de BSN-guard vangt alleen BSN's. Namen, geboortedata, diagnoses, brieven, screenshots, foutmeldingen en supporttickets zonder BSN glippen erdoor. Daartegen helpen synthetische data, gescheiden omgevingen (de AI-agent heeft geen toegang tot productie) en een gecontroleerde AI-verwerking (`beleid/leveranciersregister.md`).
