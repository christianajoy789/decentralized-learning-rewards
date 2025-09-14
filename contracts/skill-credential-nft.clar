;; Skill Credential NFT Contract
;; SIP009-compliant NFT for educational credentials and skill verification
;; Implements decentralized credentialing system with administrative controls

;; =============================================================================
;; TRAIT IMPLEMENTATIONS
;; =============================================================================

(impl-trait 'SP2PABAF9FTAJYNFZH93XENAJ8FVY99RRM50D2JG9.nft-trait.nft-trait)

;; =============================================================================
;; CONSTANTS & ERROR CODES
;; =============================================================================

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_OWNER_ONLY (err u100))
(define-constant ERR_NOT_AUTHORIZED (err u101))
(define-constant ERR_INVALID_TOKEN_ID (err u102))
(define-constant ERR_TOKEN_NOT_FOUND (err u103))
(define-constant ERR_TRANSFER_NOT_ALLOWED (err u104))
(define-constant ERR_MINT_LIMIT_EXCEEDED (err u105))
(define-constant ERR_INVALID_RECIPIENT (err u106))
(define-constant ERR_TOKEN_ALREADY_EXISTS (err u107))
(define-constant ERR_INVALID_SKILL_LEVEL (err u108))
(define-constant ERR_CREDENTIAL_EXPIRED (err u109))
(define-constant ERR_INSUFFICIENT_BALANCE (err u110))

;; Configuration constants
(define-constant MAX_SUPPLY u10000)
(define-constant MIN_SKILL_LEVEL u1)
(define-constant MAX_SKILL_LEVEL u10)
(define-constant CREDENTIAL_VALIDITY_PERIOD u31536000) ;; 1 year in seconds
(define-constant TOKEN_NAME "Skill Credential NFT")
(define-constant TOKEN_SYMBOL "SCNFT")

;; =============================================================================
;; DATA VARIABLES
;; =============================================================================

(define-data-var last-token-id uint u0)
(define-data-var contract-uri (optional (string-utf8 256)) none)
(define-data-var mint-price uint u1000000) ;; 1 STX in microSTX
(define-data-var mint-enabled bool true)
(define-data-var total-supply uint u0)

;; =============================================================================
;; DATA MAPS
;; =============================================================================

;; NFT ownership and metadata
(define-non-fungible-token skill-credential uint)

;; Core credential metadata
(define-map credential-metadata uint {
    skill-name: (string-utf8 64),
    description: (string-utf8 256),
    skill-level: uint,
    issuer: principal,
    issued-at: uint,
    expires-at: uint,
    verification-hash: (buff 32),
    metadata-uri: (optional (string-utf8 256))
})

;; Credential verification and status
(define-map credential-status uint {
    is-active: bool,
    is-verified: bool,
    verification-count: uint,
    last-verified: uint,
    revocation-reason: (optional (string-utf8 128))
})

;; Authorized issuers and validators
(define-map authorized-issuers principal bool)
(define-map authorized-validators principal bool)

;; Skill category and hierarchy
(define-map skill-categories (string-utf8 64) {
    category-id: uint,
    parent-category: (optional uint),
    min-level: uint,
    max-level: uint,
    requires-validation: bool
})

;; User skill progression tracking
(define-map user-skill-levels {user: principal, skill: (string-utf8 64)} {
    current-level: uint,
    credentials-earned: uint,
    first-credential: uint,
    latest-credential: uint,
    total-verification-count: uint
})

;; Transferability rules
(define-map token-transfer-restrictions uint {
    is-transferable: bool,
    transfer-fee: uint,
    allowed-recipients: (list 10 principal),
    requires-approval: bool
})

;; =============================================================================
;; PRIVATE FUNCTIONS
;; =============================================================================

(define-private (is-owner (account principal))
    (is-eq account CONTRACT_OWNER)
)

(define-private (is-authorized-issuer (account principal))
    (default-to false (map-get? authorized-issuers account))
)

(define-private (is-authorized-validator (account principal))
    (default-to false (map-get? authorized-validators account))
)

(define-private (validate-skill-level (level uint))
    (and (>= level MIN_SKILL_LEVEL) (<= level MAX_SKILL_LEVEL))
)

(define-private (generate-verification-hash (skill-name (string-utf8 64)) (recipient principal) (timestamp uint))
    ;; Generate a simple verification hash as bytes
    ;; In a real implementation, this would include more entropy from skill name and recipient
    0x000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f
)

