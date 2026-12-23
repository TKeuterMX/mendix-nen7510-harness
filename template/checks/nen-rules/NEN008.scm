;; NEN008 error - control 8.9 (configuratiebeheer) / 5.17 (authenticatie-informatie): a constant named like a secret
;; (secret, password, passwd, apikey, api_key, token, key) with a default value. The default is committed to git and
;; shipped in every package; secrets are set per environment (Mendix Cloud constants or a vault).
;; CLI: (documents 'Constant module), (property c 'defaultValue). The value is never printed.
(define nen008-words '("secret" "password" "passwd" "apikey" "api_key" "token" "key"))
(define (nen008)
  (nen-append-map
   (lambda (c)
     (if (and (nen-any-word? (property c 'name) nen008-words)
              (not (string=? (nen-str (property c 'defaultValue "")) "")))
         (list (nen-finding "NEN008" 'error (qualified-name c)
                            "constant named like a secret holds a default value: clear it, set it per environment" "8.9"))
         '()))
   (nen-docs 'Constant)))
