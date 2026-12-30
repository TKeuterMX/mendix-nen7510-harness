;; NEN041 error - control 8.15 (logging), NEN 7513: a microflow that a user role may call, which gets patient data from
;; an external system (Call REST, a consumed REST operation, a web service or an XML/JSON import) and hands it to the
;; user as a [NEN7513] entity (returns it, or creates objects or lists of it), without logging the access itself or in a
;; sub-microflow it calls (up to 3 levels: a flow or action named like Inzage, NEN7513 or Log_, as for [DOSSIER-VIEW]).
;; Feedback balie-app (2026-12-30): an app that stores nothing and reads appointments live from the EPD into a
;; non-persistent entity had no finding at all: NEN012 and NEN009 only look at database and association retrieves, and
;; there is none. The user still sees who the patient is, so NEN 7513 asks for the same inzage record (Log_Inzage for a
;; dossier, Log_Zoekactie for a list or search, Log_Uitwisseling for an exchange; skill inzage-logging, "live source").
;; Fix: call the module's log flow in the data-source flow, after the call and before the result is returned.
;; CLI: allowedModuleRoles; Microflows$RestCallAction, RestOperationCallAction, WebServiceCallAction, ImportXmlAction;
;; microflowReturnType entity; Microflows$CreateObjectAction / CreateListAction entity.
(define nen041-external-types
  '(Microflows$RestCallAction Microflows$RestOperationCallAction Microflows$WebServiceCallAction Microflows$ImportXmlAction))
(define (nen041-external-here? flow)
  (let loop ((ts nen041-external-types))
    (cond ((null? ts) #f) ((pair? (descendants flow (car ts))) #t) (else (loop (cdr ts))))))
;; Does the flow, or a flow it calls (up to depth levels), call an external system?
(define (nen041-external? flow table depth)
  (or (nen041-external-here? flow)
      (and (> depth 0)
           (let loop ((cs (nen-flow-callees flow)))
             (cond ((null? cs) #f)
                   ((and (car cs) (assq (car cs) table)) => (lambda (p) (or (nen041-external? (cdr p) table (- depth 1)) (loop (cdr cs)))))
                   (else (loop (cdr cs))))))))
;; The [NEN7513] entities a flow returns or creates (objects or lists), by qualified name.
(define (nen041-dossier-out flow dossier)
  (nen-filter (lambda (n) (and n (nen-dossier-name? n dossier)))
              (append (list (nen-flow-returns flow))
                      (map (lambda (a) (property a 'entity #f)) (descendants flow 'Microflows$CreateObjectAction))
                      (map (lambda (a) (property a 'entity #f)) (descendants flow 'Microflows$CreateListAction)))))
(define (nen041)
  (let ((dossier (nen-dossier-names)) (table (nen-flow-table)))
    (nen-append-map
     (lambda (mf)
       (let ((out (and (pair? (property mf 'allowedModuleRoles '())) (nen041-dossier-out mf dossier))))
         (if (and (pair? out) (nen041-external? mf table 3)
                  (not (nen-calls-word? mf nen-btg-log-words table 3)) (not (nen-covered? mf table)))
             (list (nen-finding "NEN041" 'error (qualified-name mf)
                                (string-append "callable by " (nen-roles-str (property mf 'allowedModuleRoles '()))
                                               ", gets " (nen-str (car out))
                                               " from an external system and logs no inzage: call Log_Inzage, Log_Zoekactie or Log_Uitwisseling before it returns (skill inzage-logging, live source)")
                                "8.15"))
             '())))
     (nen-docs 'Microflow))))
