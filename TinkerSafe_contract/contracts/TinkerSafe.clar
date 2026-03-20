;; TinkerSafe - Toy Manufacturing Compliance Engine
;; Safety testing, material sourcing, and regulatory sign-off in a single verifiable record.
;; All records are immutable once finalized and anchored to Stacks block height.

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED        (err u100))
(define-constant ERR-ALREADY-EXISTS        (err u101))
(define-constant ERR-NOT-FOUND             (err u102))
(define-constant ERR-INVALID-STATUS        (err u103))
(define-constant ERR-INVALID-PARAM         (err u104))
(define-constant ERR-ALREADY-FINALIZED     (err u105))
(define-constant ERR-TESTS-INCOMPLETE      (err u106))
(define-constant ERR-MATERIALS-INCOMPLETE  (err u107))
(define-constant ERR-NOT-INSPECTOR         (err u108))
(define-constant ERR-NOT-MANUFACTURER      (err u109))
(define-constant ERR-RECORD-EXPIRED        (err u110))
(define-constant ERR-DUPLICATE-TEST        (err u111))
(define-constant ERR-TEST-FAILED           (err u112))

;; Product status codes
(define-constant STATUS-DRAFT        u0)
(define-constant STATUS-UNDER-REVIEW u1)
(define-constant STATUS-APPROVED     u2)
(define-constant STATUS-REJECTED     u3)
(define-constant STATUS-RECALLED     u4)

;; Test result codes
(define-constant RESULT-PENDING u0)
(define-constant RESULT-PASS    u1)
(define-constant RESULT-FAIL    u2)
(define-constant RESULT-WAIVED  u3)

;; Safety test type identifiers (bitmask positions for required-tests tracking)
(define-constant TEST-MECHANICAL    u1)
(define-constant TEST-CHEMICAL      u2)
(define-constant TEST-FLAMMABILITY  u4)
(define-constant TEST-ELECTRICAL    u8)
(define-constant TEST-CHOKING       u16)
(define-constant TEST-NOISE         u32)

;; Compliance standards
(define-constant STANDARD-ASTM-F963  u1)   ;; US toy safety standard
(define-constant STANDARD-EN71       u2)   ;; EU toy safety standard
(define-constant STANDARD-ISO-8124   u4)   ;; International toy safety
(define-constant STANDARD-CPSC       u8)   ;; US Consumer Product Safety

;; Age rating codes
(define-constant AGE-0-PLUS  u0)
(define-constant AGE-3-PLUS  u3)
(define-constant AGE-6-PLUS  u6)
(define-constant AGE-8-PLUS  u8)
(define-constant AGE-14-PLUS u14)

;; Maximum validity period in blocks (~1 year at ~10 min/block)
(define-constant MAX-VALIDITY-BLOCKS u52560)

;; ============================================================
;; DATA MAPS AND VARS
;; ============================================================

;; Sequence counters
(define-data-var product-id-nonce      uint u0)
(define-data-var test-record-nonce     uint u0)
(define-data-var material-record-nonce uint u0)

;; Registry of approved inspectors (labs and regulatory bodies)
(define-map inspectors
  { inspector: principal }
  {
    name:            (string-ascii 128),
    accreditation:   (string-ascii 128),
    standards-mask:  uint,              ;; bitmask of standards this inspector can certify
    active:          bool,
    registered-at:   uint,
    registered-by:   principal
  }
)

;; Registry of approved manufacturers
(define-map manufacturers
  { manufacturer: principal }
  {
    company-name:    (string-ascii 128),
    country:         (string-ascii 64),
    license-number:  (string-ascii 64),
    active:          bool,
    registered-at:   uint,
    registered-by:   principal
  }
)

;; Registry of approved material suppliers
(define-map suppliers
  { supplier: principal }
  {
    company-name:   (string-ascii 128),
    country:        (string-ascii 64),
    certifications: (string-ascii 256),
    active:         bool,
    registered-at:  uint,
    registered-by:  principal
  }
)

