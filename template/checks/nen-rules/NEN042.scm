;; NEN042 warning/error - control 8.12 (data leakage prevention), 5.14 (information transfer): the blank Mendix 11.18 app
;; ships FeedbackModule (4.0.x), whose widget lets a user send feedback with a screenshot of the screen to the Mendix
;; Portal. In a care app that screenshot can show patients and leaves the organisation (feedback balie-app, 2026-12-30).
;; warning: the module is in the app while the setup choice feedback_widget is remove (the default): remove the module.
;; error: a feedback widget (widget id with "feedback") sits on a page or layout of the app.
;; feedback_widget=keep-with-reason: a person accepted the module (keuzes.md, with the reason): only the error remains.
;; CLI: (modules) name; CustomWidgets$CustomWidget type widgetId on pages and layouts.
(define (nen042-widget? w)
  (let ((t (property w 'type #f)))
    (and t (nen-has? (string-downcase (nen-str (property t 'widgetId ""))) "feedback"))))
(define (nen042)
  (let ((present (pair? (nen-filter (lambda (m) (string=? (nen-str (property m 'name)) "FeedbackModule")) (modules)))))
    (append
     (if (and present (string=? nen-feedback-widget "remove"))
         (list (nen-finding "NEN042" 'warning "FeedbackModule"
                            "FeedbackModule (feedback with a screenshot to the Mendix Portal) is in the app: a screenshot can carry patient data out; remove the module, or let a person choose feedback_widget=keep-with-reason in setup"
                            "8.12"))
         '())
     (nen-append-map
      (lambda (d)
        (if (pair? (nen-filter nen042-widget? (descendants d 'CustomWidgets$CustomWidget)))
            (list (nen-finding "NEN042" 'error (qualified-name d)
                               "has a feedback widget: its screenshot can carry patient data out of the organisation; take it off the page or layout"
                               "8.12"))
            '()))
      (append (nen-docs 'Page) (nen-docs 'Layout))))))
