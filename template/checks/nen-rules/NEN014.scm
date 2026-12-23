;; NEN014 error - control 8.3 (beperking toegang tot informatie) / 8.5: the anonymous (guest) user role can read a
;; [NEN7513] dossier entity. Anyone on the internet who opens the app without signing in gets those rights, so dossier
;; data becomes public. A guest role never holds a module role with read access to dossier data.
;; CLI: (posture-view) gives (enableGuestAccess b) and (guest-module-roles ...); the entity's access rules say which
;; module roles read it (role-matrix gives the same view per module).
(define (nen014)
  (let* ((p (cdr (posture-view)))
         (on (let ((r (assq 'enableGuestAccess p))) (and r (eq? (cadr r) #t))))
         (gr (let ((r (assq 'guest-module-roles p))) (if r (cdr r) '()))))
    (if (or (not on) (null? gr)) '()
        (nen-append-map
         (lambda (e)
           (let ((hits (nen-filter (lambda (rule)
                                     (and (nen-rule-reads? rule)
                                          (pair? (nen-filter (lambda (r) (memq r gr)) (property rule 'moduleRoles '())))))
                                   (part e 'accessRules '()))))
             (if (null? hits) '()
                 (list (nen-finding "NEN014" 'error (qualified-name e)
                                    (string-append "the anonymous user role reads this dossier entity through "
                                                   (nen-roles-str (nen-filter (lambda (r) (memq r gr))
                                                                              (nen-append-map (lambda (h) (property h 'moduleRoles '())) hits)))
                                                   ": anyone who opens the app without signing in sees dossier data")
                                    "8.3")))))
         (nen-filter nen-dossier? (nen-app-entities))))))
