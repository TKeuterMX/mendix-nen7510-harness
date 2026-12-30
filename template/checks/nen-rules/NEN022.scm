;; NEN022 error - control 8.24 (gebruik van cryptografie) / 8.9 (configuratiebeheer): a consumed REST or web service
;; over plain http:// (not localhost), or with a literal password in the model. Over http the data, the patient's
;; included, and the credentials cross the network unencrypted; a literal password is committed to git and shipped in
;; every package. Use https and take credentials from a constant set per environment.
;; CLI: Rest$ConsumedRestService baseUrl (Rest$ValueTemplate value), authenticationScheme password (Rest$StringValue =
;; literal, Rest$ConstantValue = constant); Microflows$HttpConfiguration customLocation / authenticationPassword on
;; call REST and call web service actions. Passwords are never printed.
(define (nen022-http? s)
  (let ((t (string-downcase (nen-str s))))
    (and (string-contains t "http://")
         (not (string-contains t "http://localhost"))
         (not (string-contains t "http://127.0.0.1")))))
;; v0.3.8 (feedback balie-app 2026-12-30): CLI 0.9.0 keeps a Call REST address in customLocationTemplate (a
;; StringTemplate whose text holds the URL, parameters as {1}), not in customLocation; the old read missed every literal
;; http:// address. The address text, from whichever property holds it:
(define (nen022-location h)
  (let ((t (property h 'customLocationTemplate #f)))
    (nen-str (if t (property t 'text "") (property h 'customLocation "")))))
;; A literal address (no {n} parameter, so not taken from a constant): it cannot differ per environment (8.9).
(define (nen022-literal-url? s)
  (let ((t (string-downcase s)))
    (and (or (string-prefix? "http://" t) (string-prefix? "https://" t)) (not (string-contains t "{")))))
(define (nen022-literal-password? v)
  (and v (is-a? v 'Rest$StringValue) (not (string=? (nen-str (property v 'value "")) ""))))
(define (nen022)
  (append
   (nen-append-map
    (lambda (svc)
      (let* ((d (element svc 3))
             (bu (property d 'baseUrl #f))
             (auth (property d 'authenticationScheme #f))
             (pw (and auth (is-a? auth 'Rest$BasicAuthenticationScheme) (property auth 'password #f))))
        (append
         (if (and bu (nen022-http? (property bu 'value "")))
             (list (nen-finding "NEN022" 'error (qualified-name svc) "consumed REST service uses plain http://: use https" "8.24"))
             '())
         (if (nen022-literal-password? pw)
             (list (nen-finding "NEN022" 'error (qualified-name svc)
                                "consumed REST service holds a literal password: take it from a constant set per environment" "8.9"))
             '()))))
    (nen-docs 'ConsumedRestService))
   (nen-append-map
    (lambda (mf)
      (nen-append-map
       (lambda (h)
         (let ((pw (nen-str (property h 'authenticationPassword ""))))
           (append
            (let ((loc (nen022-location h)))
              (cond ((not (property h 'overrideLocation #f)) '())
                    ((nen022-http? loc)
                     (list (nen-finding "NEN022" 'error (qualified-name mf) "calls a service over plain http://: use https" "8.24")))
                    ((nen022-literal-url? loc)
                     (list (nen-finding "NEN022" 'warning (qualified-name mf)
                                        "calls a service at a literal address: take the base URL from a constant set per environment ({1} = @Module.Constant)" "8.9")))
                    (else '())))
            (if (and (property h 'useAuthentication #f) (> (string-length pw) 2) (char=? (string-ref pw 0) #\'))
                (list (nen-finding "NEN022" 'error (qualified-name mf)
                                   "calls a service with a literal password: take it from a constant set per environment" "8.9"))
                '()))))
       (descendants mf 'Microflows$HttpConfiguration)))
    (nen-docs 'Microflow))))
