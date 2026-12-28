;; NEN024 warning - control 5.15 (toegangsbeveiliging) / 5.18 (toegangsrechten): role design that widens access.
;; (a) A user role other than the administrator role may manage all roles: its users can give anyone any role. Name
;;     the roles it may manage instead. Only when the app has no clinical user role: otherwise that role can hand out
;;     the clinical role, which NEN037 reports as an error (one finding per role, never both).
;; (b) The anonymous (guest) user role shares a module role with a clinical user role (one whose module roles read a
;;     [NEN7513] entity). Every change for clinicians then also reaches anonymous visitors. Give the guest its own
;;     module role.
;; (c) (v0.3.5, proof pilot 9: both apps gave the privacy officer unconstrained read on Behandelrelatie and Noodtoegang,
;;     free-text reasons included) A non-clinical user role (none of its module roles reads a [NEN7513] entity) holds a
;;     read rule without XPath on a persistent entity associated with a [PATIENT-IDENTITY] entity (not itself
;;     [NEN7513]): it sees every treatment relation or emergency access of every patient. Review needs less: an XPath
;;     (only open reviews, a period) and member access limited to the review fields, or non-persistent copies built by a
;;     logging review flow (skills access-model-zorg, break-the-glass). Warning: some reviews need the whole set.
;; CLI: ProjectSecurity adminUserRoleName, guestUserRoleName, enableGuestAccess, userRoles (manageAllRoles, moduleRoles).
(define (nen024)
  (let* ((sec (element (car (documents 'ProjectSecurity)) 1))
         (admin (nen-str (property sec 'adminUserRoleName "")))
         (guest (and (property sec 'enableGuestAccess #f) (nen-str (property sec 'guestUserRoleName ""))))
         (urs (part sec 'userRoles '()))
         (clinical-mrs (nen-clinical-module-roles))
         (any-clinical (pair? (nen-filter (lambda (ur) (nen-clinical-user-role? ur clinical-mrs)) urs)))
         (gur (and guest (named (string->symbol guest) urs))))
    (append
     (nen024-patient-linked urs clinical-mrs)
     (nen-append-map
      (lambda (ur)
        (if (and (property ur 'manageAllRoles #f) (not any-clinical) (not (string=? (nen-str (property ur 'name)) admin)))
            (list (nen-finding "NEN024" 'warning (nen-str (property ur 'name))
                               "user role may manage all roles but is not the administrator role: list the roles it may manage" "5.18"))
            '()))
      urs)
     (if (not gur) '()
         (let ((gmrs (nen-filter (lambda (r) (not (string=? (nen024-mod r) "System"))) (property gur 'moduleRoles '()))))
           (nen-append-map
            (lambda (ur)
              (let ((shared (nen-filter (lambda (r) (memq r gmrs)) (property ur 'moduleRoles '()))))
                (if (and (not (eq? ur gur)) (not (string=? (nen-str (property ur 'name)) guest)) (pair? shared)
                         (pair? (nen-filter (lambda (r) (memq r clinical-mrs)) (property ur 'moduleRoles '()))))
                    (list (nen-finding "NEN024" 'warning guest
                                       (string-append "the anonymous user role shares " (nen-roles-str shared)
                                                      " with clinical user role " (nen-str (property ur 'name))
                                                      ": give the guest its own module role")
                                       "5.15"))
                    '())))
            urs))))))
(define (nen024-mod name)
  (let ((s (nen-str name)))
    (let loop ((i 0))
      (cond ((>= i (string-length s)) s)
            ((char=? (string-ref s i) #\.) (substring s 0 i))
            (else (loop (+ i 1)))))))

;; (c) unconstrained read by a non-clinical role on an entity linked to the patient identity entity.
(define (nen024-patient-linked urs clinical-mrs)
  (let* ((ids (nen-identity-names))
         (linked (nen-append-map (lambda (a) (let ((p (cadr a)) (c (caddr a)))
                                               (cond ((memq c ids) (list p)) ((memq p ids) (list c)) (else '()))))
                                 (nen-association-table)))
         (nonclin (nen-filter (lambda (ur) (not (nen-clinical-user-role? ur clinical-mrs))) urs)))
    (nen-append-map
     (lambda (e)
       (if (or (not (memq (qualified-name e) linked)) (memq (qualified-name e) ids) (nen-dossier? e) (not (nen-persistent? e))) '()
           (nen-append-map
            (lambda (ur)
              (let ((open (nen-filter (lambda (rule) (and (nen-rule-reads? rule)
                                                          (string=? (nen-str (property rule 'xPathConstraint "")) "")
                                                          (pair? (nen-filter (lambda (r) (memq r (property ur 'moduleRoles '())))
                                                                             (property rule 'moduleRoles '())))))
                                      (part e 'accessRules '()))))
                (if (null? open) '()
                    (list (nen-finding "NEN024" 'warning (qualified-name e)
                                       (string-append "non-clinical user role " (nen-str (property ur 'name))
                                                      " reads every row (no XPath) of this entity linked to the patient identity, free text included: limit it to what review needs (XPath, review fields only, or copies from a logging review flow; skill access-model-zorg)")
                                       "5.15/5.18")))))
            nonclin)))
     (nen-app-entities))))