;; Core product compliance record
(define-map products
  { product-id: uint }
  {
    manufacturer:       principal,
    product-name:       (string-ascii 128),
    model-number:       (string-ascii 64),
    description:        (string-ascii 256),
    age-rating:         uint,
    target-markets:     uint,           ;; bitmask of standards/markets targeted
    required-tests:     uint,           ;; bitmask of required test types
    tests-passed:       uint,           ;; bitmask of test types that have passed
    material-count:     uint,           ;; number of materials declared
    materials-approved: uint,           ;; number of materials that passed sourcing check
    status:             uint,
    created-at:         uint,
    submitted-at:       uint,
    finalized-at:       uint,
    valid-until:        uint,           ;; block height when approval expires
    final-inspector:    (optional principal),
    rejection-reason:   (string-ascii 256),
    ipfs-hash:          (string-ascii 128)  ;; optional off-chain document reference
  }
)

;; Index: manufacturer -> list of product IDs
(define-map manufacturer-product-count
  { manufacturer: principal }
  { count: uint }
)

(define-map manufacturer-products
  { manufacturer: principal, index: uint }
  { product-id: uint }
)

;; Safety test records
(define-map safety-tests
  { test-id: uint }
  {
    product-id:    uint,
    test-type:     uint,              ;; one of the TEST-* constants
    test-name:     (string-ascii 128),
    standard:      uint,             ;; STANDARD-* constant
    inspector:     principal,
    result:        uint,             ;; RESULT-* constant
    score:         uint,             ;; 0-100 score where applicable
    notes:         (string-ascii 256),
    test-date:     uint,             ;; block height at test submission
    waiver-reason: (string-ascii 256)
  }
)

;; Index: product -> test records
(define-map product-test-count
  { product-id: uint }
  { count: uint }
)

(define-map product-tests
  { product-id: uint, index: uint }
  { test-id: uint }
)

;; Track which test types have been submitted per product (prevent duplicates)
(define-map product-test-type-submitted
  { product-id: uint, test-type: uint }
  { test-id: uint }
)

;; Material sourcing records
(define-map material-records
  { material-id: uint }
  {
    product-id:        uint,
    material-name:     (string-ascii 128),
    material-type:     (string-ascii 64),  ;; e.g. "plastic", "paint", "fabric"
    supplier:          principal,
    origin-country:    (string-ascii 64),
    substance-report:  (string-ascii 256), ;; RoHS/REACH declaration reference
    approved:          bool,
    approved-by:       (optional principal),
    approved-at:       uint,
    rejection-reason:  (string-ascii 256),
    declared-at:       uint
  }
)

;; Index: product -> material records
(define-map product-material-count
  { product-id: uint }
  { count: uint }
)

(define-map product-materials
  { product-id: uint, index: uint }
  { material-id: uint }
)

;; Regulatory sign-off log (append-only per product)
(define-map regulatory-signoffs
  { product-id: uint, signoff-index: uint }
  {
    inspector:  principal,
    standard:   uint,
    comment:    (string-ascii 256),
    signed-at:  uint,
    approved:   bool
  }
)

(define-map product-signoff-count
  { product-id: uint }
  { count: uint }
)

;; Recall log
(define-map recall-records
  { product-id: uint }
  {
    recalled-by: principal,
    reason:      (string-ascii 256),
    recall-ref:  (string-ascii 128),
    recalled-at: uint
  }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-active-inspector (who principal))
  (match (map-get? inspectors { inspector: who })
    entry (get active entry)
    false
  )
)

(define-private (is-active-manufacturer (who principal))
  (match (map-get? manufacturers { manufacturer: who })
    entry (get active entry)
    false
  )
)

(define-private (is-active-supplier (who principal))
  (match (map-get? suppliers { supplier: who })
    entry (get active entry)
    false
  )
)

(define-private (get-product-status (product-id uint))
  (match (map-get? products { product-id: product-id })
    p (get status p)
    u999
  )
)

(define-private (is-product-manufacturer (product-id uint) (who principal))
  (match (map-get? products { product-id: product-id })
    p (is-eq (get manufacturer p) who)
    false
  )
)

