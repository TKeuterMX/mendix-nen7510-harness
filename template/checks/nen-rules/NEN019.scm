;; NEN019 error - control 8.1 (eindgebruikersapparaten) / 8.3: an offline navigation profile synchronizes a [NEN7513]
;; dossier entity to the device (syncMode All, Constrained or NoneAndPreserveData). Dossier data then sits in the
;; browser's or phone's local database, outside entity access and outside the inzage log, and stays there on a lost or
;; shared device. Set the entity to None, Never or Online in the profile's offline entity configuration.
;; A warning when an offline profile exists and a dossier entity has no explicit setting there: pages and nanoflows the
;; profile reaches decide what syncs, so set the entity to Online or Never to be sure.
;; CLI: Navigation$NavigationProfile kind (…Offline), offlineEntityConfigs: entity, syncMode.
(define (nen019)
  (let ((dossier (nen-dossier-names)))
    (if (null? dossier) '()
        (nen-append-map
         (lambda (prof)
           (if (not (nen-has? (property prof 'kind "") "offline")) '()
               (let ((cfgs (part prof 'offlineEntityConfigs '())))
                 (append
                  (nen-append-map
                   (lambda (c)
                     (if (and (nen-dossier-name? (property c 'entity #f) dossier)
                              (memq (property c 'syncMode 'Online) '(All Constrained NoneAndPreserveData)))
                         (list (nen-finding "NEN019" 'error (nen-str (property c 'entity))
                                            (string-append "offline profile " (nen-str (property prof 'name))
                                                           " synchronizes this dossier entity to the device (syncMode "
                                                           (nen-str (property c 'syncMode)) "): set it to Online or Never")
                                            "8.1/8.3"))
                         '()))
                   cfgs)
                  (nen-append-map
                   (lambda (d)
                     (if (pair? (nen-filter (lambda (c) (eq? (property c 'entity #f) d)) cfgs)) '()
                         (list (nen-finding "NEN019" 'warning (nen-str d)
                                            (string-append "offline profile " (nen-str (property prof 'name))
                                                           " has no sync setting for this dossier entity: set it to Online or Never")
                                            "8.1/8.3"))))
                   dossier)))))
         (nen-append-map (lambda (nav) (part (element nav 2) 'profiles '())) (documents 'NavigationDocument))))))
