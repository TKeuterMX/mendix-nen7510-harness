;; NEN035 - control 8.3, 8.12 / NEN 7513: published REST operations and file exports that read patient data.
;; Found by the proof (judge J2, December 2026): in all six runs the REST microflow retrieved the patient by BSN with no
;; treatment-relation XPath (scoping rested on entity access that a reviewer cannot see in the flow), one run published
;; a bulk patient list, and export files stayed in the database for ever (no DeleteAfterDownload).
;; (a) error: a published REST operation's microflow, or a microflow with a Download file action, retrieves a [NEN7513]
;;     entity from the database (itself or up to 3 levels of app sub-flows) and none of those retrieves has an XPath with
;;     [%CurrentUser%]. Put the treatment relation in the XPath explicitly, even when entity access also applies: the
;;     review then sees it, and a sub-flow without entity access cannot leak.
;; (b) error: a REST operation whose path has no {parameter} retrieves a list (not "first") of a [NEN7513] entity: a
;;     bulk or list operation on patient data. Publish single-patient operations ({patientRef}, an opaque reference,
;;     not the BSN: skill integrations); bulk exchange needs a NEN 7512
;;     agreement and a person's decision (checks/exceptions.tsv).
;; (c) warning: a microflow with a Download file action that never sets System.FileDocument.DeleteAfterDownload (itself
;;     or 3 levels down): the export file stays in the database as an unlogged copy of patient data.
;; (d) error: an export file entity (FileDocument created in a download flow) readable without an owner XPath (v0.3.6).
;; Design choice: one rule over the flows that hand patient data out of the app, not three. Alternative weighed: fold
;; (a) into NEN012. Rejected: NEN012 is about entity access being off; here entity access may be on and the finding is
;; that the scoping is not explicit where data leaves the app.
;; CLI: PublishedRestService resources -> operations (path, microflow); Microflows$DatabaseRetrieveSource entity,
;; xPathConstraint, range (singleObject); Microflows$DownloadFileAction; Microflows$MemberChange attribute.
(define (nen035-flows flow table depth)
  (cons flow
        (if (= depth 0) '()
            (nen-append-map (lambda (c) (let ((p (and c (assq c table)))) (if p (nen035-flows (cdr p) table (- depth 1)) '())))
                            (nen-flow-callees flow)))))
(define (nen035-retrieves flows dossier)
  (nen-filter (lambda (s) (nen-dossier-name? (property s 'entity #f) dossier))
              (nen-append-map (lambda (f) (descendants f 'Microflows$DatabaseRetrieveSource)) flows)))
(define (nen035-scoped? srcs)
  (pair? (nen-filter (lambda (s) (nen-has? (property s 'xPathConstraint "") "CurrentUser")) srcs)))
(define (nen035-single? s)
  (let ((r (property s 'range #f))) (and r (property r 'singleObject #f))))
(define (nen035-unscoped flow what dossier table)
  (let* ((flows (nen035-flows flow table 3)) (srcs (nen035-retrieves flows dossier)))
    (if (and (pair? srcs) (not (nen035-scoped? srcs)))
        (list (nen-finding "NEN035" 'error (qualified-name flow)
                           (string-append what " retrieves patient data ("
                                          (string-join (map (lambda (s) (nen-str (property s 'entity))) srcs) ", ")
                                          ") without a treatment-relation XPath ([%CurrentUser%]): put the relation in"
                                          " the XPath explicitly")
                           "8.3/NEN 7513"))
        '())))
;; (d) (v0.3.6, proof pilot 10: the export file entity let every Zorgverlener read every export, contents included):
;; an entity that specializes System.FileDocument and is created by a microflow with a Download file action (an export
;; file) has an access rule that reads it without an owner XPath ([%CurrentUser%] or System.owner): a user can open
;; another user's export of patient data through the client API.
(define (nen035-export-findings)
  (let* ((dl-flows (nen-filter (lambda (f) (pair? (descendants f 'Microflows$DownloadFileAction))) (nen-docs 'Microflow)))
         (created (nen-append-map (lambda (f) (map (lambda (a) (property a 'entity #f)) (descendants f 'Microflows$CreateObjectAction))) dl-flows)))
    (nen-append-map
     (lambda (e)
       (let ((g (property e 'generalization #f)))
         (if (and g (eq? (property g 'generalization #f) 'System.FileDocument) (memq (qualified-name e) created))
             (let ((open (nen-filter (lambda (r) (and (nen-rule-reads? r)
                                                      (not (nen-any-word? (property r 'xPathConstraint "") '("currentuser" "system.owner")))))
                                     (part e 'accessRules '()))))
               (if (null? open) '()
                   (list (nen-finding "NEN035" 'error (qualified-name e)
                                      (string-append "export file readable by " (nen-roles-str (nen-append-map (lambda (r) (property r 'moduleRoles '())) open))
                                                     " without an owner XPath: add [System.owner = '[%CurrentUser%]'] so a user opens only their own export (and keep DeleteAfterDownload)")
                                      "8.3/8.12"))))
             '())))
     (nen-app-entities))))
(define (nen035)
  (let ((dossier (nen-dossier-names)) (table (nen-flow-table)))
    (if (null? dossier) '()
        (append
         (nen035-export-findings)
         (nen-append-map
          (lambda (svc)
            (nen-append-map
             (lambda (res)
               (nen-append-map
                (lambda (op)
                  (let* ((mf (property op 'microflow #f)) (p (and mf (assq mf table))) (path (nen-str (property op 'path ""))))
                    (if (not p) '()
                        (append
                         (nen035-unscoped (cdr p) "published REST operation" dossier table)
                         (let ((lists (nen-filter (lambda (s) (not (nen035-single? s)))
                                                  (nen035-retrieves (nen035-flows (cdr p) table 3) dossier))))
                           (if (and (pair? lists) (not (nen-has? path "{")))
                               (list (nen-finding "NEN035" 'error (string-append (nen-str (qualified-name svc)) "/"
                                                                                 (nen-str (property res 'name "")) "/" path)
                                                  (string-append "REST operation without a {parameter} returns a list of "
                                                                 (nen-str (property (car lists) 'entity))
                                                                 ": no bulk or list operations on patient data;"
                                                                 " publish a single-patient operation")
                                                  "8.12/NEN 7512"))
                               '()))))))
                (part res 'operations '())))
             (part svc 'resources '())))
          (nen-docs 'PublishedRestService))
         (nen-append-map
          (lambda (f)
            (if (null? (descendants f 'Microflows$DownloadFileAction)) '()
                (append
                 (nen035-unscoped f "export (Download file)" dossier table)
                 (let ((flows (nen035-flows f table 3)))
                   (if (and (pair? (nen035-retrieves flows dossier))
                            (null? (nen-filter (lambda (c) (nen-has? (nen-str (property c 'attribute "")) "DeleteAfterDownload"))
                                               (nen-append-map (lambda (g) (descendants g 'Microflows$MemberChange)) flows))))
                       (list (nen-finding "NEN035" 'warning (qualified-name f)
                                          (string-append "export file with patient data never sets"
                                                         " System.FileDocument.DeleteAfterDownload: set it to true"
                                                         " so the file is deleted after the download")
                                          "8.12"))
                       '())))))
          (nen-docs 'Microflow))))))
