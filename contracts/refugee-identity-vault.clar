;; RefugeID - Blockchain Refugee Identity Vault
;; A decentralized identity management system for refugees and displaced persons

;; ===== CONSTANTS =====

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_IDENTITY_NOT_FOUND (err u101))
(define-constant ERR_IDENTITY_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_INPUT (err u103))
(define-constant ERR_DOCUMENT_NOT_FOUND (err u104))
(define-constant ERR_VERIFICATION_NOT_FOUND (err u105))
(define-constant ERR_INSUFFICIENT_PERMISSIONS (err u106))
(define-constant ERR_INVALID_TRUST_LEVEL (err u107))

;; Trust levels for verifying organizations
(define-constant TRUST_LEVEL_GOVERNMENT u100)
(define-constant TRUST_LEVEL_UN_AGENCY u90)
(define-constant TRUST_LEVEL_NGO u70)
(define-constant TRUST_LEVEL_COMMUNITY u50)
(define-constant TRUST_LEVEL_INDIVIDUAL u30)

;; Document types
(define-constant DOC_TYPE_PASSPORT u1)
(define-constant DOC_TYPE_BIRTH_CERT u2)
(define-constant DOC_TYPE_REFUGEE_CARD u3)
(define-constant DOC_TYPE_MEDICAL_RECORD u4)
(define-constant DOC_TYPE_EDUCATION_CERT u5)
(define-constant DOC_TYPE_OTHER u99)

;; ===== DATA STRUCTURES =====

;; Main identity record
(define-map identities
  { identity-id: principal }
  {
    full-name: (string-ascii 100),
    date-of-birth: (string-ascii 10),
    country-of-origin: (string-ascii 50),
    biometric-hash: uint,
    emergency-contact: (optional (string-ascii 100)),
    registration-timestamp: uint,
    last-updated: uint,
    is-active: bool,
    privacy-level: uint,
    trust-score: uint
  }
)

;; Document storage
(define-map documents
  { identity-id: principal, document-id: uint }
  {
    document-type: uint,
    document-hash: (buff 32),
    issuer: (string-ascii 100),
    issue-date: (string-ascii 10),
    expiry-date: (optional (string-ascii 10)),
    verification-status: bool,
    uploaded-timestamp: uint
  }
)

;; Verification records
(define-map verifications
  { identity-id: principal, verification-id: uint }
  {
    verifier: principal,
    verifier-name: (string-ascii 100),
    verification-type: (string-ascii 50),
    trust-level: uint,
    verification-details: (string-ascii 200),
    timestamp: uint,
    is-valid: bool
  }
)

;; Authorized verifiers
(define-map authorized-verifiers
  { verifier: principal }
  {
    organization-name: (string-ascii 100),
    trust-level: uint,
    authorization-date: uint,
    is-active: bool
  }
)

;; Access permissions
(define-map access-permissions
  { identity-id: principal, accessor: principal }
  {
    permission-level: uint,
    granted-timestamp: uint,
    expiry-timestamp: (optional uint),
    is-active: bool
  }
)

;; Counters for unique IDs
(define-data-var document-counter uint u0)
(define-data-var verification-counter uint u0)

;; ===== HELPER FUNCTIONS =====

(define-private (increment-document-counter)
  (begin
    (var-set document-counter (+ (var-get document-counter) u1))
    (var-get document-counter)
  )
)

(define-private (increment-verification-counter)
  (begin
    (var-set verification-counter (+ (var-get verification-counter) u1))
    (var-get verification-counter)
  )
)

(define-private (calculate-trust-score (identity-id principal))
  (let (
    (verif-count u0)
    (total-trust u0)
  )
    ;; Simple trust calculation based on verification count and levels
    ;; In a real implementation, this would iterate through all verifications
    (default-to u0 (get trust-score (map-get? identities { identity-id: identity-id })))
  )
)

(define-private (is-valid-date (date-str (string-ascii 10)))
  ;; Simple date validation - in real implementation would be more robust
  (>= (len date-str) u8)
)

(define-private (is-authorized-caller (identity-id principal))
  (or
    (is-eq tx-sender identity-id)
    (is-eq tx-sender CONTRACT_OWNER)
    (is-some (map-get? authorized-verifiers { verifier: tx-sender }))
  )
)

;; ===== ADMINISTRATIVE FUNCTIONS =====

(define-public (authorize-verifier 
  (verifier principal) 
  (org-name (string-ascii 100)) 
  (trust-level uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= trust-level TRUST_LEVEL_GOVERNMENT) ERR_INVALID_TRUST_LEVEL)
    (ok (map-set authorized-verifiers
      { verifier: verifier }
      {
        organization-name: org-name,
        trust-level: trust-level,
        authorization-date: stacks-block-height,
        is-active: true
      }
    ))
  )
)

