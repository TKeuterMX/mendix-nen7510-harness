;; Shared helpers for the NEN 7510 / NEN 7513 rules. check.sh puts this file, the rule files and a driver into one
;; read-only script run (the run never calls (save!)). Every rule is a procedure without arguments that returns a list
;; of finding strings made with nen-finding: "CODE|severity|Module.Document|message|control".
;; Scope: the app's own modules. Marketplace modules (fromAppStore) and System are skipped: you do not own their code.
;; Exception: the module NEN7513InzageLog is always in scope, also when it comes from the Marketplace, because it holds the
;; NEN 7513 log itself (who may change the log is NEN026).
;; A dossier entity (holds patient data, NEN 7513 logging applies) has the text [NEN7513] in its documentation.

(define (nen-str x)
  (cond ((string? x) x) ((symbol? x) (symbol->string x)) ((not x) "") (else (datum->string x))))

(define (nen-has? text sub)
  (if (string-contains (string-downcase (nen-str text)) (string-downcase sub)) #t #f))

(define (nen-any-word? text words)
  (let loop ((ws words))
    (cond ((null? ws) #f) ((nen-has? text (car ws)) #t) (else (loop (cdr ws))))))

(define (nen-finding code severity doc message control)
  (string-append code "|" (nen-str severity) "|" (nen-str doc) "|" message "|" control))

(define (nen-filter keep? xs)
  (cond ((null? xs) '()) ((keep? (car xs)) (cons (car xs) (nen-filter keep? (cdr xs)))) (else (nen-filter keep? (cdr xs)))))

(define (nen-append-map f xs) (apply append (map f xs)))

(define nen-log-module "NEN7513InzageLog")

(define (nen-log-module? m) (string=? (nen-str (property m 'name)) nen-log-module))

(define (nen-app-modules)
  (nen-filter (lambda (m) (or (nen-log-module? m)
                              (and (not (property m 'fromAppStore #f))
                                   (not (string=? (nen-str (property m 'name)) "System")))))
              (modules)))

;; Does an access rule give read access (default member rights or any member access not None)?
(define (nen-rule-reads? rule)
  (or (not (memq (property rule 'defaultMemberAccessRights 'None) '(None none)))
      (let loop ((ms (part rule 'memberAccesses '())))
        (cond ((null? ms) #f)
              ((memq (property (car ms) 'accessRights 'None) '(None none)) (loop (cdr ms)))
              (else #t)))))

;; Does an access rule give write access (default member rights or any member access ReadWrite)?
(define (nen-rule-writes? rule)
  (or (memq (property rule 'defaultMemberAccessRights 'None) '(ReadWrite readwrite read-write))
      (let loop ((ms (part rule 'memberAccesses '())))
        (cond ((null? ms) #f)
              ((memq (property (car ms) 'accessRights 'None) '(ReadWrite readwrite read-write)) #t)
              (else (loop (cdr ms)))))))

(define (nen-roles-str roles) (string-join (map nen-str roles) ", "))

;; The module roles every user role holds, as a list of symbols.
(define (nen-user-role-module-roles)
  (nen-append-map (lambda (ur) (property ur 'moduleRoles '()))
                  (part (element (car (documents 'ProjectSecurity)) 1) 'userRoles '())))

;; Entities of an association (parent and child), as qualified-name symbols; table from nen-association-table.
(define (nen-association-table)
  (nen-append-map
   (lambda (m)
     (let ((dm (property m 'domainModel)))
       (map (lambda (a) (cons (qualified-name a)
                              (list (let ((p (property a 'parent #f))) (and p (qualified-name p)))
                                    (let ((c (property a 'child #f))) (if (ref? c) (qualified-name c) c)))))
            (append (part dm 'associations '()) (part dm 'crossAssociations '())))))
   (nen-app-modules)))

;; The flow a page's microflow source (microflowSettings -> microflow) or nanoflow source (nanoflow, directly) names.
(define (nen-flow-of-source src)
  (let ((ms (property src 'microflowSettings #f)) (nf (property src 'nanoflow #f)))
    (cond (ms (property ms 'microflow #f)) (nf nf) (else #f))))

(define (nen-module-names) (map (lambda (m) (string->symbol (nen-str (property m 'name)))) (nen-app-modules)))

(define (nen-entities-of m) (part (property m 'domainModel) 'entities '()))

(define (nen-app-entities) (nen-append-map nen-entities-of (nen-app-modules)))

(define (nen-dossier? e) (nen-has? (property e 'documentation "") "[NEN7513]"))

;; Qualified names (symbols) of every dossier entity in the app's modules.
(define (nen-dossier-names)
  (map qualified-name (nen-filter nen-dossier? (nen-app-entities))))
;; The persistent ones: the set checks/dossier-entities.txt must equal (NEN013, "#dossier|..."). A non-persistent
;; [NEN7513] entity (a [DOSSIER-VIEW] copy, an input form) inherits the classification of the data it carries, so a
;; person does not classify it; the dossier rules still apply to it. (persistence test: nen-persistent?, below)
(define (nen-dossier-persistent-names)
  (map qualified-name (nen-filter (lambda (e) (and (nen-dossier? e) (nen-persistent? e))) (nen-app-entities))))

(define (nen-dossier-name? name names) (if (memq name names) #t #f))

(define (nen-docs type) (nen-append-map (lambda (mn) (documents type mn)) (nen-module-names)))

;; The entity a microflow or nanoflow returns (object or list), or #f.
(define (nen-flow-returns flow)
  (let ((rt (property flow 'microflowReturnType #f)))
    (and rt (property rt 'entity #f))))

;; Names of the microflows, nanoflows, Java and JavaScript actions a flow calls directly.
(define (nen-flow-callees flow)
  (append
   (map (lambda (a) (property (property a 'microflowCall) 'microflow #f)) (descendants flow 'Microflows$MicroflowCallAction))
   (map (lambda (a) (property (property a 'nanoflowCall) 'nanoflow #f)) (descendants flow 'Microflows$NanoflowCallAction))
   (map (lambda (a) (property a 'javaAction #f)) (descendants flow 'Microflows$JavaActionCallAction))
   (map (lambda (a) (property a 'javaScriptAction #f)) (descendants flow 'Microflows$JavaScriptActionCallAction))))

;; Every microflow and nanoflow of the app's modules as (qualified-name . reference) pairs; look up with assq.
(define (nen-flow-table)
  (map (lambda (f) (cons (qualified-name f) f)) (append (nen-docs 'Microflow) (nen-docs 'Nanoflow))))

;; Does the flow, or a flow of the app it calls (up to depth levels deep), call something whose name holds a word?
(define (nen-calls-word? flow words table depth)
  (let loop ((callees (nen-flow-callees flow)))
    (cond ((null? callees) #f)
          ((and (car callees) (nen-any-word? (car callees) words)) #t)
          ((and (> depth 0) (car callees) (assq (car callees) table))
           => (lambda (p) (or (nen-calls-word? (cdr p) words table (- depth 1)) (loop (cdr callees)))))
          (else (loop (cdr callees))))))

;; Does a microflow, without applyEntityAccess, retrieve a dossier entity: from the database, or over an association
;; with a dossier entity at either end (conservative: the start object's side is not resolved)?
(define (nen-bypass? flow dossier assocs)
  (and (not (property flow 'applyEntityAccess #f))
       (or (let loop ((srcs (descendants flow 'Microflows$DatabaseRetrieveSource)))
             (cond ((null? srcs) #f)
                   ((nen-dossier-name? (property (car srcs) 'entity #f) dossier) #t)
                   (else (loop (cdr srcs)))))
           (let loop ((srcs (descendants flow 'Microflows$AssociationRetrieveSource)))
             (cond ((null? srcs) #f)
                   ((let ((ends (assq (property (car srcs) 'association #f) assocs)))
                      (and ends (or (nen-dossier-name? (cadr ends) dossier) (nen-dossier-name? (caddr ends) dossier))))
                    #t)
                   (else (loop (cdr srcs))))))))

;; Name of the first flow, from flow down to depth levels of calls, that bypasses entity access on dossier data, or #f.
;; Coverage: the search does not enter a called flow that is an accepted [BREAK-THE-GLASS] flow (nen-btg-status) or an
;; accepted [DOSSIER-VIEW] flow (nen-view-status): that flow and the sub-microflows it calls are covered by its marker.
;; Coverage follows the call path only: a helper reached from an unmarked flow without passing the marked flow is still
;; a bypass, and a helper that a user role may call (allowedModuleRoles) is checked on its own by NEN012.
(define (nen-bypass-find flow dossier assocs table depth)
  (if (nen-bypass? flow dossier assocs)
      (qualified-name flow)
      (if (= depth 0) #f
          (let loop ((cs (nen-flow-callees flow)))
            (cond ((null? cs) #f)
                  ((and (car cs) (assq (car cs) table))
                   => (lambda (p) (or (and (not (nen-covered? (cdr p) table))
                                           (nen-bypass-find (cdr p) dossier assocs table (- depth 1)))
                                      (loop (cdr cs)))))
                  (else (loop (cdr cs))))))))

;; The database/XPath data sources below an element: list view, Data grid 2 and reference selector sources
;; (Pages$XPathSourceBase) and the classic data grid's Pages$GridXPathSource, which is not a subtype of it.
(define (nen-xpath-sources el)
  (append (descendants el 'Pages$XPathSourceBase) (descendants el 'Pages$GridXPathSource)))

;; Break-the-glass (emergency access, skill break-the-glass). The microflow that grants emergency access must find a
;; patient WITHOUT a treatment relationship, so it reads dossier data without entity access: exactly what NEN012/NEN018
;; forbid. The escape is narrow and auditable: [BREAK-THE-GLASS] in the microflow's documentation, and the rules accept
;; the marker only when the flow (a) logs the access (calls a flow or action named like Inzage, NEN7513 or Log_, itself
;; or up to 3 levels down, as NEN010 detects it) and (b) takes a reason (a parameter or variable named like reden,
;; reason or toelichting). A marker without both stays an NEN012 error; NEN027 lists every marked flow for review.
(define nen-btg-marker "[BREAK-THE-GLASS]")
(define nen-btg-log-words '("inzage" "nen7513" "log_"))
(define nen-btg-reason-words '("reden" "reason" "toelichting"))

(define (nen-btg-marked? flow) (nen-has? (property flow 'documentation "") nen-btg-marker))

;; Names of a flow's parameters and created variables.
(define (nen-flow-variable-names flow)
  (append (map (lambda (p) (property p 'name "")) (descendants flow 'Microflows$MicroflowParameterObject))
          (map (lambda (v) (property v 'variableName "")) (descendants flow 'Microflows$CreateVariableAction))))

;; Does a marked flow meet both conditions (logs the access, takes a reason)?
(define (nen-btg-ok? flow table)
  (and (nen-calls-word? flow nen-btg-log-words table 3)
       (let loop ((ns (nen-flow-variable-names flow)))
         (cond ((null? ns) #f) ((nen-any-word? (car ns) nen-btg-reason-words) #t) (else (loop (cdr ns)))))))

;; 'accepted (marked and both conditions met), 'bad (marked without them) or #f (not marked).
(define (nen-btg-status flow table)
  (cond ((not (nen-btg-marked? flow)) #f) ((nen-btg-ok? flow table) 'accepted) (else 'bad)))
;; An entity is persistent unless its generalization part says non-persistable (same test as NEN026).
(define (nen-persistent? e)
  (let ((g (property e 'generalization #f))) (not (and g (not (property g 'persistable #t))))))

;; Patient identity entity: [PATIENT-IDENTITY] next to [NEN7513] in the documentation. It holds only who the patient is
;; (name, BSN, date of birth), so a role may read it under a treatment-relation XPath (NEN002/NEN015); dossier content
;; may not be readable at all (NEN033). check.sh prints the marked set ("#identity|...") and report.py compares it with
;; the lines "<Entity> identity" in checks/dossier-entities.txt (NEN013), so only a person can mark an entity identity.
(define nen-identity-marker "[PATIENT-IDENTITY]")
(define (nen-identity? e) (nen-has? (property e 'documentation "") nen-identity-marker))
(define (nen-identity-names) (map qualified-name (nen-filter nen-identity? (nen-app-entities))))

;; Dossier view flow (skill inzage-logging): dossier content entities give user roles no read access, so a page shows
;; non-persistent copies built by a data-source microflow. That flow re-reads the patient WITH entity access (the
;; treatment relation or emergency access decides), logs the inzage, and calls a non-callable sub-microflow that reads
;; the content without entity access and copies it. [DOSSIER-VIEW] in its documentation makes NEN012/NEN018 accept that
;; sub-microflow, but only when the marked flow (a) applies entity access, (b) logs (as break-the-glass: a flow or action
;; named like Inzage, NEN7513 or Log_, up to 3 levels down) and (c) returns a non-persistent entity or list. Marked
;; without all three, NEN012 reports it.
(define nen-view-marker "[DOSSIER-VIEW]")
(define (nen-view-marked? flow) (nen-has? (property flow 'documentation "") nen-view-marker))
(define nen-entity-cache #f)
(define (nen-entity-table)
  (if (not nen-entity-cache)
      (set! nen-entity-cache (map (lambda (e) (cons (qualified-name e) e)) (nen-app-entities))))
  nen-entity-cache)
(define (nen-view-ok? flow table)
  (and (property flow 'applyEntityAccess #f)
       (nen-calls-word? flow nen-btg-log-words table 3)
       (let* ((r (nen-flow-returns flow)) (p (and r (assq r (nen-entity-table)))))
         (and p (not (nen-persistent? (cdr p)))))))
(define (nen-view-status flow table)
  (cond ((not (nen-view-marked? flow)) #f) ((nen-view-ok? flow table) 'accepted) (else 'bad)))
;; Is a flow an accepted break-the-glass or dossier view flow (it covers the sub-microflows it calls)?
(define (nen-covered? flow table)
  (or (eq? (nen-btg-status flow table) 'accepted) (eq? (nen-view-status flow table) 'accepted)))

;; Clinical roles (NEN024, NEN037): a module role is clinical when an access rule on a dossier entity ([NEN7513]) gives
;; it read access; a user role is clinical when it holds a clinical module role.
(define (nen-clinical-module-roles)
  (nen-append-map (lambda (e) (nen-append-map (lambda (r) (if (nen-rule-reads? r) (property r 'moduleRoles '()) '()))
                                              (part e 'accessRules '())))
                  (nen-filter nen-dossier? (nen-app-entities))))
(define (nen-clinical-user-role? ur clinical-mrs)
  (pair? (nen-filter (lambda (r) (memq r clinical-mrs)) (property ur 'moduleRoles '()))))

;; Flow graph (NEN043, NEN044): the steps of a microflow or nanoflow and the sequence flows between them (error handler
;; flows included). References compare with equal?. A loop gets an edge to each first step of its body (a body step
;; without an incoming flow) and each last body step (no outgoing flow) an edge back to the loop, so a path can enter,
;; repeat and leave a loop. Graph: a list of (node . successors).
(define (nen-graph flow)
  (let* ((flows (descendants flow 'Microflows$SequenceFlow))
         (edges (map (lambda (f) (cons (property f 'origin #f) (property f 'destination #f))) flows))
         (has-in? (lambda (n) (let loop ((es edges)) (cond ((null? es) #f) ((equal? (cdar es) n) #t) (else (loop (cdr es)))))))
         (has-out? (lambda (n) (let loop ((es edges)) (cond ((null? es) #f) ((equal? (caar es) n) #t) (else (loop (cdr es)))))))
         (loop-edges
          (nen-append-map
           (lambda (lp)
             (let ((body (part (property lp 'objectCollection) 'objects '())))
               (append (map (lambda (b) (cons lp b)) (nen-filter (lambda (b) (not (has-in? b))) body))
                       (map (lambda (b) (cons b lp)) (nen-filter (lambda (b) (not (has-out? b))) body)))))
           (descendants flow 'Microflows$LoopedActivity)))
         (all (append edges loop-edges)))
    (lambda (n) (map cdr (nen-filter (lambda (e) (equal? (car e) n)) all)))))
;; The nodes reachable from the nodes in from (themselves included), never passing through a node for which blocked?
;; holds (a blocked node is reached but not left).
(define (nen-reach succ from blocked?)
  (let loop ((todo from) (seen '()))
    (cond ((null? todo) seen)
          ((member (car todo) seen) (loop (cdr todo) seen))
          ((blocked? (car todo)) (loop (cdr todo) (cons (car todo) seen)))
          (else (loop (append (succ (car todo)) (cdr todo)) (cons (car todo) seen))))))
;; The action activities of a flow whose action satisfies keep?, as (activity . action) pairs.
(define (nen-activities flow keep?)
  (nen-filter (lambda (p) (and (cdr p) (keep? (cdr p))))
              (map (lambda (a) (cons a (property a 'action #f))) (descendants flow 'Microflows$ActionActivity))))
;; Is x of the model type (a qualified type symbol such as Microflows$RestCallAction)? Compares the printed reference.
(define (nen-type? x type)
  (let ((s (nen-str x)) (t (string-append "#<ref " (nen-str type))))
    (if (or (string-contains s (string-append t " ")) (string-contains s (string-append t ">"))) #t #f)))
