;; NEN044 warning - control 8.25/8.28 (secure development, a screen error no other check sees): a popup page opened on
;; a new, uncommitted object, with the default close action. Escape or the X runs "Cancel changes", which rolls the new
;; object back: the row vanishes from the list behind the popup, and with a non-persistent object the entered data is
;; gone (feedback balie-app, 2026-12-30).
;; Reported: a page of the app with a popup layout (layoutType ModalPopup or Popup) whose close action (popupOnCloseAction)
;; is Cancel changes (the default), when it is opened (a) by a Create object button (always uncommitted), or (b) by a
;; microflow or nanoflow show-page step that passes a variable made by a create step with commit No, when the show-page
;; step is reachable from the create step without passing a commit of that variable (flow graph, as NEN043).
;; Fix: set the popup's close action to Close page or to a microflow/nanoflow that decides, or commit before showing it.
;; Limits: a page opened with an object created elsewhere (a sub-microflow, a data view, a nanoflow parameter) is not
;; seen; a commit inside a sub-microflow is not seen (commit in the flow that shows the page, or set the close action);
;; snippets do not count as pages. The NEN7513InzageLog module is skipped (its pages are tested in its own repository). Pages of a Marketplace module (also NEN7513InzageLog when it comes from the
;; Marketplace) are skipped: you do not own them.
;; CLI: Pages$Page popupOnCloseAction (default Pages$CancelChangesClientAction), layoutCall -> layout -> content
;; (Pages$WebLayoutContent layoutType); Pages$CreateObjectClientAction pageSettings -> page; Microflows$CreateObjectAction
;; commit (Yes YesWithoutEvents No) outputVariableName; Microflows$ShowPageAction pageSettings -> page, parameterMappings
;; argument; Microflows$CommitAction commitVariableName.
(define (nen044-own-modules)
  (map (lambda (m) (string->symbol (nen-str (property m 'name))))
       (nen-filter (lambda (m) (not (or (property m 'fromAppStore #f) (nen-log-module? m)))) (nen-app-modules))))
(define (nen044-own-docs type) (nen-append-map (lambda (mn) (documents type mn)) (nen044-own-modules)))
(define (nen044-popup-layouts)
  (map qualified-name
       (nen-filter (lambda (l) (let ((c (property l 'content #f)))
                                 (and c (memq (property c 'layoutType #f) '(ModalPopup Popup)))))
                   (documents 'Layout))))
(define (nen044-default-close? page)
  (nen-type? (property page 'popupOnCloseAction #f) 'Pages$CancelChangesClientAction))
;; (page . opener text) for every Create object button of the app.
(define (nen044-button-openers)
  (nen-append-map
   (lambda (d)
     (nen-append-map (lambda (a) (let ((p (property (property a 'pageSettings) 'page #f)))
                                   (if p (list (cons p (string-append "a Create object button on " (nen-str (qualified-name d))))) '())))
                     (descendants d 'Pages$CreateObjectClientAction)))
   (append (nen044-own-docs 'Page) (nen044-own-docs 'Snippet) (nen044-own-docs 'Layout))))
;; (page . opener text) for every show-page step on a new uncommitted object in a flow.
(define (nen044-flow-openers flow)
  (let* ((creates (nen-activities flow (lambda (a) (and (nen-type? a 'Microflows$CreateObjectAction)
                                                        (memq (property a 'commit 'No) '(No))))))
         (shows (nen-activities flow (lambda (a) (nen-type? a 'Microflows$ShowPageAction)))))
    (if (or (null? creates) (null? shows)) '()
        (let ((succ (nen-graph flow)))
          (nen-append-map
           (lambda (c)
             (let* ((var (nen-str (property (cdr c) 'outputVariableName "")))
                    (commits (map car (nen-activities flow (lambda (a) (and (nen-type? a 'Microflows$CommitAction)
                                                                            (string=? (nen-str (property a 'commitVariableName "")) var))))))
                    (reach (nen-reach succ (succ (car c)) (lambda (n) (member n commits)))))
               (nen-append-map
                (lambda (s)
                  (let* ((ps (property (cdr s) 'pageSettings)) (page (property ps 'page #f))
                         (passes (nen-filter (lambda (m) (string=? (nen-str (property m 'argument "")) (string-append "$" var)))
                                             (part ps 'parameterMappings '()))))
                    (if (and page (pair? passes) (member (car s) reach) (not (member (car s) commits)))
                        (list (cons page (string-append (nen-str (qualified-name flow)) " (new " var ", not committed)")))
                        '())))
                shows)))
           creates)))))
(define (nen044)
  (let* ((popups (nen044-popup-layouts))
         (openers (append (nen044-button-openers)
                          (nen-append-map nen044-flow-openers (append (nen044-own-docs 'Microflow) (nen044-own-docs 'Nanoflow))))))
    (nen-append-map
     (lambda (page)
       (let* ((name (qualified-name page))
              (lc (property page 'layoutCall #f)) (layout (and lc (property lc 'layout #f)))
              (mine (nen-filter (lambda (o) (eq? (car o) name)) openers)))
         (if (and layout (memq layout popups) (nen044-default-close? page) (pair? mine))
             (list (nen-finding "NEN044" 'warning name
                                (string-append "popup opened on a new uncommitted object by " (cdar mine)
                                               " keeps the default close action (Cancel changes): Escape or the X rolls the new object back and the row vanishes from the list behind it; set the popup's close action to Close page or a flow that decides, or commit before showing it")
                                "8.25"))
             '())))
     (nen044-own-docs 'Page))))
