;; NEN001 error - control 8.3 (beperking toegang tot informatie)
;; A persistent entity without access rules. At Production level no role can reach it, so developers "fix" it later
;; under time pressure with a broad rule, or reach it only through microflows that skip entity access. Every stored
;; entity gets explicit, least-privilege rules from the start.
;; Exception: a persistent [NEN7513] dossier content entity (not [PATIENT-IDENTITY]) is skipped. NEN033 forbids any read
;; rule on it for user roles, Mendix refuses a rule without any rights (CE0004), and content is reached only through
;; [DOSSIER-VIEW] microflows without entity access; so having no rules is the prescribed design there.
;; CLI: (entities-without-access-rules 'Module), filtered on persistable (the NoGeneralization part; a specialization
;; counts as persistent).
(define (nen001)
  (nen-append-map
   (lambda (mn)
     (nen-append-map
      (lambda (e)
        (let ((g (property e 'generalization #f)))
          (if (or (and g (not (property g 'persistable #t))) (and (nen-dossier? e) (not (nen-identity? e))))
              '()
              (list (nen-finding "NEN001" 'error (qualified-name e)
                                 "persistent entity without access rules" "8.3")))))
      (entities-without-access-rules mn)))
   (nen-module-names)))
