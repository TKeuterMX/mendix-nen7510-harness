;; NEN021 error - control 8.31 (scheiding van ontwikkel-, test- en productieomgevingen) / 8.33 (testgegevens): a test
;; data or seed module can be reached in production. A module named like TestData, Seed or Demo whose module roles a
;; user role holds, or that the after-startup microflow is in or calls (up to 3 levels), creates or exposes test data
;; (often realistic patients) in every environment the package goes to. Keep such a module out of the production
;; package, give it no user roles, and start it only from a test-only path.
;; CLI: (modules) incl. Marketplace, ProjectSecurity userRoles moduleRoles, (setting 'afterStartupMicroflow).
(define (nen021-seed-name? n)
  (let ((s (string-downcase (nen-str n))))
    (or (nen-has? s "testdata")
        (and (>= (string-length s) 4) (string=? (substring s 0 4) "seed"))
        (and (>= (string-length s) 4) (string=? (substring s 0 4) "demo")))))
(define (nen021-module-of name)
  (let ((s (nen-str name)))
    (let loop ((i 0))
      (cond ((>= i (string-length s)) s)
            ((char=? (string-ref s i) #\.) (substring s 0 i))
            (else (loop (+ i 1)))))))
(define (nen021)
  (let* ((seeds (nen-filter (lambda (m) (and (nen021-seed-name? (property m 'name))
                                             (not (string=? (nen-str (property m 'name)) "System"))))
                            (modules)))
         (held (nen-user-role-module-roles))
         (asu (setting 'afterStartupMicroflow))
         (table (nen-flow-table))
         (asu-flows (if (not asu) '()
                        (let walk ((n asu) (depth 3))
                          (cons (nen-str n)
                                (let ((p (assq n table)))
                                  (if (and p (> depth 0))
                                      (nen-append-map (lambda (c) (if c (walk c (- depth 1)) '())) (nen-flow-callees (cdr p)))
                                      '())))))))
    (nen-append-map
     (lambda (m)
       (let* ((mn (nen-str (property m 'name)))
              (roles (nen-filter (lambda (r) (string=? (nen021-module-of r) mn)) held))
              (started (nen-filter (lambda (f) (string=? (nen021-module-of f) mn)) asu-flows)))
         (append
          (if (pair? roles)
              (list (nen-finding "NEN021" 'error mn
                                 (string-append "test/seed module is reachable in production: user roles hold " (nen-roles-str roles))
                                 "8.31/8.33"))
              '())
          (if (pair? started)
              (list (nen-finding "NEN021" 'error mn
                                 (string-append "test/seed module runs at every start: the after-startup microflow "
                                                (nen-str asu) " reaches " (car started))
                                 "8.31/8.33"))
              '()))))
     seeds)))
