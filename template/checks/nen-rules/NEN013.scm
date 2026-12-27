;; NEN013 error - NEN 7513 / control 5.12 (classificatie): the [NEN7513] tags must be complete and fixed.
;; (a) An entity with an attribute named like dossier data (bsn, burgerservicenummer, diagnose, geboortedatum,
;;     patient, client, cliënt, dossier, uzi) but no [NEN7513] tag in its documentation. Untagged, every dossier rule
;;     (NEN002, NEN009, NEN010, NEN012, NEN014-NEN020) skips it. Tag it, or record why it is not dossier data in
;;     checks/exceptions.tsv. The NEN7513InzageLog module is left out: it is the log, guarded by NEN026.
;; (b) The tagged set must equal checks/dossier-entities.txt exactly (docs/CONTRACTS.md), so removing a tag cannot
;;     silently switch the rules off: report.py compares the "#dossier|..." line check.sh prints with that file.
;; Non-persistent entities are skipped in (a) and (b): a [DOSSIER-VIEW] copy or an input form inherits the
;; classification of the data it carries (all six proof runs of December 2026 parked such helpers as NEN013).
;; CLI: (part entity 'attributes), (property entity 'documentation).
(define nen013-words '("bsn" "burgerservicenummer" "diagnose" "geboortedatum" "patient" "client" "cliënt" "dossier" "uzi"))
(define (nen013)
  (nen-append-map
   (lambda (m)
     (if (nen-log-module? m) '()
         (nen-append-map
          (lambda (e)
            (let ((hits (nen-filter (lambda (a) (nen-any-word? (property a 'name) nen013-words)) (part e 'attributes '()))))
              (if (and (pair? hits) (not (nen-dossier? e)) (nen-persistent? e))
                  (list (nen-finding "NEN013" 'error (qualified-name e)
                                     (string-append "looks like dossier data ("
                                                    (string-join (map (lambda (a) (nen-str (property a 'name))) hits) ", ")
                                                    ") but has no [NEN7513] tag in its documentation")
                                     "5.12/NEN 7513"))
                  '())))
          (nen-entities-of m))))
   (nen-app-modules)))
