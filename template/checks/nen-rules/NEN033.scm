;; NEN033 error - control 8.3 / NEN 7513 (8.15): a persistent [NEN7513] dossier CONTENT entity that a module role held by
;; a user role can read, with or without an XPath constraint. Strict mode refuses XPath retrieves from the client, but
;; not reads by object id: a user reads every object the rule admits from the browser console (mx.data.get with a guid,
;; or the /xas/ action retrieve_by_ids), and no page microflow runs, so no inzage event is written. Found by the proof's
;; data-API test (J1b.36) on all three gold apps, December 2026. The only design that passed: content entities give user
;; roles no access rule at all (a rule without rights is refused, CE0004; NEN001 skips these); pages show non-persistent copies
;; built by a [DOSSIER-VIEW] data-source microflow that re-reads the patient with entity access, logs the inzage and
;; copies the content in a non-callable sub-microflow (skill inzage-logging; NEN012 accepts the marked flow).
;; Skipped: non-persistent entities (no rows to read by id; nen-persistent?) and the patient identity entity, marked
;; [PATIENT-IDENTITY] (name, BSN, date of birth: readable under a treatment-relation XPath, NEN002/NEN015). The proof
;; judged an identity-only read fine. Only a person can mark an entity identity: report.py compares the marked set with
;; the "<Entity> identity" lines of checks/dossier-entities.txt (NEN013). An identity entity with an attribute named like
;; content (diagnose, notitie, uitslag, medicatie, ...) is reported here too.
;; Design choice: a new rule, not a tighter NEN002. Alternative weighed: NEN002 flagging every read rule on dossier
;; entities. Rejected because NEN002 must keep applying to the identity entity (no read rule without XPath), and the two
;; findings need different fixes (add an XPath vs remove read access and use a view entity).
;; CLI: (part entity 'accessRules), nen-rule-reads?, moduleRoles of the rule vs nen-user-role-module-roles.
(define nen033-content-words
  '("diagnose" "diagnosis" "notitie" "note" "uitslag" "result" "medicatie" "medication" "verslag" "report" "klacht"
    "anamnese" "behandelplan" "opmerking"))
(define (nen033)
  (let ((held (map nen-str (nen-user-role-module-roles))))
    (nen-append-map
     (lambda (e)
       (if (nen-identity? e)
           (let ((hits (nen-filter (lambda (a) (nen-any-word? (property a 'name) nen033-content-words))
                                   (part e 'attributes '()))))
             (if (pair? hits)
                 (list (nen-finding "NEN033" 'error (qualified-name e)
                                    (string-append "marked [PATIENT-IDENTITY] but holds dossier content ("
                                                   (string-join (map (lambda (a) (nen-str (property a 'name))) hits) ", ")
                                                   "): move it to a content entity without read access")
                                    "8.3/NEN 7513"))
                 '()))
           (let ((readers (nen-append-map
                           (lambda (rule)
                             (if (nen-rule-reads? rule)
                                 (nen-filter (lambda (r) (member (nen-str r) held)) (property rule 'moduleRoles '()))
                                 '()))
                           (part e 'accessRules '()))))
             (if (pair? readers)
                 (list (nen-finding "NEN033" 'error (qualified-name e)
                                    (string-append "dossier content readable by " (nen-roles-str readers)
                                                   ": the client reads it by id (mx.data.get) without an inzage event,"
                                                   " also under an XPath; give user roles no read access and show"
                                                   " non-persistent copies from a [DOSSIER-VIEW] microflow (an"
                                                   " identity-only entity gets [PATIENT-IDENTITY], decided by a person)")
                                    "8.3/NEN 7513"))
                 '()))))
     (nen-filter (lambda (e) (and (nen-dossier? e) (nen-persistent? e))) (nen-app-entities)))))
