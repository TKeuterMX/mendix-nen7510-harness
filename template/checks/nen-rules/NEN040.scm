;; NEN040 error - control 5.10 (users understand the system's messages; intent-spec step 7): the app's default language
;; is the language the setup chose (app_language, default nl_NL). Proof pilot 10 (December 2026): both apps had a Dutch
;; spec and kept the blank app's en_US, so the login, the wrong-password message, platform texts and the module's dates
;; (MM/dd/yyyy) were English and American, although skill intent-spec gave the recipe since v0.3.4.
;; Fix: (set-default-language! "nl_NL") in the official CLI, inside (allow-marketplace-writes ...) when Marketplace
;; modules hold texts. It adds the language, makes it the default and fills Mendix's built-in Dutch system texts
;; ("Gebruikersnaam"); untranslated module texts are copied from English (translate them: untranslated-view).
;; theme/web/login.html is static theme HTML outside the model; check.sh reads that file itself (same code, location
;; theme/web/login.html).
;; CLI: (default-language).
(define (nen040)
  (let ((lang (nen-str (default-language))))
    (if (string=? lang nen-app-language) '()
        (list (nen-finding "NEN040" 'error "Settings"
                           (string-append "the app's default language is " lang ", the setup chose app_language=" nen-app-language
                                          ": (set-default-language! \"" nen-app-language "\") (inside (allow-marketplace-writes ...)), then translate the texts untranslated-view lists (skill intent-spec, step 7)")
                           "5.10")))))
