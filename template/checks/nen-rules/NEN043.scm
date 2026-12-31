;; NEN043 error - control 8.15 (logging), NEN 7513: a microflow or nanoflow that handles patient data and changes
;; something in another system (Call REST with POST, PUT, PATCH or DELETE; a consumed REST operation with such a method;
;; any web service call) must call NEN7513InzageLog.Log_Opdracht on every path to that call, and Log_Uitkomst after it
;; (on a path from the call, the error handler included).
;; Feedback balie-app (2026-12-30): a microflow is one transaction, so a log line written before the call is committed
;; only after the answer; when the app stops in between, the EPD changed without a trace. Log_Opdracht commits an
;; "opdracht" event in its own transaction and fails closed; Log_Uitkomst records Uitgevoerd, Geweigerd or Onbekend
;; (skill inzage-logging, step 10).
;; Patient data: the flow has a parameter, a created object or list, a database retrieve or a return of a [NEN7513]
;; entity, or calls the inzage log at all (a flow or action named like Inzage, NEN7513 or Log_, up to 3 levels).
;; checks/dossier-entities.txt is not read here: NEN013 makes it equal the [NEN7513] set.
;; Order: a real path check on the flow graph (nen-graph, sequence flows, error handler flows and loops). The call is
;; reported when the start event reaches it without passing a Log_Opdracht step, or when no Log_Uitkomst step is
;; reachable from it. A step counts as Log_Opdracht or Log_Uitkomst when it calls a flow of that name, or a flow of the
;; app that calls it (up to 2 levels down).
;; Limits: only the flow that holds the call is checked; a sub-microflow without patient data whose caller logs is not
;; seen, and a caller that logs around a sub-microflow holding the call is not credited. Parameters of a consumed REST
;; operation are not read: the HTTP method decides. An accepted [BREAK-THE-GLASS] or [DOSSIER-VIEW] flow is skipped.
;; CLI: Microflows$RestCallAction httpConfiguration -> newHttpMethod (Get Post Put Patch Delete Head Options, default
;; Post; not httpMethod); Microflows$RestOperationCallAction operation -> Rest$RestOperation method -> httpMethod;
;; Microflows$WebServiceCallAction; Microflows$SequenceFlow origin/destination (references, compare with equal?).
(define nen043-changing '(Post Put Patch Delete))
(define nen043-op-cache #f)
(define (nen043-op-methods)
  (if (not nen043-op-cache)
      (set! nen043-op-cache
            (nen-append-map (lambda (s) (map (lambda (o) (cons (qualified-name o) (property (property o 'method) 'httpMethod 'Get)))
                                             (part s 'operations '())))
                            (nen-docs 'ConsumedRestService))))
  nen043-op-cache)
;; What a changing call action is, as a short text for the message, or #f.
(define (nen043-change-kind a)
  (cond ((nen-type? a 'Microflows$RestCallAction)
         (let ((m (property (property a 'httpConfiguration) 'newHttpMethod 'Post)))
           (and (memq m nen043-changing) (string-append "Call REST " (string-upcase (nen-str m))))))
        ((nen-type? a 'Microflows$RestOperationCallAction)
         (let* ((op (property a 'operation #f)) (p (and op (assq op (nen043-op-methods)))))
           (and p (memq (cdr p) nen043-changing)
                (string-append (nen-str op) " (" (string-upcase (nen-str (cdr p))) ")"))))
        ((nen-type? a 'Microflows$WebServiceCallAction) "a web service call")
        (else #f)))
(define (nen043-calls? a word table)
  (and (nen-type? a 'Microflows$MicroflowCallAction)
       (let ((callee (property (property a 'microflowCall) 'microflow #f)))
         (and callee
              (or (nen-has? callee word)
                  (let ((p (assq callee table))) (and p (nen-calls-word? (cdr p) (list word) table 2))))))))
(define (nen043-patient? flow dossier table)
  (or (pair? (nen-filter (lambda (n) (and n (nen-dossier-name? n dossier)))
                         (append (list (nen-flow-returns flow))
                                 (map (lambda (p) (let ((t (property p 'variableType #f))) (and t (property t 'entity #f))))
                                      (descendants flow 'Microflows$MicroflowParameterObject))
                                 (map (lambda (a) (property a 'entity #f)) (descendants flow 'Microflows$CreateObjectAction))
                                 (map (lambda (a) (property a 'entity #f)) (descendants flow 'Microflows$CreateListAction))
                                 (map (lambda (s) (property s 'entity #f)) (descendants flow 'Microflows$DatabaseRetrieveSource)))))
      (nen-calls-word? flow nen-btg-log-words table 3)))
(define (nen043-flow flow dossier table)
  (let ((calls (nen-activities flow nen043-change-kind)))
    (if (or (null? calls) (not (nen043-patient? flow dossier table)) (nen-covered? flow table))
        '()
        (let* ((succ (nen-graph flow))
               (opdracht (map car (nen-activities flow (lambda (a) (nen043-calls? a "log_opdracht" table)))))
               (uitkomst (map car (nen-activities flow (lambda (a) (nen043-calls? a "log_uitkomst" table)))))
               (from-start (nen-reach succ (descendants flow 'Microflows$StartEvent) (lambda (n) (member n opdracht))))
               (bad (nen-filter
                     (lambda (c)
                       (let ((before (not (member (car c) from-start)))
                             (after (pair? (nen-filter (lambda (n) (member n uitkomst)) (nen-reach succ (succ (car c)) (lambda (n) #f))))))
                         (not (and before after))))
                     calls)))
          (if (null? bad) '()
              (let* ((c (car bad))
                     (before (not (member (car c) from-start)))
                     (missing (cond ((and (not before) (null? opdracht)) "calls no Log_Opdracht")
                                    ((not before) "reaches it on a path without Log_Opdracht")
                                    (else "logs no Log_Uitkomst after it or in its error handler"))))
                (list (nen-finding "NEN043" 'error (qualified-name flow)
                                   (string-append "changes another system (" (nen043-change-kind (cdr c)) ") with patient data and "
                                                  missing ": call NEN7513InzageLog.Log_Opdracht before the call (own transaction) and Log_Uitkomst after it and in its error handler (skill inzage-logging, step 10)")
                                   "8.15"))))))))
(define (nen043)
  (let ((dossier (nen-dossier-names)) (table (nen-flow-table)))
    (nen-append-map (lambda (f) (nen043-flow f dossier table)) (append (nen-docs 'Microflow) (nen-docs 'Nanoflow)))))