(define-public (revoke-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match (map-get? authorized-verifiers { verifier: verifier })
      verifier-data (ok (map-set authorized-verifiers
        { verifier: verifier }
        (merge verifier-data { is-active: false })
      ))
      ERR_VERIFICATION_NOT_FOUND
    )
  )
)

;; ===== CORE IDENTITY FUNCTIONS =====

(define-public (register-identity
  (full-name (string-ascii 100))
  (date-of-birth (string-ascii 10))
  (country-of-origin (string-ascii 50))
  (biometric-hash uint)
  (emergency-contact (optional (string-ascii 100))))
  (let (
    (identity-id tx-sender)
  )
    (asserts! (> (len full-name) u0) ERR_INVALID_INPUT)
    (asserts! (is-valid-date date-of-birth) ERR_INVALID_INPUT)
    (asserts! (> (len country-of-origin) u0) ERR_INVALID_INPUT)
    (asserts! (is-none (map-get? identities { identity-id: identity-id })) ERR_IDENTITY_ALREADY_EXISTS)
    
    (ok (map-set identities
      { identity-id: identity-id }
      {
        full-name: full-name,
        date-of-birth: date-of-birth,
        country-of-origin: country-of-origin,
        biometric-hash: biometric-hash,
        emergency-contact: emergency-contact,
        registration-timestamp: stacks-block-height,
        last-updated: stacks-block-height,
        is-active: true,
        privacy-level: u1,
        trust-score: u0
      }
    ))
  )
)

(define-public (update-identity
  (identity-id principal)
  (full-name (optional (string-ascii 100)))
  (emergency-contact (optional (string-ascii 100)))
  (privacy-level (optional uint)))
  (begin
    (asserts! (is-authorized-caller identity-id) ERR_UNAUTHORIZED)
    (match (map-get? identities { identity-id: identity-id })
      identity-data (ok (map-set identities
        { identity-id: identity-id }
        (merge identity-data {
          full-name: (default-to (get full-name identity-data) full-name),
          emergency-contact: (match emergency-contact
            updated-contact (some updated-contact)
            (get emergency-contact identity-data)),
          privacy-level: (default-to (get privacy-level identity-data) privacy-level),
          last-updated: stacks-block-height
        })
      ))
      ERR_IDENTITY_NOT_FOUND
    )
  )
)

(define-read-only (get-identity (identity-id principal))
  (match (map-get? identities { identity-id: identity-id })
    identity-data (some identity-data)
    none
  )
)

(define-read-only (get-public-identity (identity-id principal))
  (match (map-get? identities { identity-id: identity-id })
    identity-data 
      (if (>= (get privacy-level identity-data) u2)
        (some {
          full-name: (get full-name identity-data),
          country-of-origin: (get country-of-origin identity-data),
          registration-timestamp: (get registration-timestamp identity-data),
          trust-score: (get trust-score identity-data),
          is-active: (get is-active identity-data)
        })
        none
      )
    none
  )
)

;; ===== DOCUMENT MANAGEMENT =====

(define-public (add-document
  (identity-id principal)
  (document-type uint)
  (document-hash (buff 32))
  (issuer (string-ascii 100))
  (issue-date (string-ascii 10))
  (expiry-date (optional (string-ascii 10))))
  (let (
    (doc-id (increment-document-counter))
  )
    (asserts! (is-authorized-caller identity-id) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? identities { identity-id: identity-id })) ERR_IDENTITY_NOT_FOUND)
    (asserts! (<= document-type DOC_TYPE_OTHER) ERR_INVALID_INPUT)
    (asserts! (> (len issuer) u0) ERR_INVALID_INPUT)
    (asserts! (is-valid-date issue-date) ERR_INVALID_INPUT)
    
    (ok (map-set documents
      { identity-id: identity-id, document-id: doc-id }
      {
        document-type: document-type,
        document-hash: document-hash,
        issuer: issuer,
        issue-date: issue-date,
        expiry-date: expiry-date,
        verification-status: false,
        uploaded-timestamp: stacks-block-height
      }
    ))
  )
)

(define-public (verify-document
  (identity-id principal)
  (document-id uint)
  (is-verified bool))
  (begin
    (asserts! (is-some (map-get? authorized-verifiers { verifier: tx-sender })) ERR_UNAUTHORIZED)
    (match (map-get? documents { identity-id: identity-id, document-id: document-id })
      document-data (ok (map-set documents
        { identity-id: identity-id, document-id: document-id }
        (merge document-data { verification-status: is-verified })
      ))
      ERR_DOCUMENT_NOT_FOUND
    )
  )
)

