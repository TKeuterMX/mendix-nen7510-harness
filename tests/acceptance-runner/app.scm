(import (scheme base) (mendix))
;; Small patient app for the acceptance-runner test (tests/acceptance-runner/run.sh). It carries the harness patterns
;; the example specs in template/tests/acceptance/ check: access on the treatment relationship (Patient_Behandelaar),
;; an inzage log written when a list or a patient is opened, break-the-glass that needs a reason, and a privacy-officer
;; page that reads the log. Synthetic, minimal, not a reference design.
(create-module! 'Zorg)
(add-domain! '(domain Zorg
  (entities (Patient (attributes (Naam String 200) (BSN String 9)))
            (InzageLog (attributes (Wanneer DateTime) (Gebruiker String 200) (Actie String 200) (PatientNaam String 200)))
            (Noodtoegang (attributes (BSN String 9) (Reden String 500)) (persistable #f)))
  (associations (Patient_Behandelaar Zorg.Patient System.User))))
(set-documentation! 'Zorg.Patient "Patientdossier. [NEN7513]")
(set-documentation! 'Zorg.InzageLog "Log: wie bekeek welke dossiers.")
(add-module-role! 'Zorg.Zorgverlener "Behandelt patienten.")
(add-module-role! 'Zorg.PrivacyOfficer "Controleert de inzagelog.")
(add-user-role! 'Zorgverlener '(System.User Administration.User Zorg.Zorgverlener))
(add-user-role! 'PrivacyOfficer '(System.User Administration.User Zorg.PrivacyOfficer))
(grant! 'Zorg.Patient 'Zorg.Zorgverlener 'read-only '(xpath "[Zorg.Patient_Behandelaar = '[%CurrentUser%]']"))
(grant! 'Zorg.InzageLog 'Zorg.PrivacyOfficer 'read-only)
(grant! 'Zorg.Noodtoegang 'Zorg.Zorgverlener 'read-write 'create-anywhere)

;; Logging (sub-microflows without entity access, not callable by a role).
(create-microflow! 'Zorg
  '(microflow SUB_Inzage_Log
     (parameter Actie String)
     (parameter PatientNaam String)
     (1 create Log Zorg.InzageLog (set Zorg.InzageLog.Wanneer "[%CurrentDateTime%]")
        (set Zorg.InzageLog.Gebruiker "$currentUser/Name") (set Zorg.InzageLog.Actie "$Actie")
        (set Zorg.InzageLog.PatientNaam "$PatientNaam") (commit))
     (2 end)))
(create-microflow! 'Zorg
  '(microflow DS_Patient_List
     (returns (list Zorg.Patient))
     (1 retrieve Patienten (from Zorg.Patient))
     (2 call Zorg.SUB_Inzage_Log (Actie "'Lijst (' + toString(length($Patienten)) + ')'") (PatientNaam "''"))
     (3 end "$Patienten")))
(transform! 'Zorg.DS_Patient_List (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.DS_Patient_List 'Zorg.Zorgverlener)
(create-microflow! 'Zorg
  '(microflow DS_Patient_Open
     (parameter Patient Zorg.Patient)
     (returns Zorg.Patient)
     (1 call Zorg.SUB_Inzage_Log (Actie "'Geopend'") (PatientNaam "$Patient/Naam"))
     (2 end "$Patient")))
(transform! 'Zorg.DS_Patient_Open (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.DS_Patient_Open 'Zorg.Zorgverlener)

(create-page! 'Zorg
  '(page Patient_Detail (layout Atlas_Core.Atlas_Default) (parameter Patient Zorg.Patient) (title "Patient")
     (placeholder Main
       (data-view patientDetail (microflow-source Zorg.DS_Patient_Open (Patient (page-parameter Patient)))
         (dynamic-text detailNaam "{1}" Zorg.Patient.Naam)
         (dynamic-text detailBsn "{1}" Zorg.Patient.BSN)))))
(set-properties! 'Zorg.Patient_Detail '((url "patient/{Patient/Id}")))
(allow! 'Zorg.Patient_Detail 'Zorg.Zorgverlener)
(create-page! 'Zorg
  `(page Patient_Overview (layout Atlas_Core.Atlas_Default) (title "Patienten")
     (placeholder Main
       (list-view patientList (microflow-source Zorg.DS_Patient_List)
         (dynamic-text patientNaam "{1}" Zorg.Patient.Naam)
         ,(action-button 'openPatient "Openen" (show-page-action 'Zorg.Patient_Detail '(Patient (list-row patientList))))))))
(set-properties! 'Zorg.Patient_Overview '((url "patienten")))
(allow! 'Zorg.Patient_Overview 'Zorg.Zorgverlener)

;; Break-the-glass: refused without a reason. (The runner app only logs a request with a reason; a real app grants
;; time-limited access, see the break-the-glass skill.)
(create-microflow! 'Zorg
  '(microflow SUB_Noodtoegang_Log
     (parameter Noodtoegang Zorg.Noodtoegang)
     (1 call Zorg.SUB_Inzage_Log (Actie "'Noodtoegang: ' + $Noodtoegang/Reden") (PatientNaam "$Noodtoegang/BSN"))
     (2 end)))
(create-microflow! 'Zorg
  '(microflow ACT_Noodtoegang_Start
     (parameter Noodtoegang Zorg.Noodtoegang)
     (1 decision "$Noodtoegang/Reden != empty and trim($Noodtoegang/Reden) != ''" (true 2) (false 4) (caption "Reden?"))
     (2 call Zorg.SUB_Noodtoegang_Log (Noodtoegang "$Noodtoegang"))
     (3 show-message information "Noodtoegang geregistreerd.")
     (5 end)
     (4 feedback Noodtoegang Zorg.Noodtoegang.Reden "Geef een reden op voor noodtoegang.")
     (6 end)))
(allow! 'Zorg.ACT_Noodtoegang_Start 'Zorg.Zorgverlener)
(create-page! 'Zorg
  '(page Noodtoegang_Form (layout Atlas_Core.Atlas_Default) (parameter Noodtoegang Zorg.Noodtoegang) (title "Noodtoegang")
     (placeholder Main
       (data-view noodView (parameter-source Noodtoegang Zorg.Noodtoegang)
         (text-box noodBsn Zorg.Noodtoegang.BSN)
         (text-box noodReden Zorg.Noodtoegang.Reden)))))
(add-widget! (widget 'Zorg.Noodtoegang_Form 'noodView)
  (action-button 'noodStart "Toegang aanvragen" (microflow-action 'Zorg.ACT_Noodtoegang_Start '(Noodtoegang (page-parameter Noodtoegang))) 'primary) 'footer)
(allow! 'Zorg.Noodtoegang_Form 'Zorg.Zorgverlener)
(create-microflow! 'Zorg
  '(microflow ACT_Noodtoegang_New
     (1 create Nood Zorg.Noodtoegang)
     (2 show-page Zorg.Noodtoegang_Form (Noodtoegang "$Nood"))
     (3 end)))
(allow! 'Zorg.ACT_Noodtoegang_New 'Zorg.Zorgverlener)

(create-page! 'Zorg
  '(page InzageLog_Overview (layout Atlas_Core.Atlas_Default) (title "Inzagelog")
     (placeholder Main
       (list-view logList (database-source Zorg.InzageLog)
         (dynamic-text logRegel "{1} | {2} | {3}" Zorg.InzageLog.Gebruiker Zorg.InzageLog.Actie Zorg.InzageLog.PatientNaam)))))
(set-properties! 'Zorg.InzageLog_Overview '((url "inzagelog")))
(allow! 'Zorg.InzageLog_Overview 'Zorg.PrivacyOfficer)

(add-menu-item! 'Responsive "Patienten" 'Zorg.Patient_Overview)
(add-menu-item! 'Responsive "Noodtoegang" 'Zorg.ACT_Noodtoegang_New)
(add-menu-item! 'Responsive "Inzagelog" 'Zorg.InzageLog_Overview)
(add-menu-item! 'Responsive "Afmelden" 'sign-out)
(set-home-page! 'Responsive 'Zorg.Patient_Overview 'Zorgverlener)
(set-home-page! 'Responsive 'Zorg.InzageLog_Overview 'PrivacyOfficer)
(set-security-level! 'production)
(set-demo-users! #f)
(transform! (car (documents 'ProjectSecurity)) (lambda (root) (with root 'strictMode #t)))
;; NEN032 / example-beheerder.spec.js: no MxAdmin account with the default password "1" (renamed; the runner sets the
;; test users' passwords through the admin API, so the built-in administrator is not needed).
(transform! (car (documents 'ProjectSecurity)) (lambda (root) (with root 'adminUserName "acc_beheer_uit")))
(save!)
