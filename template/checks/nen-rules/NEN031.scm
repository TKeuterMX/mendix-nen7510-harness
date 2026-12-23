;; NEN031 error - control 8.5 (beveiligde authenticatie) / 8.24 / 8.26: weak password storage or a loose page URL
;; check. (a) The password hash algorithm is not BCrypt (MD5, SHA256 and SSHA256 are fast hashes: a leaked user table is
;; cracked in hours). (b) strictPageUrlCheck is off: a page URL opens with any object id in the URL, without the
;; context the page expects.
;; CLI: (setting 'hashAlgorithm) (Settings$RuntimeSettings), ProjectSecurity strictPageUrlCheck.
(define (nen031)
  (let ((h (setting 'hashAlgorithm))
        (sec (element (car (documents 'ProjectSecurity)) 0)))
    (append
     (if (or (not h) (eq? h 'BCrypt)) '()
         (list (nen-finding "NEN031" 'error "RuntimeSettings"
                            (string-append "password hash algorithm is " (nen-str h) ", a fast hash: use BCrypt") "8.5/8.24")))
     (if (property sec 'strictPageUrlCheck #t) '()
         (list (nen-finding "NEN031" 'error "ProjectSecurity" "strict page URL check is off: turn strictPageUrlCheck on" "8.26"))))))
