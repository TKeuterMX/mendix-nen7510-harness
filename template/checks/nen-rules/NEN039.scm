;; NEN039 error - NEN 7513 (onweerlegbaarheid, integriteit van de log), control 8.15 (protection of log information): the NEN 7513 log in the app
;; database must be tamper-evident (setup choice log_store=app-entity; skill inzage-logging, section "Tamper-evident
;; log"). NEN026 keeps users from changing log records inside the app, but anyone with database or backup access can
;; change or delete rows unnoticed. The app seals every NEN7513InzageLog.InzageEvent in a hash chain: an append-only
;; seal entity marked [LOG-CHAIN] with Volgnummer (Integer/Long, no gaps), VorigeHash and Hash (String, HMAC-SHA256
;; over the event's canonical fields and the previous hash, with a key constant set per environment, never in the
;; database), an association to NEN7513InzageLog.InzageEvent, a sealing microflow (creates seals, calls an HMAC
;; action) and a verification microflow marked [LOG-CHAIN-VERIFY] that recomputes the chain (calls an HMAC action).
;; Reported, when the app has the module NEN7513InzageLog and log_store=app-entity (also with no .nen7510-choices):
;; (a) no persistent [LOG-CHAIN] entity;
;; per [LOG-CHAIN] entity: (b) missing chain attributes or association; (c) a user role may create, change or delete
;; seals; (d) no sealing microflow; (e) no [LOG-CHAIN-VERIFY] microflow that recomputes the HMAC.
;; Design choice: seals in a separate app entity, sealed by a single-threaded scheduled microflow, not new attributes on
;; InzageEvent written inside Log_Inzage. The module is a published package (its own scenario tests); concurrent log
;; calls would race for the previous hash and the next number; and the seal works with the current module version.
;; Native chaining in the module is on the backlog (NEN7513InzageLog 1.1). Alternative weighed: an external store only
;; (log_store=advanced-audit-trail or siem): then this rule is silent, because that store is the tamper-evident copy.
;; Limits: the rule sees the shape, not that the canonical string covers every field; the tester runs the verification.
;; CLI: entity documentation, attributes (type LongAttributeType/IntegerAttributeType/StringAttributeType), associations
;; (nen-association-table), access rules, Microflows$CreateObjectAction entity, callees (nen-calls-word?).
(define nen039-marker "[LOG-CHAIN]")
(define nen039-verify-marker "[LOG-CHAIN-VERIFY]")
(define nen039-event 'NEN7513InzageLog.InzageEvent)
(define (nen039-attr? e name types)
  (pair? (nen-filter (lambda (a) (and (string=? (string-downcase (nen-str (property a 'name))) (string-downcase name))
                                      (memq (element-type (property a 'type #f)) types)))
                     (part e 'attributes '()))))
(define (nen039)
  (if (or (not (string=? nen-log-store "app-entity"))
          (not (assq nen039-event (nen-entity-table))))
      '()
      (let* ((held (nen-user-role-module-roles))
             (table (nen-flow-table))
             (assocs (nen-association-table))
             (flows (nen-docs 'Microflow))
             (chains (nen-filter (lambda (e) (and (nen-has? (property e 'documentation "") nen039-marker) (nen-persistent? e)
                                                  (not (eq? (qualified-name e) nen039-event))))
                                 (nen-app-entities)))
             (verifiers (nen-filter (lambda (f) (and (nen-has? (property f 'documentation "") nen039-verify-marker)
                                                     (nen-calls-word? f '("hmac") table 2)))
                                    flows)))
        (if (null? chains)
            (list (nen-finding "NEN039" 'error (nen-str nen039-event)
                               "NEN 7513 log not tamper-evident: no [LOG-CHAIN] seal entity (Volgnummer, VorigeHash, Hash HMAC, association to InzageEvent); anyone with database access can change or delete log rows unnoticed (skill inzage-logging)"
                               "8.15/NEN 7513"))
            (nen-append-map
             (lambda (e)
               (let* ((qn (qualified-name e))
                      (linked (pair? (nen-filter (lambda (a) (let ((p (cadr a)) (c (caddr a)))
                                                               (or (and (eq? p qn) (eq? c nen039-event)) (and (eq? c qn) (eq? p nen039-event)))))
                                                 assocs)))
                      (writers (nen-filter (lambda (rule) (and (pair? (nen-filter (lambda (r) (memq r held)) (property rule 'moduleRoles '())))
                                                              (or (property rule 'allowCreate #f) (property rule 'allowDelete #f) (nen-rule-writes? rule))))
                                           (part e 'accessRules '())))
                      (sealer (pair? (nen-filter (lambda (f) (and (pair? (nen-filter (lambda (a) (eq? (property a 'entity #f) qn))
                                                                                     (descendants f 'Microflows$CreateObjectAction)))
                                                                  (nen-calls-word? f '("hmac") table 2)))
                                                 flows)))
                      (reasons (append
                                (if (nen039-attr? e "Volgnummer" '(LongAttributeType IntegerAttributeType)) '() '("no Integer/Long Volgnummer"))
                                (if (nen039-attr? e "VorigeHash" '(StringAttributeType)) '() '("no String VorigeHash"))
                                (if (nen039-attr? e "Hash" '(StringAttributeType)) '() '("no String Hash"))
                                (if linked '() '("no association to NEN7513InzageLog.InzageEvent"))
                                (if (pair? writers)
                                    (list (string-append (nen-roles-str (nen-append-map (lambda (r) (property r 'moduleRoles '())) writers))
                                                         " may create, change or delete seals"))
                                    '())
                                (if sealer '() '("no sealing microflow that creates seals and calls an HMAC action"))
                                (if (pair? verifiers) '() '("no [LOG-CHAIN-VERIFY] microflow that recomputes the HMAC chain")))))
                 (if (null? reasons) '()
                     (list (nen-finding "NEN039" 'error (nen-str qn)
                                        (string-append "log hash chain incomplete: " (string-join reasons "; ") " (skill inzage-logging)")
                                        "8.15/NEN 7513")))))
             chains)))))
