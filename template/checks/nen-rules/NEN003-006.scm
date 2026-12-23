;; NEN003 error - control 8.3: strict mode off. Without strict mode the React client lets a signed-in user send any
;; XPath retrieve from the browser console, so reads bypass the modelled (and logged) data sources.
;; NEN004 error - control 8.3: security level not Production. Below Production entity access is not enforced.
;; NEN005 warning - control 8.5 (beveiligde authenticatie): anonymous access on. Everything the guest role reaches is
;; public; allowed only for a deliberate public part, with a reason in docs/decisions.
;; NEN006 error - control 8.5: demo users on. Demo users sign in without a password.
;; CLI: (posture-view) returns (posture (securityLevel L) (enableGuestAccess b) (strictMode b) (enableDemoUsers b) ...).
(define (nen-posture key)
  (let ((row (assq key (cdr (posture-view)))))
    (if row (cadr row) 'unknown)))
(define (nen003-006)
  (let ((level (nen-posture 'securityLevel)))
    (append
     (if (eq? (nen-posture 'strictMode) #t) '()
         (list (nen-finding "NEN003" 'error "ProjectSecurity" "strict mode is off: the client can send arbitrary XPath retrieves" "8.3")))
     (if (eq? level 'production) '()
         (list (nen-finding "NEN004" 'error "ProjectSecurity"
                            (string-append "security level is " (nen-str level) ", not production: entity access is not enforced") "8.3")))
     (if (eq? (nen-posture 'enableGuestAccess) #t)
         (list (nen-finding "NEN005" 'warning "ProjectSecurity" "anonymous access is on: record the reason in docs/decisions" "8.5"))
         '())
     (if (eq? (nen-posture 'enableDemoUsers) #t)
         (list (nen-finding "NEN006" 'error "ProjectSecurity" "demo users are on: they sign in without a password" "8.5"))
         '()))))
