;; NEN018 error - control 8.3 / 8.26: a service entry point whose microflow retrieves [NEN7513] dossier data without
;; applyEntityAccess (itself or up to 3 levels of sub-microflows; database or association retrieves). Entry points: a
;; published REST operation, a published SOAP operation, an OData "call a microflow to read" and an OData published
;; microflow. The caller's roles do not limit the retrieve, so an external caller gets every dossier. NEN012 covers
;; microflows called through allowed roles; this rule covers the same bypass reached through a service.
;; Break-the-glass: an entry-point microflow marked [BREAK-THE-GLASS] that logs the access and takes a reason is
;; skipped (nen-btg-status in _lib.scm); marked without both, it is still reported here. An accepted [DOSSIER-VIEW]
;; flow (nen-view-status) is skipped the same way. An accepted marked flow that
;; the entry point calls covers its own sub-microflows (nen-bypass-find in _lib.scm).
;; CLI: Rest$PublishedRestServiceOperation.microflow, WebServices$PublishedOperation.microflow,
;; ODataPublish$CallMicroflowToRead.microflow, ODataPublish$PublishedMicroflow.microflow.
(define (nen018-entry-points)
  (append
   (nen-append-map (lambda (s) (map (lambda (o) (list s "REST operation" (property o 'microflow #f)))
                                    (descendants s 'Rest$PublishedRestServiceOperation)))
                   (nen-docs 'PublishedRestService))
   (nen-append-map (lambda (s) (map (lambda (o) (list s "SOAP operation" (property o 'microflow #f)))
                                    (descendants s 'WebServices$PublishedOperation)))
                   (nen-docs 'PublishedWebService))
   (nen-append-map (lambda (s) (append
                                (map (lambda (o) (list s "OData read microflow" (property o 'microflow #f)))
                                     (descendants s 'ODataPublish$CallMicroflowToRead))
                                (map (lambda (o) (list s "OData published microflow" (property o 'microflow #f)))
                                     (descendants s 'ODataPublish$PublishedMicroflow))))
                   (nen-docs 'PublishedODataService2))))
(define (nen018)
  (let ((dossier (nen-dossier-names)) (table (nen-flow-table)) (assocs (nen-association-table)))
    (if (null? dossier) '()
        (nen-append-map
         (lambda (ep)
           (let* ((mf (caddr ep)) (p (and mf (assq mf table)))
                  (hit (and p (not (nen-covered? (cdr p) table))
                            (nen-bypass-find (cdr p) dossier assocs table 3))))
             (if hit
                 (list (nen-finding "NEN018" 'error (nen-str mf)
                                    (string-append (cadr ep) " of " (nen-str (qualified-name (car ep)))
                                                   " retrieves dossier data without entity access"
                                                   (if (eq? hit mf) "" (string-append " in " (nen-str hit))))
                                    "8.3/8.26"))
                 '())))
         (nen018-entry-points)))))
