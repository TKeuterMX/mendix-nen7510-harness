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
;; NEN024: a user role that is not the administrator may manage all roles (and Gast shares Zorgverlener, above).
(transform! (car (documents 'ProjectSecurity))
  (lambda (root)
    (with root 'userRoles
      (map (lambda (ur) (if (equal? (property ur 'name) "Zorgverlener") (with ur 'manageAllRoles #t) ur))
           (part root 'userRoles)))))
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
(set-properties! (named 'NEN7513InzageLog (modules)) '((fromAppStore #t) (appStoreVersion "1.0.0")))
(save!)
