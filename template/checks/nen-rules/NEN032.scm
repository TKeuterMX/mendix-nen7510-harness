;; NEN032 warning - control 8.5 (beveiligde authenticatie): the built-in administrator account probably still has the
;; password from the model. New apps get adminUserName "MxAdmin" with password "1", and that account (user role
;; Administrator, manages every user) exists in every environment the package goes to. Set the admin password from the
;; deployment (Mendix Cloud: Environments > Change admin password; else a constant or environment variable that an
;; after-startup microflow applies) or disable the account.
;; Build rule (AGENTS.md, skill user-lifecycle; v0.3.5): the model password in git is not changed (readable by repo
;; readers, breaks the clean commit; empty is CE0129). Each environment sets its own at deploy; tools/acceptance and
;; tools/set-admin-password --disposable put a random one in throw-away copies and build checkouts only.
;; Limitation: the CLI redacts adminPassword (`(redacted)` for every non-empty value, so "1" cannot be told from a
;; strong password; `(posture-view)` leaves it out). Tested on mendix 0.9.0-beta: also redacted in the element view and
;; inside a transform! snapshot, so no read can tell "default" from "set". The hard check is the tester's sign-in probe
;; (MxAdmin with "1" must fail; a success makes the report failed). The rule therefore warns, it does not fail, when (a) app security is
;; on, (b) adminUserName is still the default "MxAdmin" and an admin password is set, and (c) no after-startup microflow
;; (itself or up to 3 levels of sub-microflows) refers to the admin account: an XPath or change value that names the
;; admin user, or a call to a flow or action named like *admin*. Renaming the account or handling it at startup
;; silences the rule; whether the deployed password is strong is for the acceptance test example-beheerder.spec.js.
;; CLI: ProjectSecurity adminUserName (default "MxAdmin", omitted when default), adminPassword, securityLevel;
;; (setting 'afterStartupMicroflow); Microflows$DatabaseRetrieveSource xPathConstraint, Microflows$MemberChange value.
(define (nen032-refers-admin? flow admin table depth)
  (or (let loop ((ss (descendants flow 'Microflows$DatabaseRetrieveSource)))
        (cond ((null? ss) #f) ((nen-has? (property (car ss) 'xPathConstraint "") admin) #t) (else (loop (cdr ss)))))
      (let loop ((cs (descendants flow 'Microflows$MemberChange)))
        (cond ((null? cs) #f) ((nen-has? (property (car cs) 'value "") admin) #t) (else (loop (cdr cs)))))
      (let loop ((cs (nen-flow-callees flow)))
        (cond ((null? cs) #f)
              ((and (car cs) (nen-has? (car cs) "admin")) #t)
              ((and (> depth 0) (car cs) (assq (car cs) table))
               => (lambda (p) (or (nen032-refers-admin? (cdr p) admin table (- depth 1)) (loop (cdr cs)))))
              (else (loop (cdr cs)))))))
(define (nen032)
  (let* ((ps (element (car (documents 'ProjectSecurity)) 1))
         (admin (nen-str (property ps 'adminUserName "MxAdmin")))
         (asu (setting 'afterStartupMicroflow))
         (table (nen-flow-table))
         (p (and asu (assq asu table))))
    (if (and (not (memq (property ps 'securityLevel 'CheckNothing) '(CheckNothing)))
             (string=? (string-downcase admin) "mxadmin")
             (property ps 'adminPassword #f)
             (not (and p (nen032-refers-admin? (cdr p) admin table 3))))
        (list (nen-finding "NEN032" 'warning "ProjectSecurity"
                           (string-append "administrator account " admin " may keep the model password (new apps: \"1\"; the "
                                          "CLI cannot read it): let each environment set its own at deploy (record it per release), "
                                          "give build checkouts a random one (tools/set-admin-password --disposable), or disable the account at startup")
                           "8.5"))
        '())))