(define-private (all-tests-passed (product-id uint))
  (match (map-get? products { product-id: product-id })
    p (is-eq (get required-tests p) (get tests-passed p))
    false
  )
)

(define-private (all-materials-approved (product-id uint))
  (match (map-get? products { product-id: product-id })
    p (is-eq (get material-count p) (get materials-approved p))
    false
  )
)

(define-private (next-product-id)
  (let ((nonce (var-get product-id-nonce)))
    (var-set product-id-nonce (+ nonce u1))
    nonce
  )
)

(define-private (next-test-id)
  (let ((nonce (var-get test-record-nonce)))
    (var-set test-record-nonce (+ nonce u1))
    nonce
  )
)

(define-private (next-material-id)
  (let ((nonce (var-get material-record-nonce)))
    (var-set material-record-nonce (+ nonce u1))
    nonce
  )
)

(define-private (add-manufacturer-product-index (mfr principal) (pid uint))
  (let (
    (current-count (default-to u0
      (get count (map-get? manufacturer-product-count { manufacturer: mfr }))))
  )
    (map-set manufacturer-product-count { manufacturer: mfr } { count: (+ current-count u1) })
    (map-set manufacturer-products
      { manufacturer: mfr, index: current-count }
      { product-id: pid }
    )
  )
)

(define-private (add-product-test-index (pid uint) (tid uint))
  (let (
    (current-count (default-to u0
      (get count (map-get? product-test-count { product-id: pid }))))
  )
    (map-set product-test-count { product-id: pid } { count: (+ current-count u1) })
    (map-set product-tests
      { product-id: pid, index: current-count }
      { test-id: tid }
    )
  )
)

(define-private (add-product-material-index (pid uint) (mid uint))
  (let (
    (current-count (default-to u0
      (get count (map-get? product-material-count { product-id: pid }))))
  )
    (map-set product-material-count { product-id: pid } { count: (+ current-count u1) })
    (map-set product-materials
      { product-id: pid, index: current-count }
      { material-id: mid }
    )
  )
)

(define-private (add-signoff-index (pid uint))
  (let (
    (current-count (default-to u0
      (get count (map-get? product-signoff-count { product-id: pid }))))
  )
    (map-set product-signoff-count { product-id: pid } { count: (+ current-count u1) })
    current-count
  )
)

;; Record a passing test type via bitmask OR
(define-private (record-test-pass (product-id uint) (test-type uint))
  (match (map-get? products { product-id: product-id })
    p
      (map-set products { product-id: product-id }
        (merge p { tests-passed: (bit-or (get tests-passed p) test-type) })
      )
    false
  )
)

;; ============================================================
;; ADMIN: INSPECTOR MANAGEMENT
;; ============================================================

;; Register a new accredited inspector or testing lab.
;; standards-mask is a bitmask of STANDARD-* values this inspector is authorized to certify.
(define-public (register-inspector
    (inspector      principal)
    (name           (string-ascii 128))
    (accreditation  (string-ascii 128))
    (standards-mask uint)
  )
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? inspectors { inspector: inspector })) ERR-ALREADY-EXISTS)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (asserts! (> standards-mask u0) ERR-INVALID-PARAM)
    (map-set inspectors
      { inspector: inspector }
      {
        name:           name,
        accreditation:  accreditation,
        standards-mask: standards-mask,
        active:         true,
        registered-at:  stacks-block-height,
        registered-by:  tx-sender
      }
    )
    (ok inspector)
  )
)

