;; Read-only inventory for tools/evidence (official Mendix CLI, `mendix script run --lines-only --value`).
;; Never calls (save!). Prints one string per fact, prefixed "NENINV|":
;;   NENINV|level|<security level>            NENINV|anonymous|<user role>
;;   NENINV|userrole|<user role>|<module role> <module role> ...
;;   NENINV|access|<entity>|<module role>|<rights, space separated>|<xpath or empty>
;;   NENINV|module|<name>|<marketplace true/false>|<version or empty>
;;   NENINV|widget|<id>|<name>|<version>|<package file, e.g. widgets/Badge.mpk>
;;   NENINV|mendix|<Mendix version of the app>
(import (scheme base) (mendix))

(define (inv-str x)
  (cond ((string? x) x) ((symbol? x) (symbol->string x)) ((eq? x #t) "true") ((not x) "") (else (datum->string x))))
(define (inv-join xs)
  (if (null? xs) "" (let loop ((r (inv-str (car xs))) (t (cdr xs)))
                      (if (null? t) r (loop (string-append r " " (inv-str (car t))) (cdr t))))))
(define (inv-line . parts)
  (show (apply string-append "NENINV" (map (lambda (p) (string-append "|" (inv-str p))) parts))))
(define (tagged? x tag) (and (pair? x) (eq? (car x) tag)))
(define (inv-assq-val tag xs)
  (cond ((null? xs) #f) ((tagged? (car xs) tag) (cadr (car xs))) (else (inv-assq-val tag (cdr xs)))))

;; Security level, anonymous role, user roles.
(for-each (lambda (x)
            (cond ((tagged? x 'level) (inv-line "level" (cadr x)))
                  ((tagged? x 'anonymous) (inv-line "anonymous" (cadr x)))
                  ((tagged? x 'user-role) (inv-line "userrole" (cadr x) (inv-join (caddr x))))))
          (cdr (security-view)))

;; Entity access per module role, for every module except System.
(define (inv-role-row entity row)
  (let loop ((xs (cdr row)) (rights '()) (xpath ""))
    (cond ((null? xs) (inv-line "access" entity (car row) (inv-join (reverse rights)) xpath))
          ((tagged? (car xs) 'xpath) (loop (cdr xs) rights (inv-str (cadr (car xs)))))
          ((symbol? (car xs)) (loop (cdr xs) (cons (car xs) rights) xpath))
          (else (loop (cdr xs) rights xpath)))))
(for-each (lambda (m)
            (let ((name (inv-str (property m 'name))))
              (inv-line "module" name (property m 'fromAppStore #f) (property m 'appStoreVersion #f))
              (if (not (string=? name "System"))
                  (for-each (lambda (ent)
                              (if (null? (cdr ent))
                                  (inv-line "access" (car ent) "" "" "")
                                  (for-each (lambda (row) (inv-role-row (car ent) row)) (cdr ent))))
                            (cddr (role-matrix (string->symbol name)))))))
          (modules))

(for-each (lambda (w)
            (if (tagged? w 'widget-package)
                (inv-line "widget" (cadr w) (inv-assq-val 'name (cddr w)) (inv-assq-val 'version (cddr w))
                          (inv-assq-val 'package (cddr w)))))
          (widget-packages))
"inventory-done"
