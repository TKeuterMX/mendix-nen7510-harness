;; NEN011 warning - control 8.28 (veilig coderen): Java and JavaScript actions in the app's own modules. The model's
;; checks (and these rules) do not see inside code; each action needs a reason in docs/decisions and a code review.
;; CLI: (documents 'JavaAction module), (documents 'JavaScriptAction module).
(define (nen011)
  (append
   (map (lambda (a) (nen-finding "NEN011" 'warning (qualified-name a) "Java action: record why it is needed in docs/decisions and review the code" "8.28"))
        (nen-docs 'JavaAction))
   (map (lambda (a) (nen-finding "NEN011" 'warning (qualified-name a) "JavaScript action: record why it is needed in docs/decisions and review the code" "8.28"))
        (nen-docs 'JavaScriptAction))))
