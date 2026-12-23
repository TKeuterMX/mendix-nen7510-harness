;; NEN009 error - NEN 7513 (logging inzage), control 8.15: a page or snippet that shows a [NEN7513] dossier entity
;; through a database/XPath data source. The client fetches the rows directly, so no microflow runs and nobody can log
;; who looked at which dossier. Show dossier data through a microflow data source that logs the inzage (not a nanoflow: it runs in the
;; browser, so the client can skip the log call; see NEN010).
;; CLI: (descendants page 'Pages$XPathSourceBase) covers list view, Data grid 2 (custom widget) and reference selector
;; sources; the classic data grid's Pages$GridXPathSource is not a subtype and is added (nen-xpath-sources). The
;; entity sits in entityRef.
(define (nen009)
  (let ((dossier (nen-dossier-names)))
    (if (null? dossier) '()
        (nen-append-map
         (lambda (pg)
           (nen-append-map
            (lambda (src)
              (let* ((er (property src 'entityRef #f))
                     (ent (and er (property er 'entity #f))))
                (if (and ent (nen-dossier-name? ent dossier))
                    (list (nen-finding "NEN009" 'error (qualified-name pg)
                                       (string-append "database data source on dossier entity " (nen-str ent)
                                                      ": use a microflow data source that logs the inzage")
                                       "8.15/NEN 7513"))
                    '())))
            (nen-xpath-sources pg)))
         (append (nen-docs 'Page) (nen-docs 'Snippet))))))
