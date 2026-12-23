;; NEN015 error - control 8.3: a read rule on a [NEN7513] dossier entity whose XPath does not hold [%CurrentUser%].
;; Such a constraint (for example [Zorg.Afspraak_Patient/Zorg.Patient/Naam != empty]) passes NEN002 but does not tie
;; the rows to the signed-in user, so it is no treatment relation: every user of the role still reads (almost) every
;; dossier. Constrain on a path to the current user, such as [Zorg.Patient_Behandelaar = '[%CurrentUser%]'].
;; Roles that rightly read all records (a privacy officer reviewing the log) go in checks/exceptions.tsv.
;; CLI: (part entity 'accessRules), xPathConstraint; empty XPath is NEN002, so it is skipped here.
(define (nen015)
  (nen-append-map
   (lambda (e)
     (nen-append-map
      (lambda (rule)
        (let ((xp (nen-str (property rule 'xPathConstraint ""))))
          (if (and (nen-rule-reads? rule)
                   (not (string=? xp ""))
                   (not (nen-has? xp "%CurrentUser%")))
              (list (nen-finding "NEN015" 'error (qualified-name e)
                                 (string-append "read rule for " (nen-roles-str (property rule 'moduleRoles '()))
                                                " constrains on " xp
                                                " without [%CurrentUser%]: no treatment relation, so the role reads every dossier")
                                 "8.3"))
              '())))
      (part e 'accessRules '())))
   (nen-filter nen-dossier? (nen-app-entities))))