(define-read-only (get-document-info 
  (identity-id principal) 
  (document-id uint))
  (map-get? documents { identity-id: identity-id, document-id: document-id })
)

;; ===== VERIFICATION SYSTEM =====

(define-public (add-verification
  (identity-id principal)
  (verification-type (string-ascii 50))
  (verification-details (string-ascii 200)))
  (let (
    (verif-id (increment-verification-counter))
    (verifier-info (unwrap! (map-get? authorized-verifiers { verifier: tx-sender }) ERR_UNAUTHORIZED))
  )
    (asserts! (is-some (map-get? identities { identity-id: identity-id })) ERR_IDENTITY_NOT_FOUND)
    (asserts! (get is-active verifier-info) ERR_UNAUTHORIZED)
    
    (map-set verifications
      { identity-id: identity-id, verification-id: verif-id }
      {
        verifier: tx-sender,
        verifier-name: (get organization-name verifier-info),
        verification-type: verification-type,
        trust-level: (get trust-level verifier-info),
        verification-details: verification-details,
        timestamp: stacks-block-height,
        is-valid: true
      }
    )
    
    ;; Update trust score
    (match (map-get? identities { identity-id: identity-id })
      identity-data (map-set identities
        { identity-id: identity-id }
        (merge identity-data { 
          trust-score: (+ (get trust-score identity-data) (/ (get trust-level verifier-info) u10)),
          last-updated: stacks-block-height
        })
      )
      false
    )
    
    (ok verif-id)
  )
)

(define-read-only (get-verification 
  (identity-id principal) 
  (verification-id uint))
  (map-get? verifications { identity-id: identity-id, verification-id: verification-id })
)

(define-read-only (get-verifier-info (verifier principal))
  (map-get? authorized-verifiers { verifier: verifier })
)

;; ===== ACCESS CONTROL =====

(define-public (grant-access
  (identity-id principal)
  (accessor principal)
  (permission-level uint)
  (expiry-timestamp (optional uint)))
  (begin
    (asserts! (is-eq tx-sender identity-id) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? identities { identity-id: identity-id })) ERR_IDENTITY_NOT_FOUND)
    (asserts! (<= permission-level u3) ERR_INVALID_INPUT)
    
    (ok (map-set access-permissions
      { identity-id: identity-id, accessor: accessor }
      {
        permission-level: permission-level,
        granted-timestamp: stacks-block-height,
        expiry-timestamp: expiry-timestamp,
        is-active: true
      }
    ))
  )
)

(define-public (revoke-access
  (identity-id principal)
  (accessor principal))
  (begin
    (asserts! (is-eq tx-sender identity-id) ERR_UNAUTHORIZED)
    (match (map-get? access-permissions { identity-id: identity-id, accessor: accessor })
      permission-data (ok (map-set access-permissions
        { identity-id: identity-id, accessor: accessor }
        (merge permission-data { is-active: false })
      ))
      ERR_INSUFFICIENT_PERMISSIONS
    )
  )
)

(define-read-only (get-access-permission 
  (identity-id principal) 
  (accessor principal))
  (map-get? access-permissions { identity-id: identity-id, accessor: accessor })
)

;; ===== EMERGENCY FUNCTIONS =====

(define-public (emergency-deactivate (identity-id principal))
  (begin
    (asserts! (is-eq tx-sender identity-id) ERR_UNAUTHORIZED)
    (match (map-get? identities { identity-id: identity-id })
      identity-data (ok (map-set identities
        { identity-id: identity-id }
        (merge identity-data { 
          is-active: false,
          last-updated: stacks-block-height
        })
      ))
      ERR_IDENTITY_NOT_FOUND
    )
  )
)

(define-public (emergency-reactivate (identity-id principal))
  (begin
    (asserts! (is-eq tx-sender identity-id) ERR_UNAUTHORIZED)
    (match (map-get? identities { identity-id: identity-id })
      identity-data (ok (map-set identities
        { identity-id: identity-id }
        (merge identity-data { 
          is-active: true,
          last-updated: stacks-block-height
        })
      ))
      ERR_IDENTITY_NOT_FOUND
    )
  )
)

;; ===== UTILITY FUNCTIONS =====

(define-read-only (get-contract-info)
  {
    contract-owner: CONTRACT_OWNER,
    document-counter: (var-get document-counter),
    verification-counter: (var-get verification-counter),
    current-block: stacks-block-height
  }
)

(define-read-only (validate-identity-exists (identity-id principal))
  (is-some (map-get? identities { identity-id: identity-id }))
)

(define-read-only (get-trust-score (identity-id principal))
  (match (map-get? identities { identity-id: identity-id })
    identity-data (get trust-score identity-data)
    u0
  )
)
