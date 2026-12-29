;; NEN037 error - control 5.15 (toegangsbeveiliging), 5.18 (toegangsrechten), 8.2 (speciale toegangsrechten), 8.15
;; (logging): privilege escalation through account management. Both proof apps of December 2026 gave their account
;; manager (Beheerder) the module role Administration.Administrator. Its users could create an account with the clinical
;; role, set its password, sign in as a clinician and read patient data, and no role change was logged.
;; A user role other than the administrator role (adminUserRoleName, the role of MxAdmin; NEN024 uses the same) is
;; reported when:
;; (a) it holds Administration.Administrator (manages every account and role through the Administration pages, outside
;;     any audit; an account manager gets its own module role, skill user-lifecycle);
;; (b) it may manage all roles (manageAllRoles) while the app has a clinical user role (one whose module roles read a
;;     [NEN7513] entity). NEN024(a) reports manageAllRoles only in an app without a clinical role: never both;
;; (c) its manageable roles include a clinical user role, unless the audited grant pattern is present: a microflow with
;;     [ROLE-GRANT] in its documentation that one of this role's module roles may call and that creates an object of an
;;     entity marked [ROLE-AUDIT] (who, when, which account, old and new roles, reason). Then the grant is accepted;
;; (d) it manages roles (a, b or any manageable role) and is itself a clinical user role: the manager could hand
;;     itself, or a second account of its own, the clinical role and read patient data under its own name.
;; Plus (e) per [ROLE-AUDIT] entity: a user role may create, write or delete its records (the audit must be append-only;
;; the [ROLE-GRANT] flow writes it without entity access), or no user role can read it (the privacy officer reviews it).
;; Plus (f) (v0.3.5, proof pilot 9: the Beheerder relinked Zorgverlener and account through the client API, past the
;; audited relink flow): a member (attribute or association) that a [ROLE-GRANT] flow changes (itself or a callee, 2
;; levels down; members of the [ROLE-AUDIT] entity excepted) is writable through entity access by a module role a user
;; role holds. The audited flow is then optional: the client API writes the member without an audit record. The relink
;; of a person to an account is such a flow ([ROLE-GRANT]: it moves treatment relations, and so patient access).
;; Plus (g) (v0.3.6, proof pilot 10: the Beheerder could grant Zorgverlener to its own account): a [ROLE-GRANT] flow
;; with no decision (itself or a callee, 1 level) whose expression names the current user ($currentUser or
;; [%CurrentUser%]). The guard refuses a grant or relink whose target account is the signed-in user.
;; Design choice: the clinical grant is allowed only with the audited pattern, not forbidden outright, because specs
;; (F9-style "beheerder maakt zorgverleners aan") need someone to onboard clinicians; the audit plus the privacy
;; officer's review page make each grant traceable (skill user-lifecycle). Alternative weighed: require four-eyes approval
;; in the model. Rejected for the check: not detectable reliably; the skill prescribes it where the risk analysis asks.
;; CLI: ProjectSecurity adminUserRoleName, userRoles (moduleRoles, manageAllRoles, manageableRoles = user role names);
;; microflow allowedModuleRoles, documentation, Microflows$CreateObjectAction entity; entity accessRules.
(define nen037-grant-marker "[ROLE-GRANT]")
(define nen037-audit-marker "[ROLE-AUDIT]")
;; Members (attribute or association names, strings) a flow or its callees change.
(define (nen037-changed-members f table depth)
  (append (map (lambda (c) (nen-str (or (property c 'attribute #f) (property c 'association #f) "")))
               (descendants f 'Microflows$MemberChange))
          (if (> depth 0)
              (nen-append-map (lambda (c) (let ((p (and c (assq c table)))) (if p (nen037-changed-members (cdr p) table (- depth 1)) '())))
                              (nen-flow-callees f))
              '())))
;; (g) per [ROLE-GRANT] flow: no decision (itself or a callee, 1 level) compares with the current user.
(define (nen037-guard-exprs f table depth)
  (append (map (lambda (c) (string-downcase (nen-str (property c 'expression "")))) (descendants f 'Microflows$ExpressionSplitCondition))
          (if (> depth 0)
              (nen-append-map (lambda (c) (let ((p (and c (assq c table)))) (if p (nen037-guard-exprs (cdr p) table (- depth 1)) '())))
                              (nen-flow-callees f))
              '())))
(define (nen037-self-grant-findings grant-flows)
  (let ((table (nen-flow-table)))
    (nen-append-map
     (lambda (f)
       (if (pair? (nen-filter (lambda (x) (or (nen-has? x "currentuser") (nen-has? x "%currentuser%"))) (nen037-guard-exprs f table 1)))
           '()
           (list (nen-finding "NEN037" 'error (qualified-name f)
                              "[ROLE-GRANT] flow without a self-grant guard: no decision compares the target account with $currentUser, so the manager can give its own account (or relink itself to) the clinical role and read patient data under its own name; refuse when the target is the current user (skill user-lifecycle)"
                              "5.15/8.2"))))
     grant-flows)))
(define (nen037-member-findings grant-flows audit-names held)
  (let* ((table (nen-flow-table))
         (managed (nen-filter (lambda (m) (and (not (string=? m ""))
                                               (not (pair? (nen-filter (lambda (a) (let ((p (string-append (nen-str a) ".")))
                                                                                     (and (>= (string-length m) (string-length p))
                                                                                          (string=? (substring m 0 (string-length p)) p))))
                                                                       audit-names)))))
                              (nen-append-map (lambda (f) (nen037-changed-members f table 2)) grant-flows))))
    (if (null? managed) '()
        (nen-append-map
         (lambda (e)
           (nen-append-map
            (lambda (rule)
              (let* ((roles (nen-filter (lambda (r) (memq r held)) (property rule 'moduleRoles '())))
                     (hits (nen-filter (lambda (ma) (and (memq (property ma 'accessRights 'None) '(ReadWrite readwrite read-write))
                                                         (member (nen-str (or (property ma 'attribute #f) (property ma 'association #f) "")) managed)))
                                       (part rule 'memberAccesses '()))))
                (if (or (null? roles) (null? hits)) '()
                    (list (nen-finding "NEN037" 'error (qualified-name e)
                                       (string-append (nen-roles-str roles) " may change "
                                                      (string-join (map (lambda (ma) (nen-str (or (property ma 'attribute #f) (property ma 'association #f)))) hits) ", ")
                                                      " through entity access (client API), past the audited [ROLE-GRANT] flow that manages it: make the member read-only for every user role (skill user-lifecycle)")
                                       "5.18/8.15")))))
            (part e 'accessRules '())))
         (nen-app-entities)))))

(define (nen037)
  (let* ((sec (element (car (documents 'ProjectSecurity)) 1))
         (admin (nen-str (property sec 'adminUserRoleName "")))
         (urs (part sec 'userRoles '()))
         (held (nen-user-role-module-roles))
         (clinical-mrs (nen-clinical-module-roles))
         (clinical-names (map (lambda (ur) (nen-str (property ur 'name)))
                              (nen-filter (lambda (ur) (nen-clinical-user-role? ur clinical-mrs)) urs)))
         (audits (nen-filter (lambda (e) (and (nen-has? (property e 'documentation "") nen037-audit-marker) (nen-persistent? e)))
                             (nen-app-entities)))
         (audit-names (map qualified-name audits))
         (grant-flows (nen-filter (lambda (f) (and (nen-has? (property f 'documentation "") nen037-grant-marker)
                                                   (pair? (nen-filter (lambda (a) (memq (property a 'entity #f) audit-names))
                                                                      (descendants f 'Microflows$CreateObjectAction)))))
                                  (nen-docs 'Microflow))))
    (append
     (nen-append-map
      (lambda (ur)
        (let* ((name (nen-str (property ur 'name)))
               (mrs (property ur 'moduleRoles '()))
               (admin-mr (and (memq 'Administration.Administrator mrs) #t))
               (all (and (property ur 'manageAllRoles #f) (pair? clinical-names)))
               (manageable (map nen-str (property ur 'manageableRoles '())))
               (clin-managed (nen-filter (lambda (n) (member n clinical-names)) manageable))
               (audited (pair? (nen-filter (lambda (f) (pair? (nen-filter (lambda (r) (memq r mrs)) (property f 'allowedModuleRoles '()))))
                                           grant-flows)))
               (manages (or admin-mr (property ur 'manageAllRoles #f) (pair? manageable)))
               (reasons (append
                         (if admin-mr '("holds Administration.Administrator (every account and role, unaudited): give the account manager its own module role") '())
                         (if all '("may manage all roles, the clinical ones included: list only the non-clinical roles it may manage") '())
                         (if (and (pair? clin-managed) (not audited))
                             (list (string-append "may grant clinical role " (string-join clin-managed ", ")
                                                  " without an audited [ROLE-GRANT] flow that writes a [ROLE-AUDIT] record"))
                             '())
                         (if (and manages (member name clinical-names)) '("manages roles and is a clinical role itself") '()))))
          (if (or (string=? name admin) (null? reasons)) '()
              (list (nen-finding "NEN037" 'error name
                                 (string-append "account management can escalate to patient data: " (string-join reasons "; ")
                                                " (skill user-lifecycle)")
                                 "5.18/8.2")))))
      urs)
     (nen-append-map
      (lambda (e)
        (let* ((rules (part e 'accessRules '()))
               (bad (nen-filter (lambda (rule) (and (pair? (nen-filter (lambda (r) (memq r held)) (property rule 'moduleRoles '())))
                                                    (or (property rule 'allowCreate #f) (property rule 'allowDelete #f) (nen-rule-writes? rule))))
                                rules))
               (readers (nen-filter (lambda (rule) (and (nen-rule-reads? rule) (pair? (nen-filter (lambda (r) (memq r held)) (property rule 'moduleRoles '())))))
                                    rules)))
          (append
           (if (pair? bad)
               (list (nen-finding "NEN037" 'error (qualified-name e)
                                  (string-append "role-change audit: " (nen-roles-str (nen-append-map (lambda (r) (property r 'moduleRoles '())) bad))
                                                 " may create, change or delete records; make it append-only (the [ROLE-GRANT] flow writes it)")
                                  "8.15"))
               '())
           (if (null? readers)
               (list (nen-finding "NEN037" 'error (qualified-name e)
                                  "role-change audit readable by no user role: give the privacy officer read access and a review page"
                                  "8.15"))
               '()))))
      audits)
     (nen037-self-grant-findings (nen-filter (lambda (f) (nen-has? (property f 'documentation "") nen037-grant-marker)) (nen-docs 'Microflow)))
     (nen037-member-findings (nen-filter (lambda (f) (nen-has? (property f 'documentation "") nen037-grant-marker)) (nen-docs 'Microflow))
                             audit-names held))))
