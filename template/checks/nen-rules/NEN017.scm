;; NEN017 error - control 8.26 (beveiligingseisen voor toepassingen) / 8.5: a published SOAP web service without
;; authentication (header authentication None). Anyone who can reach the URL calls its operations. Use username and
;; password or a custom authentication microflow, and give the operations' microflows the least roles.
;; CLI: (documents 'PublishedWebService), versionedServices -> WebServices$VersionedService headerAuthentication.
(define (nen017)
  (nen-append-map
   (lambda (svc)
     (nen-append-map
      (lambda (v)
        (if (memq (property v 'headerAuthentication 'None) '(None none))
            (list (nen-finding "NEN017" 'error (qualified-name svc)
                               "published web service (SOAP) without authentication: anyone who reaches the URL calls it"
                               "8.26"))
            '()))
      (descendants svc 'WebServices$VersionedService)))
   (nen-docs 'PublishedWebService)))
