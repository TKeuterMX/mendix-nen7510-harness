;; NEN020 error - control 8.12 (voorkomen van datalekken) / NEN 7513: an export of a grid over a [NEN7513] dossier
;; entity to Excel or CSV. The file leaves the app with up to maxNumberOfRows dossiers, outside entity access and with
;; no inzage log of what was exported. Export dossier data only through a microflow that logs the export per patient,
;; and only for a role that needs it (record why in checks/exceptions.tsv).
;; Covers the classic data grid's Export to Excel / Export to CSV buttons, and Data grid 2 (widgetId
;; com.mendix.widget.web.datagrid.Datagrid) on a page that calls a nanoflow which calls the Data Widgets JavaScript
;; action Export_To_Excel (up to 3 levels). The grid's entity comes from its database/XPath source, or the return type
;; of its microflow or nanoflow source.
;; CLI: Pages$DataGrid, Pages$DataGridExportToExcelButton / Pages$DataGridExportToCSVButton, CustomWidgets$CustomWidget
;; type -> widgetId, Pages$CallNanoflowClientAction.
(define nen020-dg2 "com.mendix.widget.web.datagrid.datagrid")
(define nen020-fix
  (string-append "; export the data with a server-side microflow that retrieves with entity access and logs an exchange "
                 "per patient (Log_Uitwisseling), then delivers the file with Download file"))
(define (nen020-grid-entities grid table)
  (append
   (map (lambda (s) (let ((er (property s 'entityRef #f))) (and er (property er 'entity #f))))
        (nen-xpath-sources grid))
   (map (lambda (s) (let* ((n (nen-flow-of-source s)) (p (and n (assq n table)))) (and p (nen-flow-returns (cdr p)))))
        (append (descendants grid 'Pages$MicroflowSource) (descendants grid 'Pages$NanoflowSource)))))
(define (nen020-dossier-of grid dossier table)
  (let ((hits (nen-filter (lambda (e) (and e (nen-dossier-name? e dossier))) (nen020-grid-entities grid table))))
    (if (null? hits) #f (car hits))))
(define (nen020-dg2? w)
  (let ((t (property w 'type #f)))
    (and t (string=? (string-downcase (nen-str (property t 'widgetId ""))) nen020-dg2))))
(define (nen020-page pg dossier table)
  (append
   (nen-append-map
    (lambda (grid)
      (let ((ent (nen020-dossier-of grid dossier table))
            (btns (append (descendants grid 'Pages$DataGridExportToExcelButton) (descendants grid 'Pages$DataGridExportToCSVButton))))
        (if (and ent (pair? btns))
            (list (nen-finding "NEN020" 'error (qualified-name pg)
                               (string-append "data grid over dossier entity " (nen-str ent)
                                              " has an Excel/CSV export button: dossier data leaves the app unlogged" nen020-fix)
                               "8.12/NEN 7513"))
            '())))
    (descendants pg 'Pages$DataGrid))
   (let ((grids (nen-filter (lambda (w) (and (nen020-dg2? w) (nen020-dossier-of w dossier table)))
                            (descendants pg 'CustomWidgets$CustomWidget)))
         (exports (nen-filter (lambda (a) (let* ((n (property a 'nanoflow #f)) (p (and n (assq n table))))
                                            (and p (nen-calls-word? (cdr p) '("export_to_excel") table 3))))
                              (descendants pg 'Pages$CallNanoflowClientAction))))
     (if (and (pair? grids) (pair? exports))
         (list (nen-finding "NEN020" 'error (qualified-name pg)
                            (string-append "Data grid 2 over dossier entity " (nen-str (nen020-dossier-of (car grids) dossier table))
                                           " is exported to Excel through " (nen-str (property (car exports) 'nanoflow))
                                           ": dossier data leaves the app unlogged" nen020-fix)
                            "8.12/NEN 7513"))
         '()))))
(define (nen020)
  (let ((dossier (nen-dossier-names)) (table (nen-flow-table)))
    (if (null? dossier) '()
        (nen-append-map (lambda (pg) (nen020-page pg dossier table)) (append (nen-docs 'Page) (nen-docs 'Snippet))))))
