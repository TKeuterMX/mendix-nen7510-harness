;; NEN001 error - control 8.3 (beperking toegang tot informatie)
;; A persistent entity without access rules. At Production level no role can reach it, so developers "fix" it later
;; under time pressure with a broad rule, or reach it only through microflows that skip entity access. Every stored
;; entity gets explicit, least-privilege rules from the start.
;; CLI: (entities-without-access-rules 'Module), filtered on persistable (the NoGeneralization part; a specialization
;; counts as persistent).
(define (nen001)
  (nen-append-map
   (lambda (mn)
     (nen-append-map
      (lambda (e)
        (let ((g (property e 'generalization #f)))
          (if (and g (not (property g 'persistable #t)))
              '()
              (list (nen-finding "NEN001" 'error (qualified-name e)
                                 "persistent entity without access rules" "8.3")))))
      (entities-without-access-rules mn)))
   (nen-module-names)))