(define-public (deactivate-inspector (inspector principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? inspectors { inspector: inspector })
      entry
        (begin
          (map-set inspectors { inspector: inspector }
            (merge entry { active: false })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

(define-public (reactivate-inspector (inspector principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? inspectors { inspector: inspector })
      entry
        (begin
          (map-set inspectors { inspector: inspector }
            (merge entry { active: true })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; ============================================================
;; ADMIN: MANUFACTURER MANAGEMENT
;; ============================================================

(define-public (register-manufacturer
    (manufacturer   principal)
    (company-name   (string-ascii 128))
    (country        (string-ascii 64))
    (license-number (string-ascii 64))
  )
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? manufacturers { manufacturer: manufacturer })) ERR-ALREADY-EXISTS)
    (asserts! (> (len company-name) u0) ERR-INVALID-PARAM)
    (asserts! (> (len license-number) u0) ERR-INVALID-PARAM)
    (map-set manufacturers
      { manufacturer: manufacturer }
      {
        company-name:   company-name,
        country:        country,
        license-number: license-number,
        active:         true,
        registered-at:  stacks-block-height,
        registered-by:  tx-sender
      }
    )
    (ok manufacturer)
  )
)

(define-public (deactivate-manufacturer (manufacturer principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? manufacturers { manufacturer: manufacturer })
      entry
        (begin
          (map-set manufacturers { manufacturer: manufacturer }
            (merge entry { active: false })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

(define-public (reactivate-manufacturer (manufacturer principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? manufacturers { manufacturer: manufacturer })
      entry
        (begin
          (map-set manufacturers { manufacturer: manufacturer }
            (merge entry { active: true })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; ============================================================
;; ADMIN: SUPPLIER MANAGEMENT
;; ============================================================

(define-public (register-supplier
    (supplier       principal)
    (company-name   (string-ascii 128))
    (country        (string-ascii 64))
    (certifications (string-ascii 256))
  )
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? suppliers { supplier: supplier })) ERR-ALREADY-EXISTS)
    (asserts! (> (len company-name) u0) ERR-INVALID-PARAM)
    (map-set suppliers
      { supplier: supplier }
      {
        company-name:   company-name,
        country:        country,
        certifications: certifications,
        active:         true,
        registered-at:  stacks-block-height,
        registered-by:  tx-sender
      }
    )
    (ok supplier)
  )
)

(define-public (deactivate-supplier (supplier principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? suppliers { supplier: supplier })
      entry
        (begin
          (map-set suppliers { supplier: supplier }
            (merge entry { active: false })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

(define-public (reactivate-supplier (supplier principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? suppliers { supplier: supplier })
      entry
        (begin
          (map-set suppliers { supplier: supplier }
            (merge entry { active: true })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; ============================================================
;; MANUFACTURER: PRODUCT REGISTRATION
;; ============================================================

;; Register a new toy product for compliance review.
;; required-tests: bitmask of TEST-* constants applicable to this product.
;; target-markets: bitmask of STANDARD-* constants the product targets.
;; ipfs-hash: optional CID referencing off-chain technical documentation.
(define-public (register-product
    (product-name   (string-ascii 128))
    (model-number   (string-ascii 64))
    (description    (string-ascii 256))
    (age-rating     uint)
    (target-markets uint)
    (required-tests uint)
    (ipfs-hash      (string-ascii 128))
  )
  (let ((pid (next-product-id)))
    (asserts! (is-active-manufacturer tx-sender) ERR-NOT-MANUFACTURER)
    (asserts! (> (len product-name) u0) ERR-INVALID-PARAM)
    (asserts! (> (len model-number) u0) ERR-INVALID-PARAM)
    (asserts! (> required-tests u0) ERR-INVALID-PARAM)
    (asserts! (> target-markets u0) ERR-INVALID-PARAM)
    (map-set products
      { product-id: pid }
      {
        manufacturer:       tx-sender,
        product-name:       product-name,
        model-number:       model-number,
        description:        description,
        age-rating:         age-rating,
        target-markets:     target-markets,
        required-tests:     required-tests,
        tests-passed:       u0,
        material-count:     u0,
        materials-approved: u0,
        status:             STATUS-DRAFT,
        created-at:         stacks-block-height,
        submitted-at:       u0,
        finalized-at:       u0,
        valid-until:        u0,
        final-inspector:    none,
        rejection-reason:   "",
        ipfs-hash:          ipfs-hash
      }
    )
    (add-manufacturer-product-index tx-sender pid)
    (ok pid)
  )
)

;; Update IPFS document hash before submission (only manufacturer, only while DRAFT)
(define-public (update-product-ipfs-hash
    (product-id uint)
    (ipfs-hash  (string-ascii 128))
  )
  (begin
    (asserts! (is-product-manufacturer product-id tx-sender) ERR-NOT-MANUFACTURER)
    (asserts! (is-eq (get-product-status product-id) STATUS-DRAFT) ERR-INVALID-STATUS)
    (match (map-get? products { product-id: product-id })
      p
        (begin
          (map-set products { product-id: product-id }
            (merge p { ipfs-hash: ipfs-hash })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; Manufacturer submits a product for compliance review (DRAFT -> UNDER-REVIEW).
;; Once submitted, the product record can no longer be edited by the manufacturer.
(define-public (submit-product-for-review (product-id uint))
  (begin
    (asserts! (is-product-manufacturer product-id tx-sender) ERR-NOT-MANUFACTURER)
    (asserts! (is-eq (get-product-status product-id) STATUS-DRAFT) ERR-INVALID-STATUS)
    (match (map-get? products { product-id: product-id })
      p
        (begin
          (map-set products { product-id: product-id }
            (merge p {
              status:       STATUS-UNDER-REVIEW,
              submitted-at: stacks-block-height
            })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; ============================================================
;; MANUFACTURER: MATERIAL SOURCING DECLARATIONS
;; ============================================================

;; Declare a material used in the product.
;; May be called while the product is DRAFT or UNDER-REVIEW.
;; substance-report: a reference to the RoHS/REACH or equivalent declaration.
(define-public (declare-material
    (product-id       uint)
    (material-name    (string-ascii 128))
    (material-type    (string-ascii 64))
    (supplier         principal)
    (origin-country   (string-ascii 64))
    (substance-report (string-ascii 256))
  )
  (let (
    (mid (next-material-id))
    (current-status (get-product-status product-id))
  )
    (asserts! (is-product-manufacturer product-id tx-sender) ERR-NOT-MANUFACTURER)
    (asserts! (or (is-eq current-status STATUS-DRAFT)
                  (is-eq current-status STATUS-UNDER-REVIEW))
              ERR-INVALID-STATUS)
    (asserts! (is-active-supplier supplier) ERR-INVALID-PARAM)
    (asserts! (> (len material-name) u0) ERR-INVALID-PARAM)
    (asserts! (> (len material-type) u0) ERR-INVALID-PARAM)
    (map-set material-records
      { material-id: mid }
      {
        product-id:        product-id,
        material-name:     material-name,
        material-type:     material-type,
        supplier:          supplier,
        origin-country:    origin-country,
        substance-report:  substance-report,
        approved:          false,
        approved-by:       none,
        approved-at:       u0,
        rejection-reason:  "",
        declared-at:       stacks-block-height
      }
    )
    (add-product-material-index product-id mid)
    (match (map-get? products { product-id: product-id })
      p
        (map-set products { product-id: product-id }
          (merge p { material-count: (+ (get material-count p) u1) })
        )
      false
    )
    (ok mid)
  )
)

;; ============================================================
;; INSPECTOR: MATERIAL APPROVAL / REJECTION
;; ============================================================

;; Inspector approves a declared material sourcing record.
(define-public (approve-material (material-id uint))
  (begin
    (asserts! (is-active-inspector tx-sender) ERR-NOT-INSPECTOR)
    (match (map-get? material-records { material-id: material-id })
      mat
        (let ((pid (get product-id mat)))
          (asserts! (is-eq (get-product-status pid) STATUS-UNDER-REVIEW) ERR-INVALID-STATUS)
          (asserts! (not (get approved mat)) ERR-ALREADY-EXISTS)
          (map-set material-records { material-id: material-id }
            (merge mat {
              approved:    true,
              approved-by: (some tx-sender),
              approved-at: stacks-block-height
            })
          )
          (match (map-get? products { product-id: pid })
            p
              (map-set products { product-id: pid }
                (merge p { materials-approved: (+ (get materials-approved p) u1) })
              )
            false
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; Inspector flags a material record as non-compliant.
;; The manufacturer must declare a replacement material (new material-id).
(define-public (reject-material (material-id uint) (reason (string-ascii 256)))
  (begin
    (asserts! (is-active-inspector tx-sender) ERR-NOT-INSPECTOR)
    (asserts! (> (len reason) u0) ERR-INVALID-PARAM)
    (match (map-get? material-records { material-id: material-id })
      mat
        (let ((pid (get product-id mat)))
          (asserts! (is-eq (get-product-status pid) STATUS-UNDER-REVIEW) ERR-INVALID-STATUS)
          (map-set material-records { material-id: material-id }
            (merge mat { rejection-reason: reason })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; ============================================================
;; INSPECTOR: SAFETY TEST SUBMISSIONS
;; ============================================================

;; Inspector submits a safety test result for a product.
;;
;; Parameters:
;;   test-type     - one of the TEST-* bitmask constants
;;   standard      - one of the STANDARD-* constants
;;   result        - RESULT-PASS (u1), RESULT-FAIL (u2), or RESULT-WAIVED (u3)
;;   score         - 0-100 numeric score (u0 when not applicable)
;;   waiver-reason - required explanation when result is RESULT-WAIVED
;;
;; Each test-type may only be submitted once per product.
;; A PASS or WAIVED result adds the test-type bit to the products tests-passed bitmask.
(define-public (submit-test-result
    (product-id    uint)
    (test-type     uint)
    (test-name     (string-ascii 128))
    (standard      uint)
    (result        uint)
    (score         uint)
    (notes         (string-ascii 256))
    (waiver-reason (string-ascii 256))
  )
  (let ((tid (next-test-id)))
    (asserts! (is-active-inspector tx-sender) ERR-NOT-INSPECTOR)
    (asserts! (is-eq (get-product-status product-id) STATUS-UNDER-REVIEW) ERR-INVALID-STATUS)
    (asserts! (or (is-eq result RESULT-PASS)
                  (is-eq result RESULT-FAIL)
                  (is-eq result RESULT-WAIVED))
              ERR-INVALID-PARAM)
    (asserts! (<= score u100) ERR-INVALID-PARAM)
    (asserts! (> test-type u0) ERR-INVALID-PARAM)
    (asserts! (> standard u0) ERR-INVALID-PARAM)
    ;; Prevent duplicate test type submissions per product
    (asserts! (is-none (map-get? product-test-type-submitted
                { product-id: product-id, test-type: test-type }))
              ERR-DUPLICATE-TEST)
    (map-set safety-tests
      { test-id: tid }
      {
        product-id:    product-id,
        test-type:     test-type,
        test-name:     test-name,
        standard:      standard,
        inspector:     tx-sender,
        result:        result,
        score:         score,
        notes:         notes,
        test-date:     stacks-block-height,
        waiver-reason: waiver-reason
      }
    )
    (map-set product-test-type-submitted
      { product-id: product-id, test-type: test-type }
      { test-id: tid }
    )
    (add-product-test-index product-id tid)
    ;; PASS or WAIVED counts toward the required-tests bitmask
    (if (or (is-eq result RESULT-PASS) (is-eq result RESULT-WAIVED))
      (record-test-pass product-id test-type)
      false
    )
    (ok tid)
  )
)

;; ============================================================
;; INSPECTOR: REGULATORY SIGN-OFF
;; ============================================================

;; Inspector adds a regulatory sign-off entry for a specific standard.
;; Multiple inspectors can sign off on different standards for the same product.
;; These entries are append-only and form a verifiable audit trail.
(define-public (add-regulatory-signoff
    (product-id uint)
    (standard   uint)
    (comment    (string-ascii 256))
    (approved   bool)
  )
  (let ((signoff-index (add-signoff-index product-id)))
    (asserts! (is-active-inspector tx-sender) ERR-NOT-INSPECTOR)
    (asserts! (is-eq (get-product-status product-id) STATUS-UNDER-REVIEW) ERR-INVALID-STATUS)
    (asserts! (> standard u0) ERR-INVALID-PARAM)
    (map-set regulatory-signoffs
      { product-id: product-id, signoff-index: signoff-index }
      {
        inspector:  tx-sender,
        standard:   standard,
        comment:    comment,
        signed-at:  stacks-block-height,
        approved:   approved
      }
    )
    (ok signoff-index)
  )
)

;; ============================================================
;; INSPECTOR: FINAL APPROVAL / REJECTION
;; ============================================================

;; Inspector issues final APPROVED status for a product.
;; Prerequisites: all required tests must have passed and all materials must be approved.
;; validity-blocks: how many blocks the approval remains valid (max ~1 year).
(define-public (approve-product
    (product-id      uint)
    (validity-blocks uint)
  )
  (begin
    (asserts! (is-active-inspector tx-sender) ERR-NOT-INSPECTOR)
    (asserts! (is-eq (get-product-status product-id) STATUS-UNDER-REVIEW) ERR-INVALID-STATUS)
    (asserts! (all-tests-passed product-id) ERR-TESTS-INCOMPLETE)
    (asserts! (all-materials-approved product-id) ERR-MATERIALS-INCOMPLETE)
    (asserts! (> validity-blocks u0) ERR-INVALID-PARAM)
    (asserts! (<= validity-blocks MAX-VALIDITY-BLOCKS) ERR-INVALID-PARAM)
    (match (map-get? products { product-id: product-id })
      p
        (begin
          (map-set products { product-id: product-id }
            (merge p {
              status:           STATUS-APPROVED,
              finalized-at:     stacks-block-height,
              valid-until:      (+ stacks-block-height validity-blocks),
              final-inspector:  (some tx-sender),
              rejection-reason: ""
            })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; Inspector rejects a product, blocking it from receiving approval.
;; A rejected product cannot be re-submitted; a new product-id must be registered.
(define-public (reject-product
    (product-id uint)
    (reason     (string-ascii 256))
  )
  (begin
    (asserts! (is-active-inspector tx-sender) ERR-NOT-INSPECTOR)
    (asserts! (is-eq (get-product-status product-id) STATUS-UNDER-REVIEW) ERR-INVALID-STATUS)
    (asserts! (> (len reason) u0) ERR-INVALID-PARAM)
    (match (map-get? products { product-id: product-id })
      p
        (begin
          (map-set products { product-id: product-id }
            (merge p {
              status:           STATUS-REJECTED,
              finalized-at:     stacks-block-height,
              final-inspector:  (some tx-sender),
              rejection-reason: reason
            })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; ============================================================
;; RECALL
;; ============================================================

;; Contract owner or an active inspector can issue a safety recall on an APPROVED product.
;; recall-ref: external recall case reference number or identifier.
(define-public (recall-product
    (product-id uint)
    (reason     (string-ascii 256))
    (recall-ref (string-ascii 128))
  )
  (begin
    (asserts! (or (is-contract-owner) (is-active-inspector tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get-product-status product-id) STATUS-APPROVED) ERR-INVALID-STATUS)
    (asserts! (> (len reason) u0) ERR-INVALID-PARAM)
    (map-set recall-records
      { product-id: product-id }
      {
        recalled-by: tx-sender,
        reason:      reason,
        recall-ref:  recall-ref,
        recalled-at: stacks-block-height
      }
    )
    (match (map-get? products { product-id: product-id })
      p
        (begin
          (map-set products { product-id: product-id }
            (merge p { status: STATUS-RECALLED })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; ============================================================
;; READ-ONLY QUERIES
;; ============================================================

(define-read-only (get-product (product-id uint))
  (map-get? products { product-id: product-id })
)

;; Returns a human-readable status label for a product
(define-read-only (get-product-status-label (product-id uint))
  (let ((s (get-product-status product-id)))
    (if (is-eq s STATUS-DRAFT)        (ok "DRAFT")
    (if (is-eq s STATUS-UNDER-REVIEW) (ok "UNDER-REVIEW")
    (if (is-eq s STATUS-APPROVED)     (ok "APPROVED")
    (if (is-eq s STATUS-REJECTED)     (ok "REJECTED")
    (if (is-eq s STATUS-RECALLED)     (ok "RECALLED")
    (err "UNKNOWN"))))))
  )
)

;; Returns true only when a product is APPROVED and the approval has not expired
(define-read-only (is-product-valid (product-id uint))
  (match (map-get? products { product-id: product-id })
    p (and (is-eq (get status p) STATUS-APPROVED)
           (< stacks-block-height (get valid-until p)))
    false
  )
)

(define-read-only (get-safety-test (test-id uint))
  (map-get? safety-tests { test-id: test-id })
)

(define-read-only (get-material-record (material-id uint))
  (map-get? material-records { material-id: material-id })
)

(define-read-only (get-inspector (inspector principal))
  (map-get? inspectors { inspector: inspector })
)

(define-read-only (get-manufacturer (manufacturer principal))
  (map-get? manufacturers { manufacturer: manufacturer })
)

(define-read-only (get-supplier (supplier principal))
  (map-get? suppliers { supplier: supplier })
)

;; Retrieve a test record by its position in a product's test list
(define-read-only (get-product-test-count (product-id uint))
  (default-to u0 (get count (map-get? product-test-count { product-id: product-id })))
)

(define-read-only (get-product-test-at-index (product-id uint) (index uint))
  (match (map-get? product-tests { product-id: product-id, index: index })
    entry (map-get? safety-tests { test-id: (get test-id entry) })
    none
  )
)

;; Retrieve a material record by its position in a product's material list
(define-read-only (get-product-material-count (product-id uint))
  (default-to u0 (get count (map-get? product-material-count { product-id: product-id })))
)

(define-read-only (get-product-material-at-index (product-id uint) (index uint))
  (match (map-get? product-materials { product-id: product-id, index: index })
    entry (map-get? material-records { material-id: (get material-id entry) })
    none
  )
)

;; Retrieve a specific regulatory sign-off entry
(define-read-only (get-regulatory-signoff (product-id uint) (signoff-index uint))
  (map-get? regulatory-signoffs { product-id: product-id, signoff-index: signoff-index })
)

(define-read-only (get-regulatory-signoff-count (product-id uint))
  (default-to u0 (get count (map-get? product-signoff-count { product-id: product-id })))
)

;; Get the recall record for a product (if one exists)
(define-read-only (get-recall-record (product-id uint))
  (map-get? recall-records { product-id: product-id })
)

;; Retrieve a manufacturer's products by index
(define-read-only (get-manufacturer-product-count (manufacturer principal))
  (default-to u0
    (get count (map-get? manufacturer-product-count { manufacturer: manufacturer })))
)

(define-read-only (get-manufacturer-product-at-index (manufacturer principal) (index uint))
  (match (map-get? manufacturer-products { manufacturer: manufacturer, index: index })
    entry (map-get? products { product-id: (get product-id entry) })
    none
  )
)

;; Retrieve the test record for a specific test type on a product (if submitted)
(define-read-only (get-test-type-result (product-id uint) (test-type uint))
  (match (map-get? product-test-type-submitted { product-id: product-id, test-type: test-type })
    entry (map-get? safety-tests { test-id: (get test-id entry) })
    none
  )
)

;; Check whether a specific test type has been satisfied (passed or waived)
(define-read-only (is-test-type-satisfied (product-id uint) (test-type uint))
  (match (map-get? products { product-id: product-id })
    p (is-eq test-type (bit-and (get tests-passed p) test-type))
    false
  )
)

;; Global counters
(define-read-only (get-total-products)
  (var-get product-id-nonce)
)

(define-read-only (get-total-tests)
  (var-get test-record-nonce)
)

(define-read-only (get-total-materials)
  (var-get material-record-nonce)
)
