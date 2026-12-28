;; NEN038 error - control 8.5 (beveiligde authenticatie), 5.17 (authenticatie-informatie): sign-in outside local test goes
;; through the identity provider with MFA (setup choices idp, sso_by_agent, mfa; skill user-lifecycle). The December
;; 2026 proof apps ran on local passwords only: SSO was "prepared" and never switched on, and nothing stopped a local
;; password login in production. What the model shows, and this rule checks:
;; (a) a Boolean local-login gate constant (name like LokaalInloggenToegestaan / LocalLoginAllowed) whose default is
;;     true: every environment that forgets to set it allows local password login. Default false; local and test set
;;     it to true (like the test-data gate);
;; (b) sso_by_agent=yes|prepare and no SSO configuration in the model: no OIDC or SAML module and no SSO_* constant;
;; (c) sso_by_agent=yes|prepare and no local-login gate constant at all (the after-startup flow that deactivates local
;;     accounts outside local/test reads it);
;; (d) sso_by_agent=no: local accounts in production, no IdP MFA: one error at location "sso" that only a person clears
;;     (exception, open-decision row written by bin/setup);
;; (e) mfa=none-with-reason: one error at location "mfa", the same way.
;; Why error, not warning: a password alone on an app with patient data falls short of 8.5 for every profile; the two
;; opt-outs are explicit human decisions with a reason, as field_encryption=none-with-reason (NEN036).
;; Not visible in the model: whether the IdP enforces MFA (conditional access) and whether the provisioning flow rejects
;; a token without MFA in amr/acr. That is evidence (IdP policy export) and a tester check, not this rule.
;; Choices come from check.sh (nen-sso-by-agent, nen-mfa; no file or unknown value: yes / idp-enforced, the strictest).
;; CLI: constants (name, type DataTypes$BooleanType, defaultValue), (modules) names.
(define nen038-gate-words '("lokaalinloggen" "lokaleinlog" "locallogin" "localsignin"))
(define nen038-sso-modules '("OIDC" "SAML20" "SAML"))
(define (nen038)
  (let* ((consts (nen-docs 'Constant))
         (gates (nen-filter (lambda (c) (and (nen-any-word? (property c 'name) nen038-gate-words)
                                             (memq (element-type (property c 'type #f)) '(BooleanType DataTypes$BooleanType))))
                            consts))
         (sso-mod (pair? (nen-filter (lambda (m) (member (nen-str (property m 'name)) nen038-sso-modules)) (modules))))
         (sso-const (pair? (nen-filter (lambda (c) (let ((n (string-downcase (nen-str (property c 'name)))))
                                                    (and (>= (string-length n) 4) (string=? (substring n 0 4) "sso_"))))
                                       consts)))
         (wants-sso (member nen-sso-by-agent '("yes" "prepare"))))
    (append
     (nen-append-map
      (lambda (c)
        (if (string=? (string-downcase (nen-str (property c 'defaultValue ""))) "true")
            (list (nen-finding "NEN038" 'error (qualified-name c)
                               "local password login gate defaults to true: default false, set true only in local and test environments"
                               "8.5"))
            '()))
      gates)
     (if (and wants-sso (not sso-mod) (not sso-const))
         (list (nen-finding "NEN038" 'error "sso"
                            (string-append "sso_by_agent=" nen-sso-by-agent " but no SSO configuration in the model (OIDC/SAML module or SSO_* constants): sign-in outside local test must go through the IdP")
                            "8.5"))
         '())
     (if (and wants-sso (null? gates))
         (list (nen-finding "NEN038" 'error "local-login"
                            "no local-login gate constant (Boolean LokaalInloggenToegestaan, default false) that the after-startup flow reads to deactivate local accounts outside local test"
                            "8.5"))
         '())
     (if (string=? nen-sso-by-agent "no")
         (list (nen-finding "NEN038" 'error "sso"
                            "sso_by_agent=no: local password accounts in production, without IdP MFA; needs an exception a person approves (checks/exceptions.tsv)"
                            "8.5"))
         '())
     (if (string=? nen-mfa "none-with-reason")
         (list (nen-finding "NEN038" 'error "mfa"
                            "mfa=none-with-reason: sign-in without multi-factor authentication; needs an exception a person approves (checks/exceptions.tsv)"
                            "8.5"))
         '()))))
