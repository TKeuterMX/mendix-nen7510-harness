(import (scheme base) (mendix))
;; Fixture with one planted defect per NEN rule. Applied by tests/fixture/build.sh on a blank 11.18 app.
(create-module! 'Zorg)
(add-domain! '(domain Zorg
  (entities (Patient (attributes (Naam String 200) (BSN String 9) (Geboortedatum DateTime)))
            (Afspraak (attributes (Tijdstip DateTime) (Reden String 200)))
            (Notitie (attributes (Tekst String 2000) (Diagnose String 500)))
            (PatientKopie (attributes (Naam String 200)) (persistable #f)))
  (associations (Afspraak_Patient Zorg.Afspraak Zorg.Patient))))
(set-documentation! 'Zorg.Patient "Patientdossier. [NEN7513]")
(set-documentation! 'Zorg.Afspraak "Afspraak van een patient. [NEN7513]")
(set-documentation! 'Zorg.PatientKopie "Niet-persistente kopie van patientgegevens. [NEN7513]")
;; Notitie has Diagnose but no [NEN7513] tag -> NEN013. It also gets no access rule -> NEN001.
(add-module-role! 'Zorg.Zorgverlener "Behandelt patienten.")
(add-module-role! 'Zorg.Beheerder "Beheert de applicatie.")
(add-user-role! 'Zorgverlener '(System.User Zorg.Zorgverlener))
(add-user-role! 'Beheerder '(System.User Zorg.Beheerder))
(add-user-role! 'Gast '(System.User Zorg.Zorgverlener))
;; NEN002: read rule without XPath on a [NEN7513] entity (another rule with XPath does not help).
(grant! 'Zorg.Patient 'Zorg.Zorgverlener 'read-only)
(grant! 'Zorg.Afspraak 'Zorg.Zorgverlener 'read-only '(xpath "[Zorg.Afspraak_Patient/Zorg.Patient/Naam != empty]"))
;; NEN012: microflow allowed for a role, retrieves Patient without entity access.
(create-microflow! 'Zorg
  '(microflow DS_Patient_List
     (returns (list Zorg.Patient))
     (1 retrieve Patienten (from Zorg.Patient))
     (2 end "$Patienten")))
(allow! 'Zorg.DS_Patient_List 'Zorg.Zorgverlener)
;; NEN009 (database source on Patient) and NEN010 (microflow source without inzage logging).
(create-page! 'Zorg
  '(page Patient_Overview (layout Atlas_Core.Atlas_Default) (title "Patienten")
     (placeholder Main
       (list-view patientList (database-source Zorg.Patient)
         (dynamic-text patientNaam "{1}" Zorg.Patient.Naam))
       (list-view patientListMf (microflow-source Zorg.DS_Patient_List)
         (dynamic-text patientNaamMf "{1}" Zorg.Patient.Naam)))))
(allow! 'Zorg.Patient_Overview 'Zorg.Zorgverlener)
;; NEN007: published REST service without authentication.
(create-microflow! 'Zorg
  '(microflow PRS_Ping
     (returns String)
     (1 end "'pong'")))
(create-published-rest-service! 'Zorg
  '(published-rest-service PRS_Zorg (location "rest/zorg/v1") (authentication)
     (resource ping (operation get "" Zorg.PRS_Ping))))
;; NEN007 again: a published OData service without authentication.
(create-published-odata-service! 'Zorg
  '(published-odata-service ODATA_Zorg (location "odata/zorg/v1") (authentication) (entity Zorg.Afspraak)))
;; NEN012 through a sub-microflow: the callable flow applies entity access, the sub-microflow it calls does not.
(create-microflow! 'Zorg
  '(microflow SUB_Patient_All
     (returns (list Zorg.Patient))
     (1 retrieve Alle (from Zorg.Patient))
     (2 end "$Alle")))
(create-microflow! 'Zorg
  '(microflow ACT_Patient_Export
     (1 call Zorg.SUB_Patient_All (result Alle))
     (2 end)))
(transform! 'Zorg.ACT_Patient_Export (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.ACT_Patient_Export 'Zorg.Zorgverlener)
;; NEN008: secret constant with a default value.
(create-constant! 'Zorg 'ApiKey 'String "sk-test-1234567890")
;; NEN011: a Java action.
(create-java-action! 'Zorg '(java-action Zorg.JA_Hash (parameters (value String)) (returns String)))
;; NEN003-006: app security.
(set-security-level! 'prototype)
(set-demo-users! #t)
(set-anonymous-access! 'Gast)
(transform! (car (documents 'ProjectSecurity)) (lambda (root) (with root 'strictMode #f)))
;; NEN014: the guest role Gast holds Zorg.Zorgverlener, which reads Zorg.Patient and Zorg.Afspraak (set above).
;; NEN015: the Afspraak rule above constrains on Naam != empty, not on [%CurrentUser%].
;; NEN016: ODATA_Zorg above publishes Zorg.Afspraak with the default read mode (straight from the database).
;; NEN010: a nanoflow data source on Patient, and a microflow data source whose inzage log call fails open (Continue).
(create-microflow! 'Zorg
  '(nanoflow DSN_Patient_List
     (returns (list Zorg.Patient))
     (1 retrieve Patienten (from Zorg.Patient))
     (2 end "$Patienten")))
(allow! 'Zorg.DSN_Patient_List 'Zorg.Zorgverlener)
(create-microflow! 'Zorg
  '(microflow SUB_Inzage_Log
     (1 log info "'Inzage'" "Inzage gelogd")
     (2 end)))
(create-microflow! 'Zorg
  '(microflow DS_Patient_FailOpen
     (returns (list Zorg.Patient))
     (1 retrieve Patienten (from Zorg.Patient))
     (2 call Zorg.SUB_Inzage_Log (on-error continue))
     (3 end "$Patienten")))
(transform! 'Zorg.DS_Patient_FailOpen (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.DS_Patient_FailOpen 'Zorg.Zorgverlener)
(create-page! 'Zorg
  '(page Patient_Lists (layout Atlas_Core.Atlas_Default) (title "Patienten 2")
     (placeholder Main
       (list-view patientListNf (nanoflow-source Zorg.DSN_Patient_List)
         (dynamic-text patientNaamNf "{1}" Zorg.Patient.Naam))
       (list-view patientListFo (microflow-source Zorg.DS_Patient_FailOpen)
         (dynamic-text patientNaamFo "{1}" Zorg.Patient.Naam)))))
(allow! 'Zorg.Patient_Lists 'Zorg.Zorgverlener)
;; NEN010 still fires on a non-persistent copy filled with dossier data (the create-only exemption must not cover it):
;; one flow copies from a Patient parameter, one retrieves the Patient first. Neither logs the inzage.
(create-microflow! 'Zorg
  '(microflow DS_PatientKopie_Param
     (parameter Patient Zorg.Patient)
     (returns Zorg.PatientKopie)
     (1 create K Zorg.PatientKopie (set Zorg.PatientKopie.Naam "$Patient/Naam"))
     (2 end "$K")))
(transform! 'Zorg.DS_PatientKopie_Param (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.DS_PatientKopie_Param 'Zorg.Zorgverlener)
(create-microflow! 'Zorg
  '(microflow DS_PatientKopie_Retrieve
     (returns Zorg.PatientKopie)
     (1 retrieve P (from Zorg.Patient) (first))
     (2 create K Zorg.PatientKopie (set Zorg.PatientKopie.Naam "$P/Naam"))
     (3 end "$K")))
(transform! 'Zorg.DS_PatientKopie_Retrieve (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.DS_PatientKopie_Retrieve 'Zorg.Zorgverlener)
(create-page! 'Zorg
  '(page Patient_Kopie (layout Atlas_Core.Atlas_Default) (parameter Patient Zorg.Patient) (title "Kopie")
     (placeholder Main
       (data-view kopieParam (microflow-source Zorg.DS_PatientKopie_Param (Patient (page-parameter Patient)))
         (dynamic-text kopieNaamP "{1}" Zorg.PatientKopie.Naam))
       (data-view kopieRetrieve (microflow-source Zorg.DS_PatientKopie_Retrieve)
         (dynamic-text kopieNaamR "{1}" Zorg.PatientKopie.Naam)))))
(allow! 'Zorg.Patient_Kopie 'Zorg.Zorgverlener)
;; NEN012 over an association: a callable microflow retrieves the Patient of an Afspraak without entity access.
(create-microflow! 'Zorg
  '(microflow ACT_Afspraak_Patient
     (parameter Afspraak Zorg.Afspraak)
     (1 retrieve Patient (over Afspraak Zorg.Afspraak_Patient))
     (2 end)))
(allow! 'Zorg.ACT_Afspraak_Patient 'Zorg.Zorgverlener)
;; NEN018: a published REST operation whose microflow retrieves Patient without entity access.
;; Also NEN035: no {parameter} and a list of Patient (bulk), and no treatment-relation XPath.
(create-microflow! 'Zorg
  '(microflow PRS_Patienten
     (returns (list Zorg.Patient))
     (1 retrieve Patienten (from Zorg.Patient))
     (2 end "$Patienten")))
(create-published-rest-service! 'Zorg
  '(published-rest-service PRS_Dossier (location "rest/dossier/v1") (roles Zorg.Beheerder)
     (resource patienten (operation get "" Zorg.PRS_Patienten))))
;; NEN017 and NEN018: a published SOAP web service without authentication; its operation's sub-microflow bypasses access.
(create-document! 'Zorg
  '(WebServices$PublishedWebService (name "WS_Zorg")
     (versionedServices (WebServices$VersionedService (headerAuthentication None)
       (operations (WebServices$PublishedOperation (name "GetPatienten") (microflow Zorg.SUB_Patient_All)))))))
