;; NEN012 error - control 8.3: a microflow that a user role may call, which retrieves a [NEN7513] dossier entity
;; without applyEntityAccess, itself or in a sub-microflow it calls (up to 3 levels): from the database, or over an
;; association that has a dossier entity at either end. That retrieve ignores the access rules, so a user reads dossiers
;; the rules hide. Turn on "Apply entity access", or keep the retrieve in a sub-microflow that is not callable and checks
;; the treatment relation itself (record why in checks/exceptions.tsv).
;; Break-the-glass: a microflow with [BREAK-THE-GLASS] in its documentation is skipped only when it logs the access and
;; takes a reason (nen-btg-status in _lib.scm); a marker without both is an error of its own, so the marker never
;; silences the rule by itself. NEN027 lists every marked flow for review. The marker also covers the sub-microflows
;; the accepted flow calls (up to 3 levels), such as a SUB_Noodtoegang_Maak helper, but only along that call path and
;; only while the helper is not callable by a user role itself: a callable helper is reported here like any other.
;; Dossier view: a flow marked [DOSSIER-VIEW] that applies entity access, logs the inzage and returns a non-persistent
;; entity is the prescribed way to show dossier content (skill inzage-logging, NEN033); it covers the sub-microflow
;; that copies the content without entity access. A marker without all three is an error (nen-view-status in _lib.scm).
;; Service entry points (published REST, SOAP and OData microflows) are the same defect reached another way: NEN018.
;; CLI: allowedModuleRoles, applyEntityAccess, (descendants flow 'Microflows$DatabaseRetrieveSource /
;; 'Microflows$AssociationRetrieveSource); helpers nen-bypass? and nen-bypass-find in _lib.scm.
(define (nen012)
  (let ((dossier (nen-dossier-names)) (table (nen-flow-table)) (assocs (nen-association-table)))
    (if (null? dossier) '()
        (nen-append-map
         (lambda (mf)
           (let* ((hit (and (pair? (property mf 'allowedModuleRoles '())) (nen-bypass-find mf dossier assocs table 3)))
                  (btg (and hit (nen-btg-status mf table)))
                  (view (and hit (nen-view-status mf table))))
             (cond
              ((not hit) '())
              ((or (eq? btg 'accepted) (eq? view 'accepted)) '())
              ((eq? view 'bad)
               (list (nen-finding "NEN012" 'error (qualified-name mf)
                                  (string-append "dossier-view marker, but the flow does not apply entity access, log the "
                                                 "inzage (*Inzage*, *NEN7513* or *Log_*) and return a non-persistent entity: "
                                                 "its sub-microflow reads dossier data without entity access")
                                  "8.3")))
              ((eq? btg 'bad)
               (list (nen-finding "NEN012" 'error (qualified-name mf)
                                  (string-append "break-the-glass marker without logging/reason: it retrieves dossier data "
                                                 "without entity access, so it must call the inzage log (*Inzage*, *NEN7513* "
                                                 "or *Log_*) and take a reden/reason/toelichting")
                                  "8.3")))
              (else
               (list (nen-finding "NEN012" 'error (qualified-name mf)
                                  (string-append "callable by " (nen-roles-str (property mf 'allowedModuleRoles '()))
                                                 " and retrieves dossier data without entity access"
                                                 (if (eq? hit (qualified-name mf)) "" (string-append " in " (nen-str hit))))
                                  "8.3"))))))
         (nen-docs 'Microflow)))))
