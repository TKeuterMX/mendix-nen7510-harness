;; NEN002 error - control 8.3
;; A [NEN7513] dossier entity where a module role has a read rule without an XPath constraint. Rules add up, so that
;; one rule shows every patient record to every user of the role, even when another rule of the same role does
;; constrain it. Dossier data is shown only on a treatment relation (XPath), or through a logged microflow.
;; CLI: (part entity 'accessRules); a rule reads when defaultMemberAccessRights or a member access is not None
;; (nen-rule-reads? in _lib.scm).
(define (nen002)
  (nen-append-map
   (lambda (e)
     (nen-append-map
      (lambda (rule)
        (if (and (nen-rule-reads? rule)
                 (string=? (nen-str (property rule 'xPathConstraint "")) ""))
            (list (nen-finding "NEN002" 'error (qualified-name e)
                               (string-append "read rule without XPath for "
                                              (string-join (map nen-str (property rule 'moduleRoles '())) ", ")
                                              ": every user of that role sees every dossier record")
                               "8.3"))
            '()))
      (part e 'accessRules '())))
   (nen-filter nen-dossier? (nen-app-entities))))