;; NEN019: an offline profile that synchronizes Patient to the device.
(add-navigation-profile! 'Responsive_offline 'responsive-offline)
(set-home-page! 'Responsive_offline 'MyFirstModule.Home_Web)
(transform! 'Responsive_offline
  (lambda (root) (with root 'offlineEntityConfigs (list '(OfflineEntityConfig (entity Zorg.Patient) (syncMode All))))))
;; NEN020: a classic data grid over Patient with an Export to Excel button.
(create-page! 'Zorg
  '(page Patient_Export (layout Atlas_Core.Atlas_Default) (title "Export")
     (placeholder Main (dynamic-text exportTitle "Export"))))
(add-widget! (placeholder 'Zorg.Patient_Export 'Main)
  '(Pages$DataGrid (name "patientGrid")
     (dataSource (Pages$GridXPathSource (entityRef (DirectEntityRef (entity Zorg.Patient)))))
     (controlBar (Pages$GridControlBar (items (Pages$DataGridExportToExcelButton (name "exportExcel")))))))
(allow! 'Zorg.Patient_Export 'Zorg.Beheerder)
;; NEN020 again: Data grid 2 over Patient, exported to Excel by a nanoflow that calls DataWidgets.Export_To_Excel.
(create-page! 'Zorg '(page Patient_Grid2 (layout Atlas_Core.Atlas_Default) (title "Grid 2")
  (placeholder Main (dynamic-text g2Title "Grid"))))
