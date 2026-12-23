;; NEN016 error - NEN 7513 (logging inzage), control 8.15: a published OData entity set that exposes a [NEN7513]
;; dossier entity and reads it straight from the database (readMode is not "Call a microflow"). Then no microflow runs
;; on a read, so nobody logs which external caller read which dossier. Read through a microflow that applies entity
;; access and calls the inzage log (a flow named *Inzage* or *NEN7513*); a read microflow that logs nothing is flagged too.
;; CLI: (documents 'PublishedODataService2), entitySets, entityType -> entity, readMode (ODataPublish$CallMicroflowToRead).
(define nen016-words '("inzage" "nen7513"))
(define (nen016)
  (let ((dossier (nen-dossier-names)) (table (nen-flow-table)))
    (if (null? dossier) '()
        (nen-append-map
         (lambda (svc)
           (nen-append-map
            (lambda (es)
              (let* ((et (property es 'entityType #f))
                     (ent (and et (property et 'entity #f)))
                     (rm (property es 'readMode #f))
                     (mf (and rm (is-a? rm 'ODataPublish$CallMicroflowToRead) (property rm 'microflow #f)))
                     (p (and mf (assq mf table))))
                (cond ((not (and ent (nen-dossier-name? ent dossier))) '())
                      ((not mf)
                       (list (nen-finding "NEN016" 'error (qualified-name svc)
                                          (string-append "entity set " (nen-str (property es 'exposedName ""))
                                                         " exposes dossier entity " (nen-str ent)
                                                         " straight from the database: read it through a microflow that logs the inzage")
                                          "8.15/NEN 7513")))
                      ((and p (not (nen-calls-word? (cdr p) nen016-words table 3)))
                       (list (nen-finding "NEN016" 'error (qualified-name svc)
                                          (string-append "read microflow " (nen-str mf) " of entity set "
                                                         (nen-str (property es 'exposedName ""))
                                                         " logs no inzage (call a flow named *Inzage* or *NEN7513*)")
                                          "8.15/NEN 7513")))
                      (else '()))))
            (part (element svc 2) 'entitySets '())))
         (nen-docs 'PublishedODataService2)))))
