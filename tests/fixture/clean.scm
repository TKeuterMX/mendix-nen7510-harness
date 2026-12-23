(import (scheme base) (mendix))
;; Clean twin of defects.scm: the same app shape with every planted defect fixed. No NEN rule may fire on it.
(create-module! 'Zorg)
(add-domain! '(domain Zorg
  (entities (Patient (attributes (Naam String 200) (BSN String 9) (Geboortedatum DateTime)))
            (Afspraak (attributes (Tijdstip DateTime) (Reden String 200)))
            (Notitie (attributes (Tekst String 2000) (Diagnose String 500)))
            (InzageLog (attributes (Wanneer DateTime) (Gebruiker String 200) (Aantal Integer)))
            (ZoekFilter (attributes (Zoekterm String 200)) (persistable #f)))
  (associations (Afspraak_Patient Zorg.Afspraak Zorg.Patient)
                (Notitie_Patient Zorg.Notitie Zorg.Patient)
                (Patient_Behandelaar Zorg.Patient System.User))))
(set-documentation! 'Zorg.Patient "Patientdossier. [NEN7513]")
(set-documentation! 'Zorg.Afspraak "Afspraak van een patient. [NEN7513]")
(set-documentation! 'Zorg.Notitie "Medische notitie. [NEN7513]")
(set-documentation! 'Zorg.InzageLog "NEN 7513 log: wie bekeek welke dossiers.")
(add-module-role! 'Zorg.Zorgverlener "Behandelt patienten.")
(add-module-role! 'Zorg.Beheerder "Beheert de applicatie.")
(add-user-role! 'Zorgverlener '(System.User Zorg.Zorgverlener))
(add-user-role! 'Beheerder '(System.User Zorg.Beheerder))
;; Dossier reads only on the treatment relation.
(grant! 'Zorg.Patient 'Zorg.Zorgverlener 'read-only '(xpath "[Zorg.Patient_Behandelaar = '[%CurrentUser%]']"))
(grant! 'Zorg.Afspraak 'Zorg.Zorgverlener 'read-only
        '(xpath "[Zorg.Afspraak_Patient/Zorg.Patient/Zorg.Patient_Behandelaar = '[%CurrentUser%]']"))
(grant! 'Zorg.Notitie 'Zorg.Zorgverlener 'read-only
        '(xpath "[Zorg.Notitie_Patient/Zorg.Patient/Zorg.Patient_Behandelaar = '[%CurrentUser%]']"))
(grant! 'Zorg.InzageLog 'Zorg.Beheerder 'read-only)
(grant! 'Zorg.ZoekFilter 'Zorg.Zorgverlener 'read-write 'create-anywhere)
;; Logging sub-microflow (not callable by a role) and a data source that applies entity access and logs the inzage.
(create-microflow! 'Zorg
  '(microflow SUB_Patient_LogInzage
     (parameter Patienten (list Zorg.Patient))
     (1 create Log Zorg.InzageLog (set Zorg.InzageLog.Wanneer "[%CurrentDateTime%]") (set Zorg.InzageLog.Aantal "length($Patienten)") (commit))
     (2 end)))
(create-microflow! 'Zorg
  '(microflow DS_Patient_List
     (returns (list Zorg.Patient))
     (1 retrieve Patienten (from Zorg.Patient))
     (2 call Zorg.SUB_Patient_LogInzage (Patienten "$Patienten"))
     (3 end "$Patienten")))
(transform! 'Zorg.DS_Patient_List (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.DS_Patient_List 'Zorg.Zorgverlener)
(create-page! 'Zorg
  '(page Patient_Overview (layout Atlas_Core.Atlas_Default) (title "Patienten")
     (placeholder Main
       (list-view patientListMf (microflow-source Zorg.DS_Patient_List)
         (dynamic-text patientNaamMf "{1}" Zorg.Patient.Naam)))))
(allow! 'Zorg.Patient_Overview 'Zorg.Zorgverlener)
;; A database data source on an entity that is not dossier data is fine (NEN009 must stay silent).
(create-page! 'Zorg
  '(page InzageLog_Overview (layout Atlas_Core.Atlas_Default) (title "Inzagelog")
     (placeholder Main
       (list-view logList (database-source Zorg.InzageLog)
         (dynamic-text logAantal "{1}" Zorg.InzageLog.Aantal)))))
(allow! 'Zorg.InzageLog_Overview 'Zorg.Beheerder)
;; Break-the-glass done right: marked [BREAK-THE-GLASS], takes a reason (Toelichting) and logs the inzage. Its helper
;; SUB_Noodtoegang_Maak (no user role) reads Patient without entity access (it must find a patient without a treatment
;; relation): the marker covers it. NEN012 accepts it, NEN027 warns once. ACT_Noodtoegang_Knop (callable, unmarked)
;; reaches the helper only through the marked flow, so it is covered too.
(create-microflow! 'Zorg
  '(microflow SUB_Noodtoegang_Maak
     (returns (list Zorg.Patient))
     (1 retrieve Patienten (from Zorg.Patient))
     (2 end "$Patienten")))
(create-microflow! 'Zorg
  '(microflow ACT_Noodtoegang_Aanvragen
     (parameter Toelichting String)
     (1 call Zorg.SUB_Noodtoegang_Maak (result Patienten))
     (2 call Zorg.SUB_Patient_LogInzage (Patienten "$Patienten"))
     (3 end)))
(set-documentation! 'Zorg.ACT_Noodtoegang_Aanvragen "Noodtoegang zonder behandelrelatie. [BREAK-THE-GLASS]")
(allow! 'Zorg.ACT_Noodtoegang_Aanvragen 'Zorg.Zorgverlener)
(create-microflow! 'Zorg
  '(microflow ACT_Noodtoegang_Knop
     (parameter Reden String)
     (1 call Zorg.ACT_Noodtoegang_Aanvragen (Toelichting "$Reden"))
     (2 end)))
(transform! 'Zorg.ACT_Noodtoegang_Knop (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.ACT_Noodtoegang_Knop 'Zorg.Zorgverlener)
;; NEN032 silent: the after-startup microflow sets the MxAdmin password from a constant set per environment.
(create-constant! 'Zorg 'BeheerderWachtwoord 'String "")
(create-microflow! 'Zorg
  '(microflow ASu_Beheerder_Wachtwoord
     (returns Boolean)
     (1 retrieve Beheerder (from Administration.Account) (where "[Name = 'MxAdmin']") (first))
     (2 change Beheerder (set System.User.Password "@Zorg.BeheerderWachtwoord") (commit))
     (3 end "true")))
(set-setting! 'afterStartupMicroflow 'Zorg.ASu_Beheerder_Wachtwoord)
;; Published REST service with basic and session authentication (the default).
(create-microflow! 'Zorg
  '(microflow PRS_Ping
     (returns String)
     (1 end "'pong'")))
(allow! 'Zorg.PRS_Ping 'Zorg.Beheerder)
(create-published-rest-service! 'Zorg
  '(published-rest-service PRS_Zorg (location "rest/zorg/v1") (roles Zorg.Beheerder)
     (resource ping (operation get "" Zorg.PRS_Ping))))
;; Secret constant without a default: set per environment.
(create-constant! 'Zorg 'ApiKey 'String "")
;; The NEN 7513 log module (marked as from the Marketplace): users read it at most, so NEN026 stays silent.
(create-module! 'NEN7513InzageLog)
(add-domain! '(domain NEN7513InzageLog
  (entities (InzageRegel (attributes (Wie String 200) (Wanneer DateTime) (Wat String 500))))))
(add-module-role! 'NEN7513InzageLog.Lezer "Leest de log (privacy officer).")
(grant! 'NEN7513InzageLog.InzageRegel 'NEN7513InzageLog.Lezer 'read-only)
(add-user-role! 'PrivacyOfficer '(System.User NEN7513InzageLog.Lezer))
(set-properties! (named 'NEN7513InzageLog (modules)) '((fromAppStore #t) (appStoreVersion "1.0.0")))
;; Consumed REST service over https with credentials from constants (NEN022 silent).
(create-constant! 'Zorg 'LabGebruiker 'String "")
(create-constant! 'Zorg 'LabWachtwoord 'String "")
(create-consumed-rest-service! 'Zorg
  '(consumed-rest-service CRS_Lab
     (base-url "https://lab.example.org/api")
     (authentication basic Zorg.LabGebruiker Zorg.LabWachtwoord)
     (operation GetUitslag (method get) (path "/uitslag/{nummer}") (parameters (nummer Integer)))))
;; App security: production, strict mode, no demo users, no anonymous access.
(set-demo-users! #f)
(set-security-level! 'production)
(transform! (car (documents 'ProjectSecurity)) (lambda (root) (with root 'strictMode #t)))
(save!)