(define g2 (add-pluggable-widget! (placeholder 'Zorg.Patient_Grid2 'Main) data-grid-id 'patientGrid2))
(set-widget-value! g2 "datasource" (database-source 'Zorg.Patient))
(add-grid-column! g2 'Zorg.Patient.Naam)
;; NEN045 (v0.3.9): virtual scrolling without the number of rows (the list views above keep the default page size 10).
(set-widget-value! g2 "pagination" "virtualScrolling")
(create-microflow! 'Zorg
  '(nanoflow ACT_Patient_ExportExcel
     (1 javascript-action DataWidgets.Export_To_Excel (datagridName "'patientGrid2'") (fileName "'patienten'")
        (sheetName "'Patienten'") (includeColumnHeaders "true") (chunkSize "500") (result Ok))
     (2 end)))
(add-widget! (placeholder 'Zorg.Patient_Grid2 'Main) (action-button 'exportBtn "Export" (nanoflow-action 'Zorg.ACT_Patient_ExportExcel)))
(allow! 'Zorg.Patient_Grid2 'Zorg.Beheerder)
(allow! 'Zorg.ACT_Patient_ExportExcel 'Zorg.Beheerder)
;; NEN026: the log module (marked as a Marketplace module) lets a user role create and change log records.
(create-module! 'NEN7513InzageLog)
(add-domain! '(domain NEN7513InzageLog
  (entities (InzageRegel (attributes (Wie String 200) (Wanneer DateTime) (Wat String 500)))
            (InzageEvent (attributes (Tijdstip DateTime) (Identificator String 9) (IdentificatorWeergave String 20))))))
(add-module-role! 'NEN7513InzageLog.Gebruiker "Leest en schrijft de log.")
(grant! 'NEN7513InzageLog.InzageRegel 'NEN7513InzageLog.Gebruiker 'read-write 'create-anywhere)
(grant! 'NEN7513InzageLog.InzageEvent 'NEN7513InzageLog.Gebruiker 'read-only)
(add-user-role! 'Logbeheer '(System.User NEN7513InzageLog.Gebruiker))
;; NEN034: an own log overview outside the module that lists the full patient identifier of every logged view.
(create-page! 'Zorg
  '(page Inzage_Overzicht (layout Atlas_Core.Atlas_Default) (title "Inzagelog")
     (placeholder Main
       (list-view eventList (database-source NEN7513InzageLog.InzageEvent)
         (dynamic-text eventBsn "{1}" NEN7513InzageLog.InzageEvent.Identificator)))))
(allow! 'Zorg.Inzage_Overzicht 'Zorg.Beheerder)
;; NEN034 (b) (v0.3.6): an own review overview that decrypts each viewed patient into a row and shows the full BSN
;; next to the user who viewed it (proof pilot 10).
(add-domain! '(domain Zorg (entities (InzageRegel (attributes (Gebruiker String 200) (PatientBSN String 20))))))
(create-page! 'Zorg
  '(page Inzage_Review (layout Atlas_Core.Atlas_Default) (title "Inzage per patient")
     (placeholder Main
       (list-view regelList (database-source Zorg.InzageRegel)
         (dynamic-text regelTekst "{1} zag BSN {2}" Zorg.InzageRegel.Gebruiker Zorg.InzageRegel.PatientBSN)))))
(allow! 'Zorg.Inzage_Review 'Zorg.Beheerder)
;; NEN035 (d) (v0.3.6): an export file entity every Beheerder can read, contents included, without an owner XPath.
(add-domain! '(domain Zorg (entities (ExportBestand (attributes) (generalization System.FileDocument)))))
(grant! 'Zorg.ExportBestand 'Zorg.Beheerder 'read-only)
(create-microflow! 'Zorg
  '(microflow ACT_Export_Download
     (1 create E Zorg.ExportBestand (commit))
     (2 action (DownloadFileAction (fileDocumentVariableName "E")))
     (3 end)))
;; NEN021: a TestData module whose module role a user role holds.
(create-module! 'TestData)
(add-module-role! 'TestData.Seeder "Maakt testpatienten.")
(add-user-role! 'Tester '(System.User TestData.Seeder))
;; NEN022: a consumed REST service over http:// with a literal password.
;; The CLI refuses a literal credential, so the password is swapped for a literal after the create.
(create-constant! 'Zorg 'LabGebruiker 'String "")
(create-constant! 'Zorg 'LabWachtwoord 'String "")
(create-consumed-rest-service! 'Zorg
  '(consumed-rest-service CRS_Lab
     (base-url "http://lab.example.org/api")
     (authentication basic Zorg.LabGebruiker Zorg.LabWachtwoord)
     (operation GetUitslag (method get) (path "/uitslag/{nummer}") (parameters (nummer Integer)))))
(transform! 'Zorg.CRS_Lab
  (lambda (root)
    (with root 'authenticationScheme
      (with (property root 'authenticationScheme) 'password '(Rest$StringValue (value "geheim123"))))))
;; NEN024: Gast shares the clinical module role Zorg.Zorgverlener (above).
;; NEN037 (privilege escalation through account management): Zorgverlener, a clinical role, may manage all roles (b, d;
;; NEN024(a) stays silent because the app has a clinical role); Beheerder may grant the clinical role Zorgverlener with
;; no audited [ROLE-GRANT] flow (c); Accountbeheer holds Administration.Administrator (a); the [ROLE-AUDIT] entity
;; RolLog is writable by Beheerder (e).
(add-user-role! 'Accountbeheer '(System.User Administration.Administrator))
(transform! (car (documents 'ProjectSecurity))
  (lambda (root)
    (with root 'userRoles
      (map (lambda (ur) (cond ((equal? (property ur 'name) "Zorgverlener") (with ur 'manageAllRoles #t))
                              ((equal? (property ur 'name) "Beheerder") (with ur 'manageableRoles '(Zorgverlener)))
                              (else ur)))
           (part root 'userRoles)))))
(add-domain! '(domain Zorg (entities (RolLog (attributes (Wanneer DateTime) (Account String 200) (NieuweRollen String 500))))))
(set-documentation! 'Zorg.RolLog "Audit van rolwijzigingen. [ROLE-AUDIT]")
(grant! 'Zorg.RolLog 'Zorg.Beheerder 'read-write 'create-anywhere)
;; NEN012 + NEN027: a microflow marked [BREAK-THE-GLASS] that takes a reason but logs nothing: the marker alone must not
;; silence NEN012 ("break-the-glass marker without logging/reason"); NEN027 lists it for review.
(create-microflow! 'Zorg
  '(microflow ACT_Noodtoegang_ZonderLog
     (parameter Reden String)
     (1 retrieve Patienten (from Zorg.Patient))
     (2 end)))
(set-documentation! 'Zorg.ACT_Noodtoegang_ZonderLog "Noodtoegang zonder behandelrelatie. [BREAK-THE-GLASS]")
(allow! 'Zorg.ACT_Noodtoegang_ZonderLog 'Zorg.Zorgverlener)
;; NEN012: an accepted break-the-glass flow (reason + logging) whose helper is itself callable by a user role: the
;; marker does not cover a callable helper, so NEN012 reports SUB_Noodtoegang_Open on its own.
(create-microflow! 'Zorg
  '(microflow SUB_Noodtoegang_LogInzage
     (parameter Patienten (list Zorg.Patient))
     (1 end)))
(create-microflow! 'Zorg
  '(microflow SUB_Noodtoegang_Open
     (returns (list Zorg.Patient))
     (1 retrieve Patienten (from Zorg.Patient))
     (2 end "$Patienten")))
(allow! 'Zorg.SUB_Noodtoegang_Open 'Zorg.Zorgverlener)
(create-microflow! 'Zorg
  '(microflow ACT_Noodtoegang_MetHelper
     (parameter Reden String)
     (1 call Zorg.SUB_Noodtoegang_Open (result Patienten))
     (2 call Zorg.SUB_Noodtoegang_LogInzage (Patienten "$Patienten"))
     (3 end)))
(set-documentation! 'Zorg.ACT_Noodtoegang_MetHelper "Noodtoegang met helper. [BREAK-THE-GLASS]")
(allow! 'Zorg.ACT_Noodtoegang_MetHelper 'Zorg.Zorgverlener)
;; NEN033: dossier content readable under a correct treatment-relation-style XPath ([%CurrentUser%], so NEN002/NEN015
;; stay silent): the client still reads it by id without an inzage event. And an entity marked [PATIENT-IDENTITY] that
;; holds content (Diagnose). Both are left out of checks/dossier-entities.txt, so NEN013 (b) fires on them as well.
(add-domain! '(domain Zorg
  (entities (Uitslag (attributes (Waarde String 50)))
            (PatientKaart (attributes (Naam String 200) (Diagnose String 500))))))
(set-documentation! 'Zorg.Uitslag "Labuitslag. [NEN7513]")
(set-documentation! 'Zorg.PatientKaart "Identiteit plus diagnose. [NEN7513] [PATIENT-IDENTITY]")
(grant! 'Zorg.Uitslag 'Zorg.Zorgverlener 'read-only '(xpath "[System.owner = '[%CurrentUser%]']"))
(grant! 'Zorg.PatientKaart 'Zorg.Zorgverlener 'read-only '(xpath "[System.owner = '[%CurrentUser%]']"))
;; NEN012: a [DOSSIER-VIEW] marker on a flow that does not apply entity access, logs nothing and returns a persistent
;; entity: the marker alone must not cover its sub-microflow ("dossier-view marker, but ...").
(create-microflow! 'Zorg
  '(microflow SUB_Uitslag_Alle
     (returns (list Zorg.Uitslag))
     (1 retrieve Alle (from Zorg.Uitslag))
     (2 end "$Alle")))
(create-microflow! 'Zorg
  '(microflow DS_Uitslag_ZonderLog
     (returns (list Zorg.Uitslag))
     (1 call Zorg.SUB_Uitslag_Alle (result Alle))
     (2 end "$Alle")))
(set-documentation! 'Zorg.DS_Uitslag_ZonderLog "Uitslagen. [DOSSIER-VIEW]")
(transform! 'Zorg.DS_Uitslag_ZonderLog (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.DS_Uitslag_ZonderLog 'Zorg.Zorgverlener)
;; NEN032: the admin account keeps the default name MxAdmin and password "1" from the blank app, and no after-startup
;; microflow handles it (the defects app has no after-startup microflow).
;; NEN031: SHA256 password hashing and the strict page URL check off.
(set-setting! 'hashAlgorithm 'SHA256)
(transform! (car (documents 'ProjectSecurity)) (lambda (root) (with root 'strictPageUrlCheck #f)))
;; NEN036 (field encryption). Plain: Patient.BSN, Patient.Geboortedatum (dob) and Afspraak.Reden (dossier free text)
;; above. Client: an [ENCRYPTED] BSN without the blind index BurgerservicenummerHash and shorter than 200 (warning), an
;; [ENCRYPTED] DateTime (not a String), an XPath on the encrypted attribute, a callable flow that decrypts without
;; logging, the Marketplace key constant Encryption.EncryptionKey with a default, and the plain BSN passed to the log.
(add-domain! '(domain Zorg (entities (Client (attributes (Burgerservicenummer String 100) (Geboortedatum DateTime))))))
(set-documentation! 'Zorg.Client.Burgerservicenummer "Versleuteld. [ENCRYPTED]")
(set-documentation! 'Zorg.Client.Geboortedatum "Versleuteld. [ENCRYPTED]")
(grant! 'Zorg.Client 'Zorg.Beheerder 'read-only)
(create-module! 'Encryption)
(create-constant! 'Encryption 'EncryptionKey 'String "test-only-not-a-real-key-0000000")
(create-microflow! 'Encryption '(microflow Decrypt (parameter Encrypted String) (returns String) (1 end "$Encrypted")))
(create-microflow! 'Zorg
  '(microflow ACT_Client_Zoek
     (parameter b String)
     (returns String)
     (1 retrieve C (from Zorg.Client) (where "[Burgerservicenummer = $b]") (first))
     (2 call Encryption.Decrypt (Encrypted "$C/Burgerservicenummer") (result Bsn))
     (3 end "$Bsn")))
(transform! 'Zorg.ACT_Client_Zoek (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.ACT_Client_Zoek 'Zorg.Beheerder)
(create-microflow! 'NEN7513InzageLog
  '(microflow Log_Inzage (parameter IdentificatorType String) (parameter Identificator String) (1 end)))
(create-microflow! 'NEN7513InzageLog '(microflow Log_Opdracht (parameter Omschrijving String) (1 end)))
(create-microflow! 'NEN7513InzageLog '(microflow Log_Uitkomst (parameter Uitkomst String) (1 end)))
(create-microflow! 'Zorg
  '(microflow SUB_Patient_LogBsn
     (parameter Patient Zorg.Patient)
     (1 call NEN7513InzageLog.Log_Inzage (IdentificatorType "'BSN'") (Identificator "$Patient/BSN"))
     (2 end)))
;; NEN038: the local-login gate defaults to true, and no SSO configuration (no OIDC/SAML module, no SSO_* constant).
(create-constant! 'Zorg 'LokaalInloggenToegestaan 'Boolean "true")
;; NEN039: a [LOG-CHAIN] entity without Volgnummer, VorigeHash or the association to InzageEvent, writable by Beheerder,
;; with no sealing flow and no [LOG-CHAIN-VERIFY] flow.
(add-domain! '(domain Zorg (entities (LogKeten (attributes (Hash String 64))))))
(set-documentation! 'Zorg.LogKeten "Hashketen. [LOG-CHAIN]")
(grant! 'Zorg.LogKeten 'Zorg.Beheerder 'read-write 'create-anywhere)
;; NEN036 [ENCRYPTED-IN] (v0.3.5): a contract-typed date of birth whose companion is not [ENCRYPTED] and that no
;; before-commit clears.
(add-attributes! 'Zorg.Afspraak '((Geboortedatum DateTime) (GeboortedatumTekst String 200)))
(set-documentation! 'Zorg.Afspraak.Geboortedatum "Contractveld. [ENCRYPTED-IN: GeboortedatumTekst]")
;; NEN036 (h) and (g) Zoekvraag (v0.3.5): a log search on Identificator with the typed BSN (no HMAC) that also logs the
;; BSN as search terms, and the module's Dossier_Overview open to a user role while the BSN is encrypted (Client).
(create-microflow! 'NEN7513InzageLog
  '(microflow Log_Zoekactie (parameter Zoekvraag String) (1 end)))
(create-microflow! 'Zorg
  '(microflow SUB_Log_ZoekPatient
     (parameter Bsn String)
     (1 retrieve Events (from NEN7513InzageLog.InzageEvent) (where "[Identificator = $Bsn]"))
     (2 call NEN7513InzageLog.Log_Zoekactie (Zoekvraag "$Bsn"))
     (3 end)))
;; NEN036 (g) literal (v0.3.5 review M03): a hard-coded BSN in a literal still fails; a constant label does not.
(create-microflow! 'Zorg
  '(microflow SUB_Log_BsnLiteral
     (1 call NEN7513InzageLog.Log_Zoekactie (Zoekvraag "'Zoeken op 123456782'"))
     (2 end)))
(create-page! 'NEN7513InzageLog
  '(page Dossier_Overview (layout Atlas_Core.Atlas_Default) (title "Wie zag dit dossier")
     (placeholder Main (dynamic-text dossierTitel "Dossier"))))
(allow! 'NEN7513InzageLog.Dossier_Overview 'NEN7513InzageLog.Gebruiker)
;; NEN039 retention (v0.3.5): an unmarked clean-up that deletes events and leaves their seals, no checkpoint entity, and
;; the module's own clean-up switched on in the model.
(create-microflow! 'Zorg
  '(microflow SUB_Log_Opschonen
     (1 retrieve Events (from NEN7513InzageLog.InzageEvent) (where "[Tijdstip < '[%BeginOfCurrentDay%]']"))
     (2 delete Events)
     (3 end)))
(create-constant! 'NEN7513InzageLog 'OpschonenAan 'Boolean "true")
;; NEN037 (f) (v0.3.5): the relink flow is [ROLE-GRANT], but Beheerder may write the association through entity access.
(add-domain! '(domain Zorg (entities (Medewerker (attributes (Weergavenaam String 200))))
  (associations (Medewerker_Account Zorg.Medewerker System.User))))
(grant! 'Zorg.Medewerker 'Zorg.Beheerder 'read-only '(members (Zorg.Medewerker_Account read-write)))
(create-microflow! 'Zorg
  '(microflow ACT_Medewerker_Koppelen
     (parameter Medewerker Zorg.Medewerker) (parameter Account System.User)
     (1 change Medewerker (set Zorg.Medewerker_Account "$Account") (commit))
     (2 create W Zorg.RolLog (set Zorg.RolLog.Wanneer "[%CurrentDateTime%]") (commit))
     (3 end)))
(set-documentation! 'Zorg.ACT_Medewerker_Koppelen "Koppelt een medewerker aan een account. [ROLE-GRANT]")
;; NEN024 (c) (v0.3.5): the non-clinical Beheerder reads every treatment relation (no XPath), free text included.
(add-domain! '(domain Zorg (entities (Behandelrelatie (attributes (Toelichting String 500))))
  (associations (Behandelrelatie_PatientKaart Zorg.Behandelrelatie Zorg.PatientKaart))))
(grant! 'Zorg.Behandelrelatie 'Zorg.Beheerder 'read-only)
(set-properties! (named 'NEN7513InzageLog (modules)) '((fromAppStore #t) (appStoreVersion "1.0.0")))
(set-properties! (named 'Encryption (modules)) '((fromAppStore #t) (appStoreVersion "11.1.3")))
;; NEN041 + NEN022 (v0.3.8, feedback balie-app): patient data live from the EPD into a non-persistent [NEN7513]
;; entity, over plain http, without an inzage log; and a logged call at a literal https address (NEN022 warning).
(add-domain! '(domain Zorg (entities (AfspraakWeergave (persistable #f) (attributes (Naam String 200) (Patientnummer String 20))))))
(set-documentation! 'Zorg.AfspraakWeergave "Afspraak van vandaag uit het EPD (niet opgeslagen). [NEN7513]")
(create-microflow! 'Zorg
 '(microflow DS_Agenda (returns (list Zorg.AfspraakWeergave))
    (1 call-rest get "http://epd.example.nl/fhir/Appointment" (result Antwoord String))
    (2 create-list Lijst Zorg.AfspraakWeergave)
    (3 end "$Lijst")))
(transform! 'Zorg.DS_Agenda (lambda (r) (with r 'allowedModuleRoles '(Zorg.Zorgverlener))))
(create-microflow! 'Zorg
 '(microflow DS_AgendaLetterlijk (returns (list Zorg.AfspraakWeergave))
    (1 call-rest get "https://epd.example.nl/fhir/Appointment" (result Antwoord String))
    (2 create-list Lijst Zorg.AfspraakWeergave)
    (3 call NEN7513InzageLog.Log_Inzage (IdentificatorType "'Agenda'") (Identificator "'vandaag'"))
    (4 end "$Lijst")))
(transform! 'Zorg.DS_AgendaLetterlijk (lambda (r) (with r 'allowedModuleRoles '(Zorg.Zorgverlener))))
;; NEN043 (v0.3.9, feedback balie-app): changes in the EPD without the opdracht logged before the call (POST; a consumed
;; REST operation with PUT) or without the outcome after it (DELETE).
(create-microflow! 'Zorg
 '(microflow ACT_Afspraak_Boek (parameter Afspraak Zorg.Afspraak)
    (1 call-rest post "https://epd.example.nl/fhir/Appointment" (result Antwoord String))
    (2 call NEN7513InzageLog.Log_Uitkomst (Uitkomst "'Uitgevoerd'"))
    (3 end)))
(create-microflow! 'Zorg
 '(microflow ACT_Afspraak_Annuleer (parameter Afspraak Zorg.Afspraak)
    (1 call NEN7513InzageLog.Log_Opdracht (Omschrijving "'afspraak annuleren'"))
    (2 call-rest delete "https://epd.example.nl/fhir/Appointment" (result Antwoord String))
    (3 end)))
(create-consumed-rest-service! 'Zorg
  '(consumed-rest-service CRS_Epd (base-url "https://epd.example.nl")
     (operation WijzigAfspraak (method put) (path "/afspraak"))))
(create-microflow! 'Zorg
 '(microflow ACT_Afspraak_Wijzig (parameter Afspraak Zorg.Afspraak)
    (1 send-rest Zorg.CRS_Epd.WijzigAfspraak)
    (2 end)))
;; NEN043 path variant: Log_Opdracht on one branch only; the other branch reaches the POST without it.
(create-microflow! 'Zorg
 '(microflow ACT_Afspraak_Verzet (parameter Afspraak Zorg.Afspraak)
    (1 decision "$Afspraak/Reden != empty" (true 2) (false 3))
    (2 call NEN7513InzageLog.Log_Opdracht (Omschrijving "'afspraak verzetten'") (goto 4))
    (3 change Afspraak (set Reden "'verzet'"))
    (4 merge)
    (5 call-rest post "https://epd.example.nl/fhir/Appointment" (result Antwoord String))
    (6 call NEN7513InzageLog.Log_Uitkomst (Uitkomst "'Uitgevoerd'"))
    (7 end)))
;; NEN044 (v0.3.9, feedback balie-app): popups on a new, uncommitted object with the default close action, opened by a
;; microflow and by a Create object button.
(create-page! 'Zorg '(page Afspraak_Nieuw_Popup (layout Atlas_Core.PopupLayout) (title "Nieuwe afspraak")
  (parameter Afspraak Zorg.Afspraak) (placeholder Main (dynamic-text nieuwTekst "Nieuwe afspraak"))))
(create-microflow! 'Zorg
 '(microflow ACT_Afspraak_Nieuw
    (1 create A Zorg.Afspraak)
    (2 show-page Zorg.Afspraak_Nieuw_Popup (Afspraak "$A"))
    (3 end)))
(create-page! 'Zorg '(page Afspraak_Knop_Popup (layout Atlas_Core.PopupLayout) (title "Afspraak")
  (parameter Afspraak Zorg.Afspraak) (placeholder Main (dynamic-text knopTekst "Afspraak"))))
(create-page! 'Zorg '(page Afspraak_Start (layout Atlas_Core.Atlas_Default) (title "Afspraken")
  (placeholder Main (dynamic-text startTekst "Afspraken"))))
(add-widget! (placeholder 'Zorg.Afspraak_Start 'Main) (action-button 'nieuwKnop "Nieuw" (create-object-action 'Zorg.Afspraak 'Zorg.Afspraak_Knop_Popup)))
(save!)
