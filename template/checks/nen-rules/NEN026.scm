;; NEN026 error - NEN 7513 (integriteit van de log), control 8.15: a user role can write, create or delete objects of
;; the NEN7513InzageLog module, which holds the inzage log. Whoever may change or delete log records can erase the
;; trace of their own inzage; NEN 7513 requires the log to be tamper-evident. Users get read access at most (a privacy
;; officer); the module's own system microflows write the log without entity access. Silent when the module is absent.
;; Non-persistent helper entities (session input objects) are skipped: they are not log records.
;; Checked also when the module comes from the Marketplace. Only access rules are read: microflows are out of scope.
;; CLI: entities of module NEN7513InzageLog, accessRules allowCreate / allowDelete / write member rights, module roles
;; held by user roles (ProjectSecurity userRoles).
(define (nen026)
  (let ((held (nen-user-role-module-roles)))
    (nen-append-map
     (lambda (m)
       (if (not (nen-log-module? m)) '()
           (nen-append-map
            (lambda (e)
              (nen-append-map
               (lambda (rule)
                 (let ((roles (nen-filter (lambda (r) (memq r held)) (property rule 'moduleRoles '())))
                       (what (append (if (property rule 'allowCreate #f) '("create") '())
                                     (if (nen-rule-writes? rule) '("write") '())
                                     (if (property rule 'allowDelete #f) '("delete") '()))))
                   (if (and (pair? roles) (pair? what))
                       (list (nen-finding "NEN026" 'error (qualified-name e)
                                          (string-append (nen-roles-str roles) " may " (string-join what ", ")
                                                         " log records: users can change or erase the NEN 7513 log")
                                          "8.15/NEN 7513"))
                       '())))
               (part e 'accessRules '())))
            (nen-filter (lambda (e) (let ((g (property e 'generalization #f))) (not (and g (not (property g 'persistable #t)))))) (nen-entities-of m)))))
     (modules))))
