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
;; Retention (v0.3.5, proof pilot 9: a retention flow deleted old InzageEvents but left their seals, so the chain check
;; reported tampering after every clean-up). Retention keeps the chain verifiable: it deletes from the head in Volgnummer
;; order, deletes each seal with its event and writes an append-only checkpoint (entity marked [LOG-CHAIN-CHECKPOINT]:
;; Volgnummer and Hash of the last deleted seal, Zegel = HMAC over the checkpoint) where verification starts. Reported:
;; (f) per retention flow (a microflow outside the log module that retrieves NEN7513InzageLog.InzageEvent and has a
;;     delete action, or one marked [LOG-RETENTION]): not marked [LOG-RETENTION]; no retrieve of the seal entity sorted
;;     on Volgnummer (seals deleted with their events, oldest first); no checkpoint created; no HMAC action (2 levels);
;; (g) with a retention flow: no persistent [LOG-CHAIN-CHECKPOINT] entity with Volgnummer, Hash and Zegel; a user role
;;     may create, change or delete checkpoints; no [LOG-CHAIN-VERIFY] flow (or callee, 2 levels) reads the checkpoint;
;; (h) the module's own clean-up switched on in the model (constant NEN7513InzageLog.OpschonenAan defaults to true): it
;;     deletes events without their seals. Keep it false in every environment; retain through the [LOG-RETENTION] flow.
;; (i) warning (v0.3.6, pilot 10): a chain but no retention at all (module clean-up off, no [LOG-RETENTION] flow), so
;;     the log outlives the retention period.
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
(define nen039-retention-marker "[LOG-RETENTION]")
(define nen039-checkpoint-marker "[LOG-CHAIN-CHECKPOINT]")
(define nen039-head-marker "[LOG-CHAIN-HEAD]")
;; (j) v0.4.0, warning: the end of the chain is not watched. Deleting the newest events with their seals leaves a chain
;; that verifies (balie-app, v0.3.8). Expected: a persistent [LOG-CHAIN-HEAD] entity (Volgnummer, Hash, Zegel) that no
;; user role creates, changes or deletes and that a [LOG-CHAIN-VERIFY] flow (or callee, 2 levels) reads.
(define (nen039-head-findings held table verifiers)
  (let ((heads (nen-filter (lambda (e) (and (nen-has? (property e 'documentation "") nen039-head-marker) (nen-persistent? e)))
                           (nen-app-entities))))
    (if (null? heads)
        (list (nen-finding "NEN039" 'warning (nen-str nen039-event)
                           "the end of the log chain is not watched: no [LOG-CHAIN-HEAD] entity (signed last Volgnummer and Hash) that the verification compares; deleting the newest events with their seals goes unnoticed (skill inzage-logging, step 4b)"
                           "8.15/NEN 7513"))
        (nen-append-map
         (lambda (e)
           (let* ((w (nen039-writers e held))
                  (reasons (append
                            (if (nen039-attr? e "Volgnummer" '(LongAttributeType IntegerAttributeType)) '() '("no Integer/Long Volgnummer"))
                            (if (nen039-attr? e "Hash" '(StringAttributeType)) '() '("no String Hash"))
                            (if (nen039-attr? e "Zegel" '(StringAttributeType)) '() '("no String Zegel (HMAC over the head)"))
                            (if (pair? w) (list (string-append (nen-roles-str (nen-append-map (lambda (r) (property r 'moduleRoles '())) w))
                                                               " may create, change or delete the head")) '())
                            (if (pair? (nen-filter (lambda (v) (nen039-retrieves-deep? v (qualified-name e) table 2)) verifiers)) '()
                                '("no [LOG-CHAIN-VERIFY] flow reads it")))))
             (if (null? reasons) '()
                 (list (nen-finding "NEN039" 'warning (qualified-name e)
                                    (string-append "log chain head incomplete: " (string-join reasons "; ") " (skill inzage-logging, step 4b)")
                                    "8.15/NEN 7513")))))
         heads))))
(define (nen039-writers e held)
  (nen-filter (lambda (rule) (and (pair? (nen-filter (lambda (r) (memq r held)) (property rule 'moduleRoles '())))
                                  (or (property rule 'allowCreate #f) (property rule 'allowDelete #f) (nen-rule-writes? rule))))
              (part e 'accessRules '())))
(define (nen039-retrieves? f ent) (pair? (nen-filter (lambda (s) (eq? (property s 'entity #f) ent)) (descendants f 'Microflows$DatabaseRetrieveSource))))
(define (nen039-retrieves-deep? f ent table depth)
  (or (nen039-retrieves? f ent)
      (and (> depth 0)
           (let loop ((cs (nen-flow-callees f)))
             (cond ((null? cs) #f)
                   ((and (car cs) (assq (car cs) table)) => (lambda (p) (or (nen039-retrieves-deep? (cdr p) ent table (- depth 1)) (loop (cdr cs)))))
                   (else (loop (cdr cs))))))))
(define (nen039-in-log-module? f)
  (let ((s (nen-str (qualified-name f))) (m (string-append nen-log-module ".")))
    (and (>= (string-length s) (string-length m)) (string=? (substring s 0 (string-length m)) m))))
;; (f), (g), (h), (i): retention keeps the chain verifiable and happens.
(define (nen039-retention-findings chains held table flows verifiers)
  (let* ((chain-names (map qualified-name chains))
         (checkpoints (nen-filter (lambda (e) (and (nen-has? (property e 'documentation "") nen039-checkpoint-marker) (nen-persistent? e)))
                                  (nen-app-entities)))
         (cp-names (map qualified-name checkpoints))
         (retention (nen-filter (lambda (f) (and (not (nen039-in-log-module? f))
                                                 (or (nen-has? (property f 'documentation "") nen039-retention-marker)
                                                     (and (nen039-retrieves? f nen039-event)
                                                          (pair? (descendants f 'Microflows$DeleteAction))))))
                                flows))
         (module-cleanup (nen-filter (lambda (c) (and (eq? (qualified-name c) 'NEN7513InzageLog.OpschonenAan)
                                                      (string=? (string-downcase (nen-str (property c 'defaultValue ""))) "true")))
                                     (if (memq (string->symbol nen-log-module) (nen-module-names))
                                         (documents 'Constant (string->symbol nen-log-module)) '()))))
    (append
     (if (pair? module-cleanup)
         (list (nen-finding "NEN039" 'error "NEN7513InzageLog.OpschonenAan"
                            "the module's own log clean-up is switched on: it deletes InzageEvents but not their seals, so the chain check reports tampering afterwards; keep it false in every environment and retain through a [LOG-RETENTION] flow (skill inzage-logging)"
                            "8.15/NEN 7513"))
         '())
     (if (and (pair? chains) (null? retention) (null? module-cleanup))
         (list (nen-finding "NEN039" 'warning (nen-str nen039-event)
                            "no [LOG-RETENTION] flow: the access log is never cleaned up, so it outlives the retention period in beleid/logcontrole.md (AVG storage limitation); build the chain-aware retention flow with a [LOG-CHAIN-CHECKPOINT] (skill inzage-logging, Retention)"
                            "8.15/NEN 7513"))
         '())
     (nen-append-map
      (lambda (f)
        (let ((reasons (append
                        (if (nen-has? (property f 'documentation "") nen039-retention-marker) '() '("not marked [LOG-RETENTION]"))
                        (if (pair? (nen-filter (lambda (s) (and (memq (property s 'entity #f) chain-names)
                                                                (pair? (nen-filter (lambda (r) (nen-has? (property r 'attribute "") ".volgnummer"))
                                                                                   (descendants s 'DomainModels$AttributeRef)))))
                                               (descendants f 'Microflows$DatabaseRetrieveSource)))
                            '() '("no retrieve of the seals sorted on Volgnummer (delete each seal with its event, oldest first)"))
                        (if (pair? (nen-filter (lambda (a) (memq (property a 'entity #f) cp-names)) (descendants f 'Microflows$CreateObjectAction)))
                            '() '("creates no [LOG-CHAIN-CHECKPOINT] record (Volgnummer and Hash of the last deleted seal)"))
                        (if (nen-calls-word? f '("hmac") table 2) '() '("no HMAC action (the checkpoint carries its own Zegel)")))))
          (if (null? reasons) '()
              (list (nen-finding "NEN039" 'error (qualified-name f)
                                 (string-append "log retention breaks the hash chain: " (string-join reasons "; ") " (skill inzage-logging, Retention)")
                                 "8.15/NEN 7513")))))
      retention)
     (if (null? retention) '()
         (if (null? checkpoints)
             (list (nen-finding "NEN039" 'error (nen-str nen039-event)
                                "log retention without a [LOG-CHAIN-CHECKPOINT] entity (Volgnummer, Hash, Zegel): after a clean-up the verification cannot start where the deleted seals ended (skill inzage-logging)"
                                "8.15/NEN 7513"))
             (nen-append-map
              (lambda (e)
                (let* ((w (nen039-writers e held))
                       (reasons (append
                                 (if (nen039-attr? e "Volgnummer" '(LongAttributeType IntegerAttributeType)) '() '("no Integer/Long Volgnummer"))
                                 (if (nen039-attr? e "Hash" '(StringAttributeType)) '() '("no String Hash"))
                                 (if (nen039-attr? e "Zegel" '(StringAttributeType)) '() '("no String Zegel (HMAC over the checkpoint)"))
                                 (if (pair? w) (list (string-append (nen-roles-str (nen-append-map (lambda (r) (property r 'moduleRoles '())) w))
                                                                    " may create, change or delete checkpoints")) '())
                                 (if (pair? (nen-filter (lambda (v) (nen039-retrieves-deep? v (qualified-name e) table 2)) verifiers)) '()
                                     '("no [LOG-CHAIN-VERIFY] flow reads the checkpoint (verification must start there)")))))
                  (if (null? reasons) '()
                      (list (nen-finding "NEN039" 'error (qualified-name e)
                                         (string-append "log chain checkpoint incomplete: " (string-join reasons "; ") " (skill inzage-logging)")
                                         "8.15/NEN 7513")))))
              checkpoints))))))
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
        (append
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
             chains))
        (if (null? chains) '() (nen039-retention-findings chains held table flows verifiers))
        (if (null? chains) '() (nen039-head-findings held table verifiers))))))