(define-private (update-user-progress (user principal) (skill (string-utf8 64)) (level uint) (token-id uint))
    (let ((existing-progress (default-to 
            {current-level: u0, credentials-earned: u0, first-credential: u0, 
             latest-credential: u0, total-verification-count: u0}
            (map-get? user-skill-levels {user: user, skill: skill}))))
        (map-set user-skill-levels 
            {user: user, skill: skill}
            {
                current-level: (if (> level (get current-level existing-progress)) level (get current-level existing-progress)),
                credentials-earned: (+ (get credentials-earned existing-progress) u1),
                first-credential: (if (is-eq (get first-credential existing-progress) u0) 
                    token-id (get first-credential existing-progress)),
                latest-credential: token-id,
                total-verification-count: (get total-verification-count existing-progress)
            }
        )
    )
)

(define-private (check-credential-validity (token-id uint))
    (match (map-get? credential-metadata token-id)
        metadata (< block-height (get expires-at metadata))
        false
    )
)

;; =============================================================================
;; SIP009 TRAIT IMPLEMENTATION
;; =============================================================================

(define-read-only (get-last-token-id)
    (ok (var-get last-token-id))
)

(define-read-only (get-token-uri (token-id uint))
    (match (map-get? credential-metadata token-id)
        metadata (ok (get metadata-uri metadata))
        (err ERR_TOKEN_NOT_FOUND)
    )
)

(define-read-only (get-owner (token-id uint))
    (ok (nft-get-owner? skill-credential token-id))
)

(define-public (transfer (token-id uint) (sender principal) (recipient principal))
    (let ((transfer-restriction (default-to 
            {is-transferable: true, transfer-fee: u0, allowed-recipients: (list), requires-approval: false}
            (map-get? token-transfer-restrictions token-id))))
        (asserts! (is-eq tx-sender sender) ERR_NOT_AUTHORIZED)
        (asserts! (get is-transferable transfer-restriction) ERR_TRANSFER_NOT_ALLOWED)
        (asserts! (check-credential-validity token-id) ERR_CREDENTIAL_EXPIRED)
        
        ;; Handle transfer fee if applicable
        (if (> (get transfer-fee transfer-restriction) u0)
            (try! (stx-transfer? (get transfer-fee transfer-restriction) sender CONTRACT_OWNER))
            true
        )
        
        (try! (nft-transfer? skill-credential token-id sender recipient))
        (ok true)
    )
)

;; =============================================================================
;; ADMINISTRATIVE FUNCTIONS
;; =============================================================================

(define-public (set-contract-uri (uri (optional (string-utf8 256))))
    (begin
        (asserts! (is-owner tx-sender) ERR_OWNER_ONLY)
        (var-set contract-uri uri)
        (ok true)
    )
)

(define-public (set-mint-price (price uint))
    (begin
        (asserts! (is-owner tx-sender) ERR_OWNER_ONLY)
        (var-set mint-price price)
        (ok true)
    )
)

(define-public (toggle-minting (enabled bool))
    (begin
        (asserts! (is-owner tx-sender) ERR_OWNER_ONLY)
        (var-set mint-enabled enabled)
        (ok true)
    )
)

(define-public (authorize-issuer (issuer principal))
    (begin
        (asserts! (is-owner tx-sender) ERR_OWNER_ONLY)
        (map-set authorized-issuers issuer true)
        (ok true)
    )
)

(define-public (revoke-issuer (issuer principal))
    (begin
        (asserts! (is-owner tx-sender) ERR_OWNER_ONLY)
        (map-delete authorized-issuers issuer)
        (ok true)
    )
)

(define-public (authorize-validator (validator principal))
    (begin
        (asserts! (is-owner tx-sender) ERR_OWNER_ONLY)
        (map-set authorized-validators validator true)
        (ok true)
    )
)

(define-public (revoke-validator (validator principal))
    (begin
        (asserts! (is-owner tx-sender) ERR_OWNER_ONLY)
        (map-delete authorized-validators validator)
        (ok true)
    )
)

;; =============================================================================
;; CORE NFT FUNCTIONS
;; =============================================================================

