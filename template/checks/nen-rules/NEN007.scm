;; NEN007 error - control 8.26 (beveiligingseisen voor toepassingen): a published REST or OData service without
;; authentication, or with guest authentication. Anyone who finds the URL calls it.
;; CLI: the service's authenticationTypes property (Basic, Session, Custom/Microflow, Guest); left out means none.
;; Not service-view: it prints "(authentication)" for a REST service without authentication, but leaves the clause
;; out altogether for an OData service without authentication.
(define (nen007-types s)
  (map (lambda (t) (string-downcase (nen-str t))) (property s 'authenticationTypes '())))
(define (nen007)
  (nen-append-map
   (lambda (s)
     (let ((types (nen007-types s)))
       (cond ((null? types)
              (list (nen-finding "NEN007" 'error (qualified-name s) "published service without authentication" "8.26")))
             ((member "guest" types)
              (list (nen-finding "NEN007" 'error (qualified-name s) "published service allows guest (anonymous) calls" "8.26")))
             (else '()))))
   (append (nen-docs 'PublishedRestService) (nen-docs 'PublishedODataService2))))
