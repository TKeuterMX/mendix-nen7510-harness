;; NEN002 error - control 8.3
;; A [NEN7513] dossier entity where a module role has a read rule without an XPath constraint. Rules add up, so that
;; one rule shows every patient record to every user of the role, even when another rule of the same role does
;; constrain it. The identity entity is read only on a treatment relation (XPath); dossier content may not be read by a
;; user role at all, not even under an XPath (NEN033).
;; Non-persistent entities are skipped: they have no database rows a client could retrieve (an XPath rule is not even
;; possible); a logged microflow creates them. Seen in the proof: a dossier view entity was flagged and the agent
;; broke working pages trying to satisfy the rule.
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
   (nen-filter (lambda (e) (and (nen-dossier? e) (nen-persistent? e))) (nen-app-entities))))
