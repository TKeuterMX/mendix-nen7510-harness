;; NEN036 - control 8.24 (gebruik van cryptografie), 5.34 / 8.12 (AVG art. 32): field-level encryption of sensitive
;; personal data. Threat: someone holding a database dump, backup or export (not an app user: that is access rules and
;; logging). Disk encryption of the platform does not help once the dump is out, so the app encrypts the fields itself
;; with the Marketplace Encryption module (AES-256-GCM, key in the constant Encryption.EncryptionKey, set per
;; environment) and finds a patient by full BSN through a keyed blind index (HMAC-SHA256, own key) in <Attr>Hash.
;; Skill field-encryption. Which fields: setup choice field_encryption (check.sh defines nen-field-encryption from
;; .nen7510-choices; no file = the strictest, bsn+health+contact) and name_search (nen-name-search, default plain).
;;
;; Marker convention (model): an encrypted attribute is a String with [ENCRYPTED] in its documentation. A searchable
;; one (BSN; the surname under name_search=exact-hash) has a companion String attribute <Attr>Hash on the same entity.
;; Attributes named like *Hash, *Weergave or *Masked are derived values, never flagged as plain.
;;
;; (a) error: a persistent attribute that holds sensitive data in plain text (no [ENCRYPTED]):
;;     - BSN (name holds bsn or burgerservicenummer) on ANY persistent entity of the app: always;
;;     - free text on a persistent [NEN7513] content entity (not [PATIENT-IDENTITY]): a String of 100+ characters or
;;       unlimited (notes, results, reasons): choices bsn+health and bsn+health+contact;
;;     - date of birth, address and contact details on a persistent [NEN7513] entity: choice bsn+health+contact;
;;     - names on a persistent [NEN7513] entity: name_search=exact-hash.
;; (b) error: an [ENCRYPTED] attribute that is not a String (AES output is text: store a date of birth as an encrypted
;;     ISO string). Warning: a limited String under 200 characters (ciphertext is longer than the plain value).
;; (c) error: an encrypted BSN (or name under exact-hash) without the companion <Attr>Hash: a full-BSN search would have
;;     to decrypt every row. Warning: <Attr>Hash in no index.
;; (d) error: an XPath constraint or sort on an encrypted attribute (microflow retrieve, page data source, access rule):
;;     it never matches, because every encryption uses a fresh IV. Search on <Attr>Hash.
;; (e) error: a microflow a user role may run decrypts (Encryption.Decrypt / DecryptString, itself or 3 levels down)
;;     without logging (Inzage, NEN7513, Log_ in a callee name, as NEN010): a decrypt is a view of patient data.
;; (f) error: an encryption or blind-index key constant with a default value (Encryption.EncryptionKey and
;;     LegacyEncryptionKey, also in the Marketplace module; app constants named like sleutel, blindindex or hmac that
;;     NEN008 does not already report). The default would ship the key with every package and every backup of git.
;; (g) error: a call into the NEN7513InzageLog module whose Identificator(en) argument reads a BSN attribute that is not
;;     the blind index: the log would keep the BSN in plain text. Pass <Attr>Hash (skill inzage-logging).
;; field_encryption=none-with-reason: one error with target "field-encryption" that only a person can clear (an
;; exception row "NEN036 field-encryption" in checks/exceptions.tsv, referring to the risk analysis); the findings of
;; (a), (c) and (g) become warnings, so the agent does not build encryption the organisation decided against.
;;
;; Design choice: markers on the attributes plus name heuristics, not a list of encrypted fields in a file. The marker
;; sits where the agent and the reviewer look (the attribute) and travels with the model. Alternative weighed: a
;; checks/encrypted-attributes.txt kept by people (like dossier-entities.txt). Rejected: encryption is a technical
;; implementation the agent must do, not a classification only a person may make; the classification is already the
;; [NEN7513] tag and the setup choice. Limit: the rule sees markers, not whether the before-commit really encrypts;
;; the tester's database scan (tools/acceptance --scan-db) checks that at runtime.
;; CLI: attribute 'documentation, 'type (DomainModels$StringAttributeType, 'length: #f = 200, 0 = unlimited), entity
;; 'indexes -> 'attributes -> 'attribute; Microflows$DatabaseRetrieveSource 'xPathConstraint and its
;; DomainModels$AttributeRef (sort); Microflows$MicroflowCallParameterMapping 'parameter / 'argument.
(define nen036-encrypted-marker "[ENCRYPTED]")
(define nen036-bsn-words '("bsn" "burgerservicenummer"))
(define nen036-dob-words '("geboortedatum" "geboortedag" "dateofbirth" "birthdate" "birthday" "geboren"))
(define nen036-contact-words '("adres" "address" "straat" "street" "postcode" "zipcode" "postalcode" "huisnummer"
                               "woonplaats" "telefoon" "phone" "mobiel" "mobile" "email" "e_mail"))
(define nen036-name-words '("naam" "name" "surname"))
(define nen036-derived-suffixes '("hash" "weergave" "masked"))
(define nen036-key-words '("sleutel" "blindindex" "hmac"))
;; Same words as NEN008 (copied: a rule also runs alone when the joint run breaks).
(define nen036-nen008-words '("secret" "password" "passwd" "apikey" "api_key" "token" "key"))

(define (nen036-ends? s suffix)
  (let ((s (string-downcase (nen-str s))) (n (string-length suffix)))
    (and (>= (string-length s) n) (string=? (substring s (- (string-length s) n) (string-length s)) suffix))))
(define (nen036-derived? a)
  (let loop ((xs nen036-derived-suffixes))
    (cond ((null? xs) #f) ((nen036-ends? (property a 'name "") (car xs)) #t) (else (loop (cdr xs))))))
(define (nen036-encrypted? a) (nen-has? (property a 'documentation "") nen036-encrypted-marker))
(define (nen036-type a) (nen-str (property a 'type #f)))
(define (nen036-string? a) (nen-has? (nen036-type a) "StringAttributeType"))
;; Length of a String attribute: #f in the model means the default 200; 0 means unlimited.
(define (nen036-length a) (let ((l (property (property a 'type #f) 'length #f))) (if l l 200)))
(define (nen036-mode) nen-field-encryption)
(define (nen036-none?) (string=? (nen036-mode) "none-with-reason"))
(define (nen036-health?) (or (nen036-none?) (nen-has? (nen036-mode) "health")))
(define (nen036-contact?) (or (nen036-none?) (nen-has? (nen036-mode) "contact")))
(define (nen036-names?) (string=? nen-name-search "exact-hash"))
(define (nen036-soft) (if (nen036-none?) 'warning 'error))

;; Is the attribute name a whole identifier token in text (not part of a longer name, not a $variable)?
(define (nen036-word-char? c) (or (char-alphabetic? c) (char-numeric? c) (char=? c #\_)))
(define (nen036-token? text word)
  (let* ((t (nen-str text)) (n (string-length t)) (w (string-length word)))
    (let loop ((i 0))
      (cond ((> (+ i w) n) #f)
            ((and (string=? (substring t i (+ i w)) word)
                  (or (= i 0) (let ((p (string-ref t (- i 1)))) (not (or (nen036-word-char? p) (char=? p #\$)))))
                  (or (= (+ i w) n) (not (nen036-word-char? (string-ref t (+ i w))))))
             #t)
            (else (loop (+ i 1)))))))

(define (nen036-attr-name e a) (string-append (nen-str (qualified-name e)) "." (nen-str (property a 'name ""))))
(define (nen036-has-attr? e name)
  (pair? (nen-filter (lambda (a) (string=? (string-downcase (nen-str (property a 'name ""))) (string-downcase name)))
                     (part e 'attributes '()))))
(define (nen036-indexed? e name)
  (pair? (nen-filter (lambda (ia) (let ((r (property ia 'attribute #f)))
                                (nen036-ends? (nen-str (if (ref? r) (qualified-name r) r)) (string-append "." (string-downcase name)))))
                     (nen-append-map (lambda (i) (part i 'attributes '())) (part e 'indexes '())))))

;; The kind of sensitive data an attribute holds, or #f: bsn, free text, dob, contact, name.
(define (nen036-kind e a)
  (let ((n (property a 'name "")) (dossier (nen-dossier? e)))
    (cond ((nen036-derived? a) #f)
          ((nen-any-word? n nen036-bsn-words) 'bsn)
          ((not dossier) #f)
          ((and (nen036-contact?) (nen-any-word? n nen036-dob-words)) 'dob)
          ((and (nen036-contact?) (nen-any-word? n nen036-contact-words)) 'contact)
          ((nen-any-word? n nen036-name-words) (if (nen036-names?) 'name #f))
          ((and (nen036-health?) (not (nen-identity? e)) (nen036-string? a)
                (let ((l (nen036-length a))) (or (= l 0) (>= l 100))))
           'free-text)
          (else #f))))

(define (nen036-scope-entities)
  (nen-filter nen-persistent?
              (nen-append-map nen-entities-of (nen-filter (lambda (m) (not (nen-log-module? m))) (nen-app-modules)))))

;; (a), (b), (c) per entity.
(define (nen036-label kind)
  (cdr (assq kind '((bsn . "a BSN") (dob . "a date of birth") (contact . "address or contact details")
                    (name . "a name (name_search=exact-hash)") (free-text . "dossier free text")))))
(define (nen036-entity-findings e)
  (let* ((attrs (part e 'attributes '()))
         (names (nen-filter (lambda (a) (and (nen036-names?) (nen-dossier? e) (not (nen036-derived? a))
                                             (nen-any-word? (property a 'name "") nen036-name-words)))
                            attrs)))
    (append
     (nen-append-map
      (lambda (a)
        (let ((kind (nen036-kind e a)) (an (nen036-attr-name e a)))
          (append
           (if (and kind (not (nen036-encrypted? a)))
               (list (nen-finding "NEN036" (nen036-soft) an
                                  (string-append "persistent attribute holds " (nen036-label kind)
                                                 " in plain text (a database backup exposes it): encrypt it with the"
                                                 " Encryption module in a before-commit, store it as String, mark it "
                                                 nen036-encrypted-marker
                                                 (if (memq kind '(bsn)) (string-append " and add " (nen-str (property a 'name)) "Hash (HMAC blind index) for full-BSN search") "")
                                                 " (skill field-encryption)")
                                  "8.24/5.34"))
               '())
           (if (and (nen036-encrypted? a) (not (nen036-string? a)))
               (list (nen-finding "NEN036" 'error an "marked [ENCRYPTED] but not a String: AES output is text; store the value as an encrypted String (a date as ISO text)" "8.24"))
               '())
           (if (and (nen036-encrypted? a) (nen036-string? a) (let ((l (nen036-length a))) (and (> l 0) (< l 200))))
               (list (nen-finding "NEN036" 'warning an "encrypted String shorter than 200 characters: the ciphertext (prefix, IV, tag, base64) is longer than the value; use 200+ or unlimited" "8.24"))
               '())
           (if (and (eq? kind 'bsn) (nen036-encrypted? a))
               (let ((h (string-append (nen-str (property a 'name)) "Hash")))
                 (cond ((not (nen036-has-attr? e h))
                        (list (nen-finding "NEN036" (nen036-soft) an
                                           (string-append "encrypted BSN without blind index " h ": add " h
                                                          " (String, HMAC-SHA256 with its own key, indexed) so a full-BSN search works")
                                           "8.24")))
                       ((not (nen036-indexed? e h))
                        (list (nen-finding "NEN036" 'warning an (string-append "blind index " h " is in no index: add one (searches by full BSN)") "8.24")))
                       (else '())))
               '()))))
      attrs)
     (if (and (pair? names)
              (pair? (nen-filter nen036-encrypted? names))
              (null? (nen-filter (lambda (a) (nen036-has-attr? e (string-append (nen-str (property a 'name)) "Hash"))) names)))
         (list (nen-finding "NEN036" (nen036-soft) (qualified-name e)
                            "name_search=exact-hash: names are encrypted but no <Name>Hash on the (normalised) surname: add one so an exact name search works"
                            "8.24"))
         '()))))

;; Encrypted attributes per entity: list of (entity-name . (attribute-name ...)).
(define (nen036-encrypted-table)
  (map (lambda (e) (cons (qualified-name e)
                         (map (lambda (a) (nen-str (property a 'name ""))) (nen-filter nen036-encrypted? (part e 'attributes '())))))
       (nen036-scope-entities)))
(define (nen036-encrypted-qnames table)
  (nen-append-map (lambda (p) (map (lambda (n) (string-append (nen-str (car p)) "." n)) (cdr p))) table))

;; (d) XPath or sort on an encrypted attribute of the source entity (or named with its entity path).
(define (nen036-xpath-hit table ent xp)
  (let ((p (and ent (assq ent table))))
    (let loop ((ns (if p (cdr p) '())))
      (cond ((null? ns) #f) ((nen036-token? xp (car ns)) (car ns)) (else (loop (cdr ns)))))))
(define (nen036-sort-hit qnames src)
  (let loop ((rs (descendants src 'DomainModels$AttributeRef)))
    (cond ((null? rs) #f)
          ((member (nen-str (property (car rs) 'attribute "")) qnames) (nen-str (property (car rs) 'attribute "")))
          (else (loop (cdr rs))))))
(define (nen036-xpath-finding doc what attr ent)
  (nen-finding "NEN036" 'error doc
               (string-append what " on encrypted " (nen-str ent) "." attr
                              ": it never matches (every encryption has a fresh IV); search on " attr "Hash (blind index)"
                              " or decrypt after a narrower retrieve")
               "8.24"))
(define (nen036-xpath-findings table)
  (let ((qnames (nen036-encrypted-qnames table)))
    (if (null? qnames) '()
        (append
         (nen-append-map
          (lambda (f)
            (nen-append-map
             (lambda (s)
               (let* ((ent (property s 'entity #f)) (hit (nen036-xpath-hit table ent (property s 'xPathConstraint "")))
                      (srt (nen036-sort-hit qnames s)))
                 (append (if hit (list (nen036-xpath-finding (qualified-name f) "XPath" hit ent)) '())
                         (if srt (list (nen-finding "NEN036" 'error (qualified-name f)
                                                    (string-append "sort on encrypted " srt ": the order of ciphertexts is meaningless")
                                                    "8.24"))
                             '()))))
             (descendants f 'Microflows$DatabaseRetrieveSource)))
          (nen-docs 'Microflow))
         (nen-append-map
          (lambda (pg)
            (nen-append-map
             (lambda (src)
               (let* ((er (property src 'entityRef #f)) (ent (and er (property er 'entity #f)))
                      (hit (nen036-xpath-hit table ent (property src 'xPathConstraint ""))))
                 (if hit (list (nen036-xpath-finding (qualified-name pg) "page data source XPath" hit ent)) '())))
             (nen-xpath-sources pg)))
          (append (nen-docs 'Page) (nen-docs 'Snippet)))
         (nen-append-map
          (lambda (e)
            (nen-append-map
             (lambda (rule)
               (let ((hit (nen036-xpath-hit table (qualified-name e) (property rule 'xPathConstraint ""))))
                 (if hit (list (nen036-xpath-finding (qualified-name e) "access rule XPath" hit (qualified-name e))) '())))
             (part e 'accessRules '())))
          (nen036-scope-entities))))))

;; (e) callable microflow that decrypts without logging.
(define (nen036-decrypt-findings)
  (let ((table (nen-flow-table)))
    (nen-append-map
     (lambda (mf)
       (if (and (pair? (property mf 'allowedModuleRoles '()))
                (nen-calls-word? mf '("decrypt") table 3)
                (not (nen-calls-word? mf nen-btg-log-words table 3)))
           (list (nen-finding "NEN036" 'error (qualified-name mf)
                              "callable by a user role and decrypts patient data without logging an inzage: decrypt only in the copy sub-microflow of a [DOSSIER-VIEW] flow, or in a REST/export flow that logs"
                              "8.24/8.15"))
           '()))
     (nen-docs 'Microflow))))

;; (f) key constants with a default value.
(define (nen036-key-constant? m c)
  (let ((n (nen-str (property c 'name ""))))
    (or (and (string=? (nen-str (property m 'name "")) "Encryption") (nen-has? n "encryptionkey"))
        (and (nen-any-word? n nen036-key-words)
             (not (and (not (property m 'fromAppStore #f)) (nen-any-word? n nen036-nen008-words)))))))
(define (nen036-key-findings)
  (nen-append-map
   (lambda (m)
     (nen-append-map
      (lambda (c)
        (if (and (nen036-key-constant? m c) (not (string=? (nen-str (property c 'defaultValue "")) "")))
            (list (nen-finding "NEN036" 'error (qualified-name c)
                               "encryption key constant has a default value: the key would ship in every package and sit in git next to the backups it protects; clear it and set it per environment"
                               "8.24/8.9"))
            '()))
      (documents 'Constant (string->symbol (nen-str (property m 'name ""))))))
   (nen-filter (lambda (m) (not (string=? (nen-str (property m 'name "")) "System"))) (modules))))

;; (g) plain BSN handed to the NEN 7513 log.
(define (nen036-log-findings)
  (nen-append-map
   (lambda (f)
     (nen-append-map
      (lambda (pm)
        (let ((p (nen-str (property pm 'parameter ""))) (arg (nen-str (property pm 'argument ""))))
          (if (and (nen-has? p (string-append nen-log-module "."))
                   (or (nen036-ends? p ".identificator") (nen036-ends? p ".identificatoren"))
                   (nen-any-word? arg nen036-bsn-words)
                   (not (nen-has? arg "hash")))
              (list (nen-finding "NEN036" (nen036-soft) (qualified-name f)
                                 (string-append "passes " arg " to the NEN 7513 log: the log would keep the BSN in plain text;"
                                                " pass the blind index (BSNHash) with IdentificatorType 'BSN-HMAC'")
                                 "8.24/NEN 7513"))
              '())))
      (descendants f 'Microflows$MicroflowCallParameterMapping)))
   (nen-docs 'Microflow)))

(define (nen036)
  (let ((table (nen036-encrypted-table)))
    (append
     (if (nen036-none?)
         (list (nen-finding "NEN036" 'error "field-encryption"
                            "field_encryption=none-with-reason: sensitive fields stay unencrypted, so a database backup exposes them; a person records the exception (checks/exceptions.tsv: NEN036, target field-encryption, reason with a reference to docs/risicoanalyse.md)"
                            "8.24"))
         '())
     (nen-append-map nen036-entity-findings (nen036-scope-entities))
     (nen036-xpath-findings table)
     (nen036-decrypt-findings)
     (nen036-key-findings)
     (nen036-log-findings))))
