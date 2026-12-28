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
;;     Contract-mandated typed attribute (v0.3.5, proof pilot 9: the spec's interface contract required
;;     Zorg.Patient.Geboortedatum as DateTime): the typed attribute may stay when its documentation holds
;;     [ENCRYPTED-IN: <Companion>] and (1) <Companion> is a String attribute on the same entity marked [ENCRYPTED],
;;     (2) a before-commit event handler of the entity (its microflow or a callee, 2 levels down) changes the typed
;;     attribute to empty, so the database never keeps the plain value, and (3) for a BSN, <Attr>Hash or
;;     <Companion>Hash exists. Any condition missing: error. Plain storage stays an error.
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
;;     the blind index: the log would keep the BSN in plain text. Pass <Attr>Hash (skill inzage-logging). Also a BSN
;;     attribute or a variable named like a BSN passed as Zoekvraag (search terms are stored too). String literals are
;;     labels, not values ('Noodtoegang: zoeken op BSN' passes); a literal with an 8- or 9-digit number fails.
;; (h) only when an [ENCRYPTED] BSN exists (the log then holds blind indexes, IdentificatorType BSN-HMAC); proof
;;     pilot 9: both apps' privacy-officer search found nothing and one wrote the typed BSN into the log:
;;     - error: a microflow outside the log module retrieves NEN7513InzageLog.InzageEvent with an XPath on Identificator
;;       but neither calls an HMAC/blind-index action (2 levels down) nor compares with a *Hash value: it compares the
;;       typed BSN with stored HMACs and never matches;
;;     - error: a user role may open NEN7513InzageLog.Dossier_Overview or run ACT_Dossier_Zoeken (module 1.0): they
;;       search the typed identifier as entered and log it in plain text. Remove them, use an own lookup.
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

