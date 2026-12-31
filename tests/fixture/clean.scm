(import (scheme base) (mendix))
;; Clean twin of defects.scm: the same app shape with every planted defect fixed. No NEN rule may fire on it.
(create-module! 'Zorg)
(add-domain! '(domain Zorg
  (entities (Patient (attributes (Naam String 200) (BSN String 200) (BSNHash String 64) (Geboortedatum DateTime)
                                 (GeboortedatumVersleuteld String 200)))
            (Afspraak (attributes (Tijdstip DateTime) (Reden String 200)))
            (Notitie (attributes (Tekst String 2000) (Diagnose String 500)))
            (InzageLog (attributes (Wanneer DateTime) (Gebruiker String 200) (Aantal Integer)))
            (ZoekFilter (attributes (Zoekterm String 200)) (persistable #f))
            (NotitieWeergave (attributes (Tekst String 2000) (Diagnose String 500)) (persistable #f))
            (NoodtoegangAanvraag (attributes (BSN String 9) (Reden String 500)) (persistable #f)))
  (associations (Afspraak_Patient Zorg.Afspraak Zorg.Patient)
                (Notitie_Patient Zorg.Notitie Zorg.Patient)
                (Patient_Behandelaar Zorg.Patient System.User))))
(set-documentation! 'Zorg.Patient "Identiteit van de patient (naam, BSN, geboortedatum). [NEN7513] [PATIENT-IDENTITY]")
(set-documentation! 'Zorg.Afspraak "Afspraak van een patient. [NEN7513]")
(set-documentation! 'Zorg.Notitie "Medische notitie. [NEN7513]")
(set-documentation! 'Zorg.NotitieWeergave "Niet-persistente kopie van een notitie, gevuld door DS_Notitie_Patient (logt de inzage). [NEN7513]")
(set-documentation! 'Zorg.NoodtoegangAanvraag "Niet-persistent invoerformulier voor noodtoegang (BSN, reden). [NEN7513]")
(set-documentation! 'Zorg.InzageLog "NEN 7513 log: wie bekeek welke dossiers.")
;; NEN036 silent (field encryption, skill field-encryption): BSN, date of birth and dossier free text are encrypted
;; Strings marked [ENCRYPTED]; the BSN has an indexed blind index BSNHash for full-BSN search. Naam stays plain
;; (name_search=plain, the default). In a real app a before-commit encrypts with Encryption.Encrypt and computes BSNHash
;; with CommunityCommons.GenerateHMAC_SHA256 and the constant Zorg.BlindIndexKey; the fixture only needs the markers.
(set-documentation! 'Zorg.Patient.BSN "BSN, versleuteld (Encryption-module, AES). [ENCRYPTED]")
(set-documentation! 'Zorg.Patient.BSNHash "Blind index: HMAC-SHA256 van het genormaliseerde BSN (sleutel Zorg.BlindIndexKey).")
;; v0.3.5: the interface contract fixes Geboortedatum as DateTime. The before-commit encrypts it into the companion
;; GeboortedatumVersleuteld ([ENCRYPTED]) and clears it, so NEN036 accepts the typed attribute ([ENCRYPTED-IN: ...]).
(set-documentation! 'Zorg.Patient.Geboortedatum "Contractveld (DateTime); de before-commit versleutelt het naar GeboortedatumVersleuteld en maakt het leeg. [ENCRYPTED-IN: GeboortedatumVersleuteld]")
(set-documentation! 'Zorg.Patient.GeboortedatumVersleuteld "Geboortedatum als ISO-tekst (yyyy-MM-dd), versleuteld. [ENCRYPTED]")
(set-documentation! 'Zorg.Afspraak.Reden "Versleuteld. [ENCRYPTED]")
(set-documentation! 'Zorg.Notitie.Tekst "Versleuteld. [ENCRYPTED]")
(set-documentation! 'Zorg.Notitie.Diagnose "Versleuteld. [ENCRYPTED]")
(add-index! 'Zorg.Patient 'BSNHash)
(create-constant! 'Zorg 'BlindIndexKey 'String "")
;; Stand-ins for the Marketplace modules Encryption (key constant without a default) and NEN7513InzageLog (Log_Inzage).
(create-module! 'Encryption)
(create-constant! 'Encryption 'EncryptionKey 'String "")
(create-microflow! 'Encryption '(microflow Decrypt (parameter Encrypted String) (returns String) (1 end "$Encrypted")))
(create-microflow! 'Encryption '(microflow Encrypt (parameter Plain String) (returns String) (1 end "$Plain")))
(create-module! 'NEN7513InzageLog)
(create-microflow! 'NEN7513InzageLog
  '(microflow Log_Inzage (parameter IdentificatorType String) (parameter Identificator String) (1 end)))
(create-microflow! 'NEN7513InzageLog '(microflow Log_Opdracht (parameter Omschrijving String) (1 end)))
(create-microflow! 'NEN7513InzageLog '(microflow Log_Uitkomst (parameter Uitkomst String) (1 end)))
(create-microflow! 'Zorg
  '(microflow BCo_Patient_Versleutel
     (parameter Patient Zorg.Patient)
     (returns Boolean)
     (1 call Encryption.Encrypt (Plain "formatDateTime($Patient/Geboortedatum, 'yyyy-MM-dd')") (result Geb))
     (2 change Patient (set Zorg.Patient.GeboortedatumVersleuteld "$Geb") (set Zorg.Patient.Geboortedatum "empty"))
     (3 end "true")))
(add-event-handler! 'Zorg.Patient 'before 'commit 'Zorg.BCo_Patient_Versleutel)
(create-microflow! 'Zorg
  '(microflow SUB_BlindIndex (parameter Waarde String) (returns String) (1 end "$Waarde")))
(add-module-role! 'Zorg.Zorgverlener "Behandelt patienten.")
(add-module-role! 'Zorg.Beheerder "Beheert de applicatie.")
(add-user-role! 'Zorgverlener '(System.User Zorg.Zorgverlener))
(add-user-role! 'Beheerder '(System.User Zorg.Beheerder))
;; The identity entity is read only on the treatment relation. Dossier content (Afspraak, Notitie) gives user roles no
;; access rule at all (NEN001 skips them; a rule without rights is CE0004): a read rule, even with an XPath, lets the client
;; read it by id without an inzage event (NEN033). Pages show non-persistent copies from a [DOSSIER-VIEW] flow.
(grant! 'Zorg.Patient 'Zorg.Zorgverlener 'read-only '(xpath "[Zorg.Patient_Behandelaar = '[%CurrentUser%]']"))
(grant! 'Zorg.InzageLog 'Zorg.Beheerder 'read-only)
(grant! 'Zorg.ZoekFilter 'Zorg.Zorgverlener 'read-write 'create-anywhere)
;; Non-persistent dossier view: a read rule without XPath is fine (no database rows to retrieve); NEN002/NEN033 skip it.
(grant! 'Zorg.NotitieWeergave 'Zorg.Zorgverlener 'read-only)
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
       (list-view patientListMf (microflow-source Zorg.DS_Patient_List) (page-size 25)
         (dynamic-text patientNaamMf "{1}" Zorg.Patient.Naam)))))
(allow! 'Zorg.Patient_Overview 'Zorg.Zorgverlener)
;; Dossier view (NEN033 pattern): DS_Notitie_Patient re-reads the patient WITH entity access (treatment relation),
;; logs the inzage, and lets SUB_NotitieWeergave_Maak (no user role, no entity access) copy the notes into
;; non-persistent objects. Marked [DOSSIER-VIEW], so NEN012 accepts the sub-microflow.
(create-microflow! 'Zorg
  '(microflow SUB_Dossier_LogInzage
     (parameter Patient Zorg.Patient)
     (1 create Log Zorg.InzageLog (set Zorg.InzageLog.Wanneer "[%CurrentDateTime%]") (set Zorg.InzageLog.Aantal "1") (commit))
     (2 end)))
(create-microflow! 'Zorg
  '(microflow SUB_NotitieWeergave_Maak
     (parameter Patient Zorg.Patient)
     (returns (list Zorg.NotitieWeergave))
     (1 retrieve Notities (from Zorg.Notitie) (where "[Zorg.Notitie_Patient = $Patient]"))
     (2 create-list Lijst Zorg.NotitieWeergave)
     (3 loop N (in Notities)
        (l0 call Encryption.Decrypt (Encrypted "$N/Tekst") (result T))
        (l1 create W Zorg.NotitieWeergave (set Zorg.NotitieWeergave.Tekst "$T"))
        (l2 change-list Lijst add "$W"))
     (4 end "$Lijst")))
(create-microflow! 'Zorg
  '(microflow DS_Notitie_Patient
     (parameter Patient Zorg.Patient)
     (returns (list Zorg.NotitieWeergave))
     (1 retrieve P (from Zorg.Patient) (where "[id = $Patient]") (first))
     (2 decision "$P != empty" (true 3) (false 6))
     (3 call Zorg.SUB_Dossier_LogInzage (Patient "$P"))
     (4 call Zorg.SUB_NotitieWeergave_Maak (Patient "$P") (result L))
     (5 end "$L")
     (6 create-list Leeg Zorg.NotitieWeergave)
     (7 end "$Leeg")))
(set-documentation! 'Zorg.DS_Notitie_Patient "Toont notities als kopie; logt de inzage. [DOSSIER-VIEW]")
(transform! 'Zorg.DS_Notitie_Patient (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.DS_Notitie_Patient 'Zorg.Zorgverlener)
(create-page! 'Zorg
  '(page Patient_Dossier (layout Atlas_Core.Atlas_Default) (parameter Patient Zorg.Patient) (title "Dossier")
     (placeholder Main
       (list-view notitieList (microflow-source Zorg.DS_Notitie_Patient (Patient (page-parameter Patient))) (page-size 25)
         (dynamic-text notitieTekst "{1}" Zorg.NotitieWeergave.Tekst)))))
(allow! 'Zorg.Patient_Dossier 'Zorg.Zorgverlener)
;; A database data source on an entity that is not dossier data is fine (NEN009 must stay silent).
(create-page! 'Zorg
  '(page InzageLog_Overview (layout Atlas_Core.Atlas_Default) (title "Inzagelog")
     (placeholder Main
       (list-view logList (database-source Zorg.InzageLog) (page-size 25)
         (dynamic-text logAantal "{1}" Zorg.InzageLog.Aantal)))))
(allow! 'Zorg.InzageLog_Overview 'Zorg.Beheerder)
;; NEN010 silent: an empty input form. Its data source only creates a new non-persistent [NEN7513] object (the user
;; types a BSN and a reason); no dossier data is read, so there is no inzage to log.
(grant! 'Zorg.NoodtoegangAanvraag 'Zorg.Zorgverlener 'read-write 'create-anywhere)
(create-microflow! 'Zorg
  '(microflow DS_NoodtoegangAanvraag_Nieuw
     (returns Zorg.NoodtoegangAanvraag)
     (1 create A Zorg.NoodtoegangAanvraag)
     (2 end "$A")))
(allow! 'Zorg.DS_NoodtoegangAanvraag_Nieuw 'Zorg.Zorgverlener)
(create-page! 'Zorg
  '(page Noodtoegang_Aanvragen (layout Atlas_Core.Atlas_Default) (title "Noodtoegang")
     (placeholder Main
       (data-view aanvraagView (microflow-source Zorg.DS_NoodtoegangAanvraag_Nieuw)
         (text-box aanvraagBsn Zorg.NoodtoegangAanvraag.BSN)
         (text-box aanvraagReden Zorg.NoodtoegangAanvraag.Reden)))))
(allow! 'Zorg.Noodtoegang_Aanvragen 'Zorg.Zorgverlener)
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
;; NEN035 silent: one patient per call ({bsn}), the treatment relation explicit in the XPath, entity access on, logged.
(create-microflow! 'Zorg
  '(microflow PRS_Patient_Get
     (parameter bsn String)
     (returns String)
     (1 call Zorg.SUB_BlindIndex (Waarde "$bsn") (result Hash))
     (2 retrieve P (from Zorg.Patient) (where "[BSNHash = $Hash][Zorg.Patient_Behandelaar = '[%CurrentUser%]']") (first))
     (3 call Zorg.SUB_Dossier_LogInzage (Patient "$P"))
     (4 call NEN7513InzageLog.Log_Inzage (IdentificatorType "'BSN-HMAC'") (Identificator "$P/BSNHash"))
     (5 end "if $P = empty then '' else $P/Naam")))
(transform! 'Zorg.PRS_Patient_Get (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.PRS_Patient_Get 'Zorg.Zorgverlener)
(create-published-rest-service! 'Zorg
  '(published-rest-service PRS_Patient (location "rest/patient/v1") (roles Zorg.Zorgverlener)
     (resource patient (operation get "{bsn}" Zorg.PRS_Patient_Get))))
;; Secret constant without a default: set per environment.
(create-constant! 'Zorg 'ApiKey 'String "")
;; The NEN 7513 log module (marked as from the Marketplace): users read it at most, so NEN026 stays silent.
(add-domain! '(domain NEN7513InzageLog
  (entities (InzageRegel (attributes (Wie String 200) (Wanneer DateTime) (Wat String 500)))
            (InzageEvent (attributes (Tijdstip DateTime) (Identificator String 9) (IdentificatorWeergave String 20))))))
(add-module-role! 'NEN7513InzageLog.Lezer "Leest de log (privacy officer).")
(grant! 'NEN7513InzageLog.InzageRegel 'NEN7513InzageLog.Lezer 'read-only)
(grant! 'NEN7513InzageLog.InzageEvent 'NEN7513InzageLog.Lezer 'read-only)
(add-module-role! 'Zorg.Privacy "Leest de audit van rolwijzigingen (privacy officer).")
(add-user-role! 'PrivacyOfficer '(System.User NEN7513InzageLog.Lezer Zorg.Privacy))
;; NEN037 silent (skill user-lifecycle): the account manager has its own module role, never Administration.Administrator,
;; is not clinical itself, and may grant the clinical role Zorgverlener only because the [ROLE-GRANT] flow writes every
;; change to the append-only [ROLE-AUDIT] entity RolWijziging (no user role creates, changes or deletes it; the privacy
;; officer reads it).
(add-domain! '(domain Zorg (entities (RolWijziging (attributes (Wanneer DateTime) (DoorGebruiker String 200)
  (Account String 200) (OudeRollen String 500) (NieuweRollen String 500) (Reden String 500))))))
(set-documentation! 'Zorg.RolWijziging "Append-only audit van rol- en accountwijzigingen. [ROLE-AUDIT]")
(grant! 'Zorg.RolWijziging 'Zorg.Privacy 'read-only)
(add-module-role! 'Zorg.Accountbeheerder "Beheert accounts van zorgverleners via de geauditeerde flow.")
(add-user-role! 'Accountbeheerder '(System.User Zorg.Accountbeheerder))
(create-microflow! 'Zorg
  '(microflow ACT_Account_RolWijzigen
     (parameter Account String) (parameter NieuweRollen String) (parameter Reden String)
     (1 decision "$Account != $currentUser/Name" (true 2) (false 4) (caption "Not the own account? (NEN037 g)"))
     (2 create W Zorg.RolWijziging (set Zorg.RolWijziging.Wanneer "[%CurrentDateTime%]")
        (set Zorg.RolWijziging.DoorGebruiker "$currentUser/Name") (set Zorg.RolWijziging.Account "$Account")
        (set Zorg.RolWijziging.NieuweRollen "$NieuweRollen") (set Zorg.RolWijziging.Reden "$Reden") (commit))
     (3 end)
     (4 end)))
(set-documentation! 'Zorg.ACT_Account_RolWijzigen "Kent een rol toe en legt wie, wanneer, welk account, oude en nieuwe rollen en reden vast. [ROLE-GRANT]")
(allow! 'Zorg.ACT_Account_RolWijzigen 'Zorg.Accountbeheerder)
(transform! (car (documents 'ProjectSecurity))
  (lambda (root)
    (with root 'userRoles
      (map (lambda (ur) (if (equal? (property ur 'name) "Accountbeheerder") (with ur 'manageableRoles '(Zorgverlener)) ur))
           (part root 'userRoles)))))
;; NEN034 silent: an own log page shows the masked identifier and the time, never Identificator.
(create-page! 'Zorg
  '(page Inzage_Overzicht (layout Atlas_Core.Atlas_Default) (title "Inzagelog")
     (placeholder Main
       (list-view eventList (database-source NEN7513InzageLog.InzageEvent) (page-size 25)
         (dynamic-text eventBsn "{1}" NEN7513InzageLog.InzageEvent.IdentificatorWeergave)))))
(allow! 'Zorg.Inzage_Overzicht 'Zorg.Beheerder)
;; NEN038 silent (skill user-lifecycle, sso_by_agent=yes/prepare): SSO settings as constants without a value (set per
;; environment) and the local-login gate, default false (local and test set it to true; the after-startup flow
;; deactivates local accounts when it is false).
(create-constant! 'Zorg 'SSO_DiscoveryUrl 'String "")
(create-constant! 'Zorg 'SSO_ClientId 'String "")
(create-constant! 'Zorg 'SSO_ClientSecret 'String "")
(create-constant! 'Zorg 'LokaalInloggenToegestaan 'Boolean "false")
;; NEN039 silent (skill inzage-logging, tamper-evident log): append-only seal entity [LOG-CHAIN] linked to InzageEvent,
;; a sealing flow that calls the HMAC action and creates seals, and a [LOG-CHAIN-VERIFY] flow that recomputes them.
;; CommunityCommons is a stand-in for the Marketplace module (its Java action GenerateHMAC_SHA256).
(create-module! 'CommunityCommons)
(create-microflow! 'CommunityCommons
  '(microflow GenerateHMAC_SHA256 (parameter key String) (parameter valueToEncrypt String) (returns String) (1 end "$valueToEncrypt")))
(create-constant! 'Zorg 'LogChainKey 'String "")
(add-domain! '(domain Zorg (entities (LogZegel (attributes (Volgnummer Long) (VorigeHash String 64) (Hash String 64))))
  (associations (LogZegel_InzageEvent Zorg.LogZegel NEN7513InzageLog.InzageEvent))))
(set-documentation! 'Zorg.LogZegel "Zegel per inzage-event: hashketen over de NEN 7513-log. [LOG-CHAIN]")
(add-index! 'Zorg.LogZegel 'Volgnummer)
(grant! 'Zorg.LogZegel 'Zorg.Privacy 'read-only)
(create-microflow! 'Zorg
  '(microflow SUB_LogKeten_Verzegel
     (parameter Vorige String) (parameter Volgnummer Long) (parameter Canoniek String)
     (1 call CommunityCommons.GenerateHMAC_SHA256 (key "@Zorg.LogChainKey") (valueToEncrypt "toString($Volgnummer) + '|' + $Vorige + '|' + $Canoniek") (result H))
     (2 create Z Zorg.LogZegel (set Zorg.LogZegel.Volgnummer "$Volgnummer") (set Zorg.LogZegel.VorigeHash "$Vorige") (set Zorg.LogZegel.Hash "$H") (commit))
     (3 end)))
;; NEN039 (v0.4.0): a signed "laatste stand" [LOG-CHAIN-HEAD] that the verify flow reads, so cutting off the newest
;; events and seals is noticed.
(add-domain! '(domain Zorg (entities (LogKetenStand (attributes (Volgnummer Long) (Hash String 64) (Aantal Long) (Zegel String 64))))))
(set-documentation! 'Zorg.LogKetenStand "Ondertekende laatste stand van de hashketen. [LOG-CHAIN-HEAD]")
(grant! 'Zorg.LogKetenStand 'Zorg.Privacy 'read-only)
(create-microflow! 'Zorg
  '(microflow SUB_LogKeten_Controleer
     (parameter Canoniek String)
     (1 retrieve Start (from Zorg.LogKetenStart) (sort (Zorg.LogKetenStart.Volgnummer Descending)) (first))
     (2 retrieve Stand (from Zorg.LogKetenStand) (sort (Zorg.LogKetenStand.Volgnummer Descending)) (first))
     (3 call CommunityCommons.GenerateHMAC_SHA256 (key "@Zorg.LogChainKey") (valueToEncrypt "$Canoniek") (result H))
     (4 end)))
(set-documentation! 'Zorg.SUB_LogKeten_Controleer "Begint bij het laatste retentie-checkpoint, herberekent de hashketen en meldt de eerste breuk of het eerste gat. [LOG-CHAIN-VERIFY]")
;; NEN039 retention (v0.3.5): the [LOG-RETENTION] flow deletes seals with their events from the head (sorted on
;; Volgnummer) and writes an HMAC-sealed [LOG-CHAIN-CHECKPOINT]; the verify flow above starts at the latest checkpoint.
;; The module's own clean-up stays off (OpschonenAan false).
(add-domain! '(domain Zorg (entities (LogKetenStart (attributes (Volgnummer Long) (Hash String 64) (Zegel String 64) (Grensdatum DateTime))))))
(set-documentation! 'Zorg.LogKetenStart "Retentie-checkpoint: Volgnummer en Hash van de laatst verwijderde zegel. [LOG-CHAIN-CHECKPOINT]")
(grant! 'Zorg.LogKetenStart 'Zorg.Privacy 'read-only)
(create-microflow! 'Zorg
  '(microflow SUB_LogKeten_Opschonen
     (1 retrieve Zegels (from Zorg.LogZegel) (sort (Zorg.LogZegel.Volgnummer)))
     (2 retrieve Events (from NEN7513InzageLog.InzageEvent) (where "[Tijdstip < '[%BeginOfCurrentDay%]']"))
     (3 call CommunityCommons.GenerateHMAC_SHA256 (key "@Zorg.LogChainKey") (valueToEncrypt "'checkpoint'") (result Z))
     (4 create Start Zorg.LogKetenStart (set Zorg.LogKetenStart.Zegel "$Z") (commit))
     (5 delete Events)
     (6 delete Zegels)
     (7 end)))
(set-documentation! 'Zorg.SUB_LogKeten_Opschonen "Bewaartermijn: verwijdert events met hun zegels vanaf de kop en schrijft een checkpoint. [LOG-RETENTION]")
(create-constant! 'NEN7513InzageLog 'OpschonenAan 'Boolean "false")
;; NEN036 (h) silent (v0.3.5): the privacy officer's per-patient log search hashes the entered BSN like the save; the
;; module's own Dossier_Overview (it searches and logs the typed identifier) has no role.
(create-microflow! 'Zorg
  '(microflow ACT_Log_ZoekPerPatient
     (parameter Bsn String)
     (1 call CommunityCommons.GenerateHMAC_SHA256 (key "@Zorg.BlindIndexKey") (valueToEncrypt "$Bsn") (result Hash))
     (2 retrieve Events (from NEN7513InzageLog.InzageEvent) (where "[Identificator = $Hash]"))
     (3 call NEN7513InzageLog.Log_Inzage (IdentificatorType "'BSN-HMAC'") (Identificator "$Hash"))
     (4 end)))
(transform! 'Zorg.ACT_Log_ZoekPerPatient (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.ACT_Log_ZoekPerPatient 'Zorg.Privacy)
(create-page! 'NEN7513InzageLog
  '(page Dossier_Overview (layout Atlas_Core.Atlas_Default) (title "Wie zag dit dossier")
     (placeholder Main (dynamic-text dossierTitel "Dossier"))))
;; NEN036 (g) silent (v0.3.5 review M03): the constant label that skill break-the-glass prescribes is no BSN value.
(create-microflow! 'NEN7513InzageLog
  '(microflow Log_Zoekactie (parameter Zoekvraag String) (1 end)))
(create-microflow! 'Zorg
  '(microflow SUB_Log_ZoekLabel
     (1 call NEN7513InzageLog.Log_Zoekactie (Zoekvraag "'Noodtoegang: zoeken op BSN'"))
     (2 end)))
;; NEN037 (f) silent: the relink of a staff member to an account is a [ROLE-GRANT] flow that writes the audit; the
;; account manager reads the association, it cannot write it through entity access.
(add-domain! '(domain Zorg (entities (Medewerker (attributes (Weergavenaam String 200))))
  (associations (Medewerker_Account Zorg.Medewerker System.User))))
(grant! 'Zorg.Medewerker 'Zorg.Accountbeheerder 'read-only)
(create-microflow! 'Zorg
  '(microflow ACT_Medewerker_Koppelen
     (parameter Medewerker Zorg.Medewerker) (parameter Account System.User) (parameter Reden String)
     (1 decision "$Account != $currentUser" (true 2) (false 5) (caption "Not the own account? (NEN037 g)"))
     (2 change Medewerker (set Zorg.Medewerker_Account "$Account") (commit))
     (3 create W Zorg.RolWijziging (set Zorg.RolWijziging.Wanneer "[%CurrentDateTime%]") (set Zorg.RolWijziging.Reden "$Reden") (commit))
     (4 end)
     (5 end)))
(set-documentation! 'Zorg.ACT_Medewerker_Koppelen "Koppelt een medewerker aan een account en legt de wijziging vast. [ROLE-GRANT]")
(transform! 'Zorg.ACT_Medewerker_Koppelen (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.ACT_Medewerker_Koppelen 'Zorg.Accountbeheerder)
;; NEN024 (c) silent: the privacy officer reads treatment relations only under an XPath (open ones), not every row.
(add-domain! '(domain Zorg (entities (Behandelrelatie (attributes (Einde DateTime) (Toelichting String 500))))
  (associations (Behandelrelatie_Patient Zorg.Behandelrelatie Zorg.Patient))))
(grant! 'Zorg.Behandelrelatie 'Zorg.Privacy 'read-only '(xpath "[Einde = empty]"))
(set-properties! (named 'NEN7513InzageLog (modules)) '((fromAppStore #t) (appStoreVersion "1.0.0")))
(set-properties! (named 'Encryption (modules)) '((fromAppStore #t) (appStoreVersion "11.1.3")))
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
;; NEN040 (v0.3.6): Dutch default language (app_language defaults to nl_NL).
(allow-marketplace-writes (set-default-language! "nl_NL"))
;; NEN041 + NEN022 (v0.3.8): live EPD data, address from a constant, inzage logged before the list is returned.
(create-constant! 'Zorg 'EpdUrl 'String "")
(add-domain! '(domain Zorg (entities (AfspraakWeergave (persistable #f) (attributes (Naam String 200) (Patientnummer String 20))))))
(set-documentation! 'Zorg.AfspraakWeergave "Afspraak van vandaag uit het EPD (niet opgeslagen). [NEN7513]")
(create-microflow! 'Zorg
 '(microflow DS_Agenda (returns (list Zorg.AfspraakWeergave))
    (1 call-rest get "{1}/fhir/Appointment" "@Zorg.EpdUrl" (result Antwoord String))
    (2 create-list Lijst Zorg.AfspraakWeergave)
    (3 call NEN7513InzageLog.Log_Inzage (IdentificatorType "'Agenda'") (Identificator "'vandaag'"))
    (4 end "$Lijst")))
(transform! 'Zorg.DS_Agenda (lambda (r) (with r 'allowedModuleRoles '(Zorg.Zorgverlener))))
;; NEN043 (v0.3.9): a change in the EPD logs the opdracht before the call and the outcome after it.
(create-microflow! 'Zorg
 '(microflow ACT_Afspraak_Boek (parameter Afspraak Zorg.Afspraak)
    (1 call NEN7513InzageLog.Log_Opdracht (Omschrijving "'afspraak boeken'"))
    (2 call-rest post "{1}/fhir/Appointment" "@Zorg.EpdUrl" (result Antwoord String))
    (3 call NEN7513InzageLog.Log_Uitkomst (Uitkomst "'Uitgevoerd'"))
    (4 end)))
;; NEN044 (v0.3.9): a popup on a new object closes with Close page; a second popup keeps the default close action but
;; the object is committed before it opens.
(create-page! 'Zorg '(page Afspraak_Nieuw_Popup (layout Atlas_Core.PopupLayout) (title "Nieuwe afspraak")
  (parameter Afspraak Zorg.Afspraak) (placeholder Main (dynamic-text nieuwTekst "Nieuwe afspraak"))))
(transform! 'Zorg.Afspraak_Nieuw_Popup (lambda (r) (with r 'popupOnCloseAction (close-page-action))))
(create-page! 'Zorg '(page Afspraak_Bewerk_Popup (layout Atlas_Core.PopupLayout) (title "Afspraak")
  (parameter Afspraak Zorg.Afspraak) (placeholder Main (dynamic-text bewerkTekst "Afspraak"))))
(create-microflow! 'Zorg
 '(microflow ACT_Afspraak_Nieuw
    (1 create A Zorg.Afspraak)
    (2 show-page Zorg.Afspraak_Nieuw_Popup (Afspraak "$A"))
    (3 end)))
(create-microflow! 'Zorg
 '(microflow ACT_Afspraak_NieuwOpgeslagen
    (1 create A Zorg.Afspraak)
    (2 commit A)
    (3 show-page Zorg.Afspraak_Bewerk_Popup (Afspraak "$A"))
    (4 end)))
(save!)
