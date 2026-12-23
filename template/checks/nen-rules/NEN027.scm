;; NEN027 warning - control 8.3 (break-the-glass): every microflow marked [BREAK-THE-GLASS] in its documentation. The
;; marker lets an emergency-access flow read dossier data without entity access (NEN012/NEN018 accept it when it logs
;; the access and takes a reason), so each marked flow is a deliberate hole in the access model. Listing them keeps the
;; hole visible: each one needs a CODEOWNER review, tier critical, and normally there is at most one per app. A warning,
;; not an error: a correct emergency-access flow is allowed, it just must never go unnoticed.
;; CLI: microflow documentation; helpers nen-btg-marked? and nen-btg-status in _lib.scm.
(define (nen027)
  (let ((table (nen-flow-table)))
    (map (lambda (mf)
           (nen-finding "NEN027" 'warning (qualified-name mf)
                        (string-append "break-the-glass microflow (reads dossier data without entity access): review by "
                                       "CODEOWNER, tier critical"
                                       (if (eq? (nen-btg-status mf table) 'accepted) ""
                                           "; it lacks inzage logging or a reason, see NEN012"))
                        "8.3/break-the-glass"))
         (nen-filter nen-btg-marked? (nen-docs 'Microflow)))))
