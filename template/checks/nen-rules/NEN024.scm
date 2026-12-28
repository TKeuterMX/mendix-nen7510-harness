;; NEN024 warning - control 5.15 (toegangsbeveiliging) / 5.18 (toegangsrechten): role design that widens access.
;; (a) A user role other than the administrator role may manage all roles: its users can give anyone any role. Name
;;     the roles it may manage instead. Only when the app has no clinical user role: otherwise that role can hand out
;;     the clinical role, which NEN037 reports as an error (one finding per role, never both).
;; (b) The anonymous (guest) user role shares a module role with a clinical user role (one whose module roles read a
;;     [NEN7513] entity). Every change for clinicians then also reaches anonymous visitors. Give the guest its own
;;     module role.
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
