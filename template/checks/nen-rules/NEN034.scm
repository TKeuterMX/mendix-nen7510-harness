;; NEN034 error - NEN 7513 / control 8.15, 5.34 (dataminimalisatie): a page or snippet outside the NEN7513InzageLog module
;; shows NEN7513InzageLog.InzageEvent.Identificator, the full patient identifier (BSN) of a logged view. All six proof
;; runs of December 2026 built their own log overview that listed every event with the full BSN and no filter (judge J2
;; R11). The module's pages Dossier_Overview and Logcontrole_Overview show IdentificatorWeergave (masked) and search per
;; patient and period; an own page shows IdentificatorWeergave and Tijdstip, with a filter (skill inzage-logging).
;; Design choice: flag the attribute on any widget (data grid column, text box, text template), not the page as a whole,
;; so a filtered own page that shows the masked value passes. Alternative weighed: flag every own page with an InzageEvent
;; data source. Rejected: a filtered, masked own page is fine per the skill, and the module's pages are the reference.
;; CLI: (descendants page 'DomainModels$AttributeRef), attribute = qualified attribute name.
(define nen034-attribute "NEN7513InzageLog.InzageEvent.Identificator")
(define (nen034)
  (nen-append-map
   (lambda (m)
     (if (nen-log-module? m) '()
         (let ((mn (string->symbol (nen-str (property m 'name)))))
           (nen-append-map
            (lambda (pg)
              (if (pair? (nen-filter (lambda (r) (string=? (nen-str (property r 'attribute "")) nen034-attribute))
                                     (descendants pg 'DomainModels$AttributeRef)))
                  (list (nen-finding "NEN034" 'error (qualified-name pg)
                                     (string-append "shows " nen034-attribute " (full BSN of every logged view): use"
                                                    " NEN7513InzageLog.Dossier_Overview / Logcontrole_Overview, or show"
                                                    " IdentificatorWeergave (masked) and Tijdstip with a filter")
                                     "8.15/NEN 7513"))
                  '()))
            (append (documents 'Page mn) (documents 'Snippet mn))))))
   (nen-app-modules)))
