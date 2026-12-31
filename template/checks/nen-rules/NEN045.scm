;; NEN045 warning - control 8.25 (secure development, a screen error no other check sees): a list the user cannot tell
;; is incomplete. Feedback balie-app (2026-12-30): a list view stayed at its default ten rows and a conversation simply
;; stopped there; nobody saw that there was more.
;; Reported:
;; (a) a list view whose page size is the default 10 (pageSize; the model stores no difference between "left at the
;;     default" and "chose 10", so a deliberate 10 is reported too: pick another size, such as 25, or accept it);
;; (b) a Data grid 2 with pagination "virtualScrolling" and showNumberOfRows off: no paging buttons, no Load more button
;;     and no row count, so nothing shows that rows are missing. Data grid 2 defaults (pageSize 20, pagination
;;     "buttons", showPagingButtons "always") do show paging and are not reported, nor are "loadMore" or "buttons" with
;;     showPagingButtons "auto" (the buttons appear when there are more rows).
;; Fix: give the list view a page size that fits the data (page-size), or use Data grid 2 with paging buttons or Load
;; more; for virtual scrolling, show the number of rows.
;; Limits: the rule does not know how many rows a source returns, so a list that never holds more than ten rows is still
;; reported (accept it in checks/exceptions.tsv); the runtime's Load more link of a list view is not counted as visible
;; paging, because the real-app finding shows it was missed. Pages, snippets and layouts of the app's own modules only.
;; CLI: Pages$ListView pageSize (default 10); CustomWidgets$CustomWidget type -> widgetId
;; com.mendix.widget.web.datagrid.Datagrid; (widget-value w "pagination") -> primitiveValue (defaults: pageSize "20",
;; pagination "buttons", showPagingButtons "always", showNumberOfRows "false").
(define nen045-dg2 "com.mendix.widget.web.datagrid.datagrid")
(define (nen045-dg2? w)
  (let ((t (property w 'type #f)))
    (and t (string=? (string-downcase (nen-str (property t 'widgetId ""))) nen045-dg2))))
(define (nen045-value w key default)
  (let ((v (widget-value w key #f)))
    (if v (let ((p (property v 'primitiveValue ""))) (if (string=? (nen-str p) "") default (nen-str p))) default)))
(define (nen045-docs)
  (nen-append-map (lambda (mn) (append (documents 'Page mn) (documents 'Snippet mn) (documents 'Layout mn)))
                  (map (lambda (m) (string->symbol (nen-str (property m 'name))))
                       (nen-filter (lambda (m) (not (or (property m 'fromAppStore #f) (nen-log-module? m)))) (nen-app-modules)))))
(define (nen045)
  (nen-append-map
   (lambda (d)
     (append
      (nen-append-map
       (lambda (lv)
         (if (= (property lv 'pageSize 10) 10)
             (list (nen-finding "NEN045" 'warning (qualified-name d)
                                (string-append "list view " (nen-str (property lv 'name "")) " stays on the default page size of 10: users see ten rows and miss the rest; set a page size that fits the data (page-size), or use Data grid 2 with paging buttons or Load more")
                                "8.25"))
             '()))
       (descendants d 'Pages$ListView))
      (nen-append-map
       (lambda (w)
         (if (and (nen045-dg2? w)
                  (string=? (nen045-value w "pagination" "buttons") "virtualScrolling")
                  (not (string=? (nen045-value w "showNumberOfRows" "false") "true")))
             (list (nen-finding "NEN045" 'warning (qualified-name d)
                                (string-append "Data grid 2 " (nen-str (property w 'name "")) " uses virtual scrolling without the number of rows: nothing shows that more rows exist; use paging buttons or Load more, or turn on Show number of rows")
                                "8.25"))
             '()))
       (descendants d 'CustomWidgets$CustomWidget))))
   (nen045-docs)))