;; [ENCRYPTED-IN: <Companion>] on a contract-mandated typed attribute: the companion name, or #f.
(define nen036-in-marker "[encrypted-in:")
(define (nen036-encrypted-in a)
  (let* ((d (string-downcase (nen-str (property a 'documentation ""))))
         (raw (nen-str (property a 'documentation ""))))
    (let ((i (string-contains d nen036-in-marker)))
      (and i
           (let loop ((j (+ i (string-length nen036-in-marker))))
             (cond ((>= j (string-length raw)) #f)
                   ((char=? (string-ref raw j) #\]) (nen036-trim (substring raw (+ i (string-length nen036-in-marker)) j)))
                   (else (loop (+ j 1)))))))))
(define (nen036-trim s)
  (let* ((n (string-length s))
         (b (let loop ((i 0)) (if (and (< i n) (char-whitespace? (string-ref s i))) (loop (+ i 1)) i)))
         (e (let loop ((i n)) (if (and (> i b) (char-whitespace? (string-ref s (- i 1)))) (loop (- i 1)) i))))
    (substring s b e)))
(define (nen036-attr-named e name)
  (let ((xs (nen-filter (lambda (a) (string=? (string-downcase (nen-str (property a 'name ""))) (string-downcase name)))
                        (part e 'attributes '()))))
    (and (pair? xs) (car xs))))
;; Does the flow (or a flow it calls, depth levels down) change attribute aq (qualified name string) to empty?
(define (nen036-clears? flow aq table depth)
  (or (pair? (nen-filter (lambda (c) (and (string=? (nen-str (property c 'attribute "")) aq)
                                          (string=? (string-downcase (nen036-trim (nen-str (property c 'value "")))) "empty")))
                         (descendants flow 'Microflows$MemberChange)))
      (and (> depth 0)
           (let loop ((cs (nen-flow-callees flow)))
             (cond ((null? cs) #f)
                   ((and (car cs) (assq (car cs) table)) => (lambda (p) (or (nen036-clears? (cdr p) aq table (- depth 1)) (loop (cdr cs)))))
                   (else (loop (cdr cs))))))))
;; Before-commit handler microflows of an entity (EventHandler moment Before, event Commit, the default).
(define (nen036-before-commit-flows e table)
  (nen-append-map (lambda (h) (let ((mf (property h 'microflow #f)))
                                (if (and mf (nen-has? (property h 'moment "") "before")
                                         (nen-has? (nen-str (property h 'event 'Commit)) "commit")
                                         (assq mf table))
                                    (list (cdr (assq mf table))) '())))
                  (part e 'eventHandlers '())))
;; Reasons why an [ENCRYPTED-IN] attribute is not accepted (empty list = accepted).
(define (nen036-in-reasons e a kind companion table)
  (let ((c (nen036-attr-named e companion)) (aq (nen036-attr-name e a)))
    (append
     (if (and c (nen036-string? c) (nen036-encrypted? c)) '()
         (list (string-append "companion " companion (if c " is not a String marked [ENCRYPTED]" " does not exist on the entity"))))
     (if (pair? (nen-filter (lambda (f) (nen036-clears? f aq table 2)) (nen036-before-commit-flows e table))) '()
         (list (string-append "no before-commit event handler changes " (nen-str (property a 'name)) " to empty, so the plain value is stored")))
     (if (or (not (eq? kind 'bsn)) (nen036-has-attr? e (string-append (nen-str (property a 'name)) "Hash"))
             (nen036-has-attr? e (string-append companion "Hash")))
         '()
         (list (string-append "no blind index " companion "Hash for the BSN"))))))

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
  (let* ((table (nen-flow-table))
         (attrs (part e 'attributes '()))
         (names (nen-filter (lambda (a) (and (nen036-names?) (nen-dossier? e) (not (nen036-derived? a))
                                             (nen-any-word? (property a 'name "") nen036-name-words)))
                            attrs)))
    (append
     (nen-append-map
      (lambda (a)
        (let* ((kind (nen036-kind e a)) (an (nen036-attr-name e a)) (in (nen036-encrypted-in a))
               (in-reasons (if (and kind in (not (nen036-encrypted? a))) (nen036-in-reasons e a kind in table) '())))
          (append
           (if (pair? in-reasons)
               (list (nen-finding "NEN036" (nen036-soft) an
                                  (string-append "marked [ENCRYPTED-IN: " in "] but " (string-join in-reasons "; ")
                                                 " (skill field-encryption, contract-mandated typed attribute)")
                                  "8.24/5.34"))
               '())
           (if (and kind (not in) (not (nen036-encrypted? a)))
               (list (nen-finding "NEN036" (nen036-soft) an
                                  (string-append "persistent attribute holds " (nen036-label kind)
                                                 " in plain text (a database backup exposes it): encrypt it with the"
                                                 " Encryption module in a before-commit, store it as String, mark it "
                                                 nen036-encrypted-marker
                                                 (if (memq kind '(bsn)) (string-append " and add " (nen-str (property a 'name)) "Hash (HMAC blind index) for full-BSN search") "")
                                                 (if (eq? kind 'dob) "; when the interface contract fixes a DateTime, keep it with [ENCRYPTED-IN: <Companion>] and a before-commit that clears it" "")
                                                 " (skill field-encryption)")
                                  "8.24/5.34"))
               '())
           (if (and (nen036-encrypted? a) (not (nen036-string? a)))
               (list (nen-finding "NEN036" 'error an "marked [ENCRYPTED] but not a String: AES output is text; store the value as an encrypted String (a date as ISO text), or, when the contract fixes the type, use [ENCRYPTED-IN: <Companion>]" "8.24"))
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
                         (map (lambda (a) (nen-str (property a 'name "")))
                              (nen-filter (lambda (a) (or (nen036-encrypted? a) (nen036-encrypted-in a))) (part e 'attributes '())))))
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
               (string-append what " on encrypted (or cleared [ENCRYPTED-IN]) " (nen-str ent) "." attr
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

;; (g) plain BSN handed to the NEN 7513 log. A constant label is no value (v0.3.5 review M03: the label
;; 'Noodtoegang: zoeken op BSN' that skill break-the-glass prescribes was flagged): string literals are removed before
;; the name test, and a literal itself only fails when it holds a BSN-shaped number (8 or 9 digits in a row).
(define (nen036-strip-literals s)
  (let loop ((cs (string->list s)) (in #f) (acc '()))
    (cond ((null? cs) (list->string (reverse acc)))
          ((char=? (car cs) #\')
           (if (and in (pair? (cdr cs)) (char=? (cadr cs) #\')) (loop (cddr cs) #t acc)
               (loop (cdr cs) (not in) (cons #\space acc))))
          (in (loop (cdr cs) #t acc))
          (else (loop (cdr cs) #f (cons (car cs) acc))))))
(define (nen036-digit? c) (and (char>=? c #\0) (char<=? c #\9)))
(define (nen036-bsn-literal? s)
  (let loop ((cs (string->list s)) (in #f) (run 0))
    (cond ((and (or (null? cs) (not (nen036-digit? (car cs)))) (>= run 8) (<= run 9)) #t)
          ((null? cs) #f)
          ((char=? (car cs) #\') (loop (cdr cs) (not in) 0))
          ((and in (nen036-digit? (car cs))) (loop (cdr cs) #t (+ run 1)))
          (else (loop (cdr cs) in 0)))))
(define (nen036-log-findings)
  (nen-append-map
   (lambda (f)
     (nen-append-map
      (lambda (pm)
        (let ((p (nen-str (property pm 'parameter ""))) (arg (nen-str (property pm 'argument ""))))
          (if (and (nen-has? p (string-append nen-log-module "."))
                   (or (nen036-ends? p ".identificator") (nen036-ends? p ".identificatoren") (nen036-ends? p ".zoekvraag"))
                   (let ((code (nen036-strip-literals arg)))
                     (or (and (nen-any-word? code nen036-bsn-words) (not (nen-has? code "hash")))
                         (nen036-bsn-literal? arg))))
              (list (nen-finding "NEN036" (nen036-soft) (qualified-name f)
                                 (string-append "passes " arg " to the NEN 7513 log: the log would keep the BSN in plain text;"
                                                (if (nen036-ends? p ".zoekvraag")
                                                    " Zoekvraag describes the search ('Zoeken op BSN'), never the number"
                                                    " pass the blind index (BSNHash) with IdentificatorType 'BSN-HMAC'"))
                                 "8.24/NEN 7513"))
              '())))
      (descendants f 'Microflows$MicroflowCallParameterMapping)))
   (nen-docs 'Microflow)))

;; (h) privacy-officer log search against the blind index.
(define (nen036-bsn-encrypted?)
  (pair? (nen-filter (lambda (e) (pair? (nen-filter (lambda (a) (and (nen036-encrypted? a) (eq? (nen036-kind e a) 'bsn)))
                                                    (part e 'attributes '()))))
                     (nen036-scope-entities))))
(define (nen036-logsearch-findings)
  (if (or (nen036-none?) (not (nen036-bsn-encrypted?))) '()
      (let ((table (nen-flow-table)) (held (nen-user-role-module-roles)))
        (append
         (nen-append-map
          (lambda (f)
            (if (and (not (string=? (nen036-module-of (qualified-name f)) nen-log-module))
                     (pair? (nen-filter (lambda (s) (and (eq? (property s 'entity #f) 'NEN7513InzageLog.InzageEvent)
                                                         (nen036-token? (property s 'xPathConstraint "") "Identificator")
                                                         (not (nen-has? (property s 'xPathConstraint "") "hash"))))
                                        (descendants f 'Microflows$DatabaseRetrieveSource)))
                     (not (nen-calls-word? f '("hmac" "blindindex") table 2)))
                (list (nen-finding "NEN036" 'error (qualified-name f)
                                   "searches NEN7513InzageLog.InzageEvent on Identificator without hashing the entered BSN: the log holds the blind index (BSN-HMAC), so the search never matches; normalise and HMAC the input with the blind-index key as the save does (skill inzage-logging)"
                                   "8.24/NEN 7513"))
                '()))
          (nen-docs 'Microflow))
         (nen-append-map
          (lambda (spec)
            (let* ((qn (car spec)) (type (cadr spec)) (prop (caddr spec))
                   (docs (if (memq (string->symbol nen-log-module) (nen-module-names))
                             (nen-filter (lambda (x) (eq? (qualified-name x) qn)) (documents type (string->symbol nen-log-module)))
                             '()))
                   (roles (if (pair? docs) (property (element (car docs) 1) prop '()) '()))
                   (open (nen-filter (lambda (r) (memq r held)) (if (list? roles) roles '()))))
              (if (pair? open)
                  (list (nen-finding "NEN036" 'error (nen-str qn)
                                     (string-append (nen-roles-str open)
                                                    " may use the module's per-patient log search, which searches the identifier as typed (the log holds BSN-HMAC, so it finds nothing) and logs it in plain text: remove it together with the dossierButton on Logcontrole_Overview (skill field-encryption, step 4) and give the privacy officer an own lookup that hashes the BSN")
                                     "8.24/NEN 7513"))
                  '())))
          '((NEN7513InzageLog.Dossier_Overview Page allowedRoles)
            (NEN7513InzageLog.ACT_Dossier_Zoeken Microflow allowedModuleRoles)))))))
(define (nen036-module-of name)
  (let ((s (nen-str name)))
    (let loop ((i 0))
      (cond ((>= i (string-length s)) s)
            ((char=? (string-ref s i) #\.) (substring s 0 i))
            (else (loop (+ i 1)))))))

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
     (nen036-log-findings)
     (nen036-logsearch-findings))))