(define-public (mint-credential 
    (recipient principal) 
    (skill-name (string-utf8 64)) 
    (description (string-utf8 256))
    (skill-level uint)
    (metadata-uri (optional (string-utf8 256))))
    (let ((token-id (+ (var-get last-token-id) u1))
          (current-time block-height)
          (expires-at (+ current-time CREDENTIAL_VALIDITY_PERIOD))
          (verification-hash (generate-verification-hash skill-name recipient current-time)))
        
        (asserts! (var-get mint-enabled) ERR_NOT_AUTHORIZED)
        (asserts! (or (is-owner tx-sender) (is-authorized-issuer tx-sender)) ERR_NOT_AUTHORIZED)
        (asserts! (validate-skill-level skill-level) ERR_INVALID_SKILL_LEVEL)
        (asserts! (< (var-get total-supply) MAX_SUPPLY) ERR_MINT_LIMIT_EXCEEDED)
        
        ;; Handle minting fee for non-owners
        (if (not (is-owner tx-sender))
            (try! (stx-transfer? (var-get mint-price) tx-sender CONTRACT_OWNER))
            true
        )
        
        ;; Mint the NFT
        (try! (nft-mint? skill-credential token-id recipient))
        
        ;; Set metadata
        (map-set credential-metadata token-id {
            skill-name: skill-name,
            description: description,
            skill-level: skill-level,
            issuer: tx-sender,
            issued-at: current-time,
            expires-at: expires-at,
            verification-hash: verification-hash,
            metadata-uri: metadata-uri
        })
        
        ;; Set initial status
        (map-set credential-status token-id {
            is-active: true,
            is-verified: (is-authorized-issuer tx-sender),
            verification-count: u0,
            last-verified: u0,
            revocation-reason: none
        })
        
        ;; Set transfer restrictions
        (map-set token-transfer-restrictions token-id {
            is-transferable: true,
            transfer-fee: u0,
            allowed-recipients: (list),
            requires-approval: false
        })
        
        ;; Update counters and progress
        (var-set last-token-id token-id)
        (var-set total-supply (+ (var-get total-supply) u1))
        (update-user-progress recipient skill-name skill-level token-id)
        
        (ok token-id)
    )
)

(define-public (verify-credential (token-id uint))
    (let ((credential-data (unwrap! (map-get? credential-metadata token-id) ERR_TOKEN_NOT_FOUND))
          (status-data (unwrap! (map-get? credential-status token-id) ERR_TOKEN_NOT_FOUND)))
        
        (asserts! (or (is-owner tx-sender) (is-authorized-validator tx-sender)) ERR_NOT_AUTHORIZED)
        (asserts! (get is-active status-data) ERR_TOKEN_NOT_FOUND)
        (asserts! (check-credential-validity token-id) ERR_CREDENTIAL_EXPIRED)
        
        (map-set credential-status token-id {
            is-active: (get is-active status-data),
            is-verified: true,
            verification-count: (+ (get verification-count status-data) u1),
            last-verified: block-height,
            revocation-reason: (get revocation-reason status-data)
        })
        
        (ok true)
    )
)

(define-public (revoke-credential (token-id uint) (reason (string-utf8 128)))
    (let ((status-data (unwrap! (map-get? credential-status token-id) ERR_TOKEN_NOT_FOUND)))
        
        (asserts! (or (is-owner tx-sender) (is-authorized-issuer tx-sender)) ERR_NOT_AUTHORIZED)
        
        (map-set credential-status token-id {
            is-active: false,
            is-verified: (get is-verified status-data),
            verification-count: (get verification-count status-data),
            last-verified: (get last-verified status-data),
            revocation-reason: (some reason)
        })
        
        (ok true)
    )
)

;; =============================================================================
;; READ-ONLY FUNCTIONS
;; =============================================================================

(define-read-only (get-credential-metadata (token-id uint))
    (map-get? credential-metadata token-id)
)

(define-read-only (get-credential-status (token-id uint))
    (map-get? credential-status token-id)
)

(define-read-only (get-total-supply)
    (var-get total-supply)
)

(define-read-only (get-mint-price)
    (var-get mint-price)
)

(define-read-only (is-mint-enabled)
    (var-get mint-enabled)
)

(define-read-only (get-user-skill-progress (user principal) (skill (string-utf8 64)))
    (map-get? user-skill-levels {user: user, skill: skill})
)

(define-read-only (is-credential-valid (token-id uint))
    (and 
        (is-some (nft-get-owner? skill-credential token-id))
        (check-credential-validity token-id)
        (match (map-get? credential-status token-id)
            status (get is-active status)
            false
        )
    )
)