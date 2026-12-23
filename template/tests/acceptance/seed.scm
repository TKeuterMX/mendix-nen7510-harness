;; VOORBEELD - pas aan. Synthetische testdata voor de acceptatietests (skill test-data; BSN's beginnen met 999).
;; tools/acceptance voert dit script uit op een WEGWERPKOPIE van de app, nooit op het model in git: de module
;; AcceptanceSeed en zijn after-startup komen dus nooit in productie. Testgebruikers bestaan al (users.json, als
;; demo-gebruikers in dezelfde kopie) wanneer deze after-startup draait.
;; (seed-after-startup! 'Module.Microflow) komt uit tools/acceptance: het zet de after-startup en roept een bestaande
;; after-startup van de app eerst aan.
(create-module! 'AcceptanceSeed)
(create-microflow! 'AcceptanceSeed
  '(microflow ASU_Seed
     (returns Boolean)
     (1 retrieve Zv (from System.User) (where "[Name = 'acc_zorgverlener']") (first))
     (2 create MetRelatie Zorg.Patient (set Zorg.Patient.Naam "'Jan Testpatient'") (set Zorg.Patient.BSN "'999990019'")
        (set Zorg.Patient_Behandelaar "$Zv") (commit))
     (3 create ZonderRelatie Zorg.Patient (set Zorg.Patient.Naam "'Piet Geenrelatie'") (set Zorg.Patient.BSN "'999990020'")
        (commit))
     (4 end "true")))
(seed-after-startup! 'AcceptanceSeed.ASU_Seed)
