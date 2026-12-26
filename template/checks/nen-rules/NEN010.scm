;; NEN010 error - NEN 7513 (logging inzage), control 8.15: a data source that shows a [NEN7513] dossier entity must be
;; a MICROFLOW that logs the inzage, without failing open. Three findings:
;; - a nanoflow data source returns dossier data: it runs in the browser, so the client can skip the log call;
;; - a microflow data source returns dossier data but calls nothing named like Inzage or NEN7513 (itself or up to 3
;;   levels down): the read is not logged. Convention: call the logging module's SUB/action with Inzage or NEN7513 in
;;   its name;
;; - the call to that log flow or action has error handling Continue or CustomWithoutRollBack: when logging fails the
;;   user still sees the dossier (fail-open). Keep Rollback/Abort (or Custom that ends in an error), so no log, no data.
;; Not a read: a flow that only creates a new non-persistent object (an empty input form, for example an emergency-access
;; request where the user types a BSN). It has no entity parameter, and it and the app flows it calls (up to 3 levels)
;; use only create/change object, variable and list actions, log messages and calls to such flows: no retrieve, no
;; Java/JavaScript action, no integration call. So no dossier data can reach the object. Anything else is still checked.
;; CLI: (descendants page 'Pages$MicroflowSource / 'Pages$NanoflowSource), microflowReturnType, call actions with
;; errorHandlingType, (element-type action) of each Microflows$ActionActivity, Microflows$MicroflowParameterObject.
(define nen010-words '("inzage" "nen7513"))
(define (nen010-callee a)
  (cond ((is-a? a 'Microflows$MicroflowCallAction) (property (property a 'microflowCall) 'microflow #f))
        ((is-a? a 'Microflows$JavaActionCallAction) (property a 'javaAction #f))
        (else #f)))
;; The log call actions (callee named like a log word) in flow and the app flows it calls, up to depth levels.
(define (nen010-log-calls flow table depth)
  (let ((acts (append (descendants flow 'Microflows$MicroflowCallAction) (descendants flow 'Microflows$JavaActionCallAction))))
    (append
     (nen-filter (lambda (a) (let ((c (nen010-callee a))) (and c (nen-any-word? c nen010-words)))) acts)
     (if (= depth 0) '()
         (nen-append-map (lambda (a) (let* ((c (nen010-callee a)) (p (and c (not (nen-any-word? c nen010-words)) (assq c table))))
                                       (if p (nen010-log-calls (cdr p) table (- depth 1)) '())))
                         acts)))))
;; Only creates new objects: the action types below, calls only to app flows that are themselves create-only.
(define nen010-create-only-actions
  '(CreateObjectAction ChangeObjectAction CreateVariableAction ChangeVariableAction CreateListAction ChangeListAction
    LogMessageAction MicroflowCallAction))
(define (nen010-create-only-tree? flow table depth)
  (let loop ((acts (map (lambda (a) (property a 'action #f)) (descendants flow 'Microflows$ActionActivity))))
    (cond ((null? acts) #t)
          ((not (car acts)) (loop (cdr acts)))
          ((not (memq (element-type (car acts)) nen010-create-only-actions)) #f)
          ((eq? (element-type (car acts)) 'MicroflowCallAction)
           (let ((p (assq (nen010-callee (car acts)) table)))
             (and p (> depth 0) (nen010-create-only-tree? (cdr p) table (- depth 1)) (loop (cdr acts)))))
          (else (loop (cdr acts))))))
(define (nen010-entity-param? flow)
  (let loop ((ps (descendants flow 'Microflows$MicroflowParameterObject)))
    (cond ((null? ps) #f)
          ((let ((t (property (car ps) 'variableType #f))) (and t (property t 'entity #f))) #t)
          (else (loop (cdr ps))))))
(define (nen010-new-object-only? flow ent table)
  (let ((e (assq ent (nen-entity-table))))
    (and e (not (nen-persistent? (cdr e))) (not (nen010-entity-param? flow))
         (nen010-create-only-tree? flow table 3))))
(define (nen010-check pg src table dossier)
  (let* ((name (nen-flow-of-source src)) (p (and name (assq name table)))
         (ent (and p (nen-flow-returns (cdr p)))))
    (cond ((not (and ent (nen-dossier-name? ent dossier))) '())
          ((nen010-new-object-only? (cdr p) ent table) '())
          ((is-a? src 'Pages$NanoflowSource)
           (list (nen-finding "NEN010" 'error (qualified-name pg)
                              (string-append "nanoflow data source " (nen-str name) " returns dossier entity " (nen-str ent)
                                             ": a nanoflow runs in the browser and can skip the log; use a microflow that logs the inzage")
                              "8.15/NEN 7513")))
          (else
           (let ((logs (nen010-log-calls (cdr p) table 3)))
             (cond ((null? logs)
                    (list (nen-finding "NEN010" 'error (qualified-name pg)
                                       (string-append "data source " (nen-str name)
                                                      " returns dossier data but logs no inzage (call a flow named *Inzage* or *NEN7513*)")
                                       "8.15/NEN 7513")))
                   ((pair? (nen-filter (lambda (a) (memq (property a 'errorHandlingType 'Rollback) '(Continue CustomWithoutRollBack))) logs))
                    (list (nen-finding "NEN010" 'error (qualified-name pg)
                                       (string-append "data source " (nen-str name)
                                                      " calls the inzage log with error handling Continue or CustomWithoutRollBack: when logging fails the dossier is still shown (fail-open)")
                                       "8.15/NEN 7513")))
                   (else '())))))))
(define (nen010)
  (let ((dossier (nen-dossier-names)) (table (nen-flow-table)))
    (if (null? dossier) '()
        (nen-append-map
         (lambda (pg)
           (nen-append-map (lambda (src) (nen010-check pg src table dossier))
                           (append (descendants pg 'Pages$MicroflowSource) (descendants pg 'Pages$NanoflowSource))))
         (append (nen-docs 'Page) (nen-docs 'Snippet))))))
