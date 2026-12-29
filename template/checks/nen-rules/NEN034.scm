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
(define (nen034a)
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
;; (b) (v0.3.6, proof pilot 10: a privacy-officer overview decrypted each viewed patient into a non-persistent row and
;; showed "Patient: name (BSN full)" per logged view): a page outside the log module that displays, outside input
;; widgets, an attribute named like a BSN that is not a masked, hashed or encrypted form, next to an attribute named like
;; a user (a log or review overview: who saw which patient). Reviewers work with the masked identifier and look a
;; patient up deliberately (skill inzage-logging). A search box where the reviewer types a BSN is input, not shown.
;; Design choice: the user attribute marks a log overview; a clinician's dossier page shows the BSN without a user
;; column. Alternative weighed: only pages that non-clinical roles open. Rejected: an app may let the privacy officer
;; read a tagged entity, which makes it count as clinical (pilot 10).
(define nen034-bsn-words '("bsn" "burgerservicenummer"))
(define nen034-safe-words '("hash" "weergave" "masked" "gemaskeerd" "laatste" "suffix" "index" "versleuteld" "encrypted"))
(define nen034-user-words '("gebruiker" "user" "medewerker" "actor"))
;; The attribute's own name (after the last dot of Module.Entity.Attribute).
(define (nen034-attr-name q)
  (let loop ((i (- (string-length q) 1)))
    (cond ((< i 0) q) ((char=? (string-ref q i) #\.) (substring q (+ i 1) (string-length q))) (else (loop (- i 1))))))
(define (nen034-refs el) (map (lambda (r) (nen-str (property r 'attribute ""))) (descendants el 'DomainModels$AttributeRef)))
(define (nen034) (append (nen034a) (nen034b)))
(define (nen034b)
  (nen-append-map
   (lambda (m)
     (if (nen-log-module? m) '()
         (nen-append-map
          (lambda (pg)
            (let* ((inputs (nen-append-map nen034-refs (descendants pg 'Pages$TextBox)))
                   (refs (nen-filter (lambda (a) (not (member a inputs))) (nen034-refs pg)))
                   (bsn (nen-filter (lambda (a) (let ((n (string-downcase (nen034-attr-name a))))
                                                  (and (nen-any-word? n nen034-bsn-words) (not (nen-any-word? n nen034-safe-words)))))
                                    refs))
                   (user (nen-filter (lambda (a) (nen-any-word? (nen034-attr-name a) nen034-user-words)) refs)))
              (if (and (pair? bsn) (pair? user))
                  (list (nen-finding "NEN034" 'error (qualified-name pg)
                                     (string-append "log overview shows the full BSN (" (car bsn) ") next to the user (" (car user)
                                                    "): show the masked identifier (IdentificatorWeergave, ****1234) and let the reviewer look a patient up deliberately (skill inzage-logging)")
                                     "8.15/5.34"))
                  '())))
          (documents 'Page (string->symbol (nen-str (property m 'name)))))))
   (nen-app-modules)))
