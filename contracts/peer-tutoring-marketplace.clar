;; Peer Tutoring Marketplace Contract
;; Decentralized platform for peer-to-peer tutoring with STX-based payments
;; Includes escrow system, dispute resolution, and reputation management

;; =============================================================================
;; CONSTANTS & ERROR CODES
;; =============================================================================

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_OWNER_ONLY (err u200))
(define-constant ERR_NOT_AUTHORIZED (err u201))
(define-constant ERR_INVALID_SESSION_ID (err u202))
(define-constant ERR_SESSION_NOT_FOUND (err u203))
(define-constant ERR_SESSION_ALREADY_EXISTS (err u204))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u205))
(define-constant ERR_INVALID_DURATION (err u206))
(define-constant ERR_SESSION_NOT_ACTIVE (err u207))
(define-constant ERR_SESSION_ALREADY_COMPLETED (err u208))
(define-constant ERR_UNAUTHORIZED_PARTICIPANT (err u209))
(define-constant ERR_ESCROW_NOT_FUNDED (err u210))
(define-constant ERR_INVALID_RATING (err u211))
(define-constant ERR_DISPUTE_ALREADY_RAISED (err u212))
(define-constant ERR_NO_DISPUTE_EXISTS (err u213))
(define-constant ERR_TUTOR_NOT_REGISTERED (err u214))
(define-constant ERR_ALREADY_REGISTERED (err u215))

;; Configuration constants
(define-constant MIN_SESSION_DURATION u30)     ;; 30 minutes minimum
(define-constant MAX_SESSION_DURATION u480)    ;; 8 hours maximum
(define-constant MIN_HOURLY_RATE u100000)      ;; 0.1 STX minimum
(define-constant MAX_HOURLY_RATE u100000000)   ;; 100 STX maximum
(define-constant PLATFORM_FEE_PERCENTAGE u5)   ;; 5% platform fee
(define-constant DISPUTE_TIMEOUT u1440)        ;; 24 hours in minutes
(define-constant ESCROW_TIMEOUT u2880)         ;; 48 hours auto-release
(define-constant MIN_RATING u1)
(define-constant MAX_RATING u5)

;; =============================================================================
;; DATA VARIABLES
;; =============================================================================

(define-data-var next-session-id uint u1)
(define-data-var next-tutor-id uint u1)
(define-data-var total-sessions uint u0)
(define-data-var total-tutors uint u0)
(define-data-var platform-fee-percentage uint PLATFORM_FEE_PERCENTAGE)
(define-data-var platform-treasury uint u0)
(define-data-var dispute-resolution-enabled bool true)

;; =============================================================================
;; DATA MAPS
;; =============================================================================

;; Tutor registration and profiles
(define-map tutors principal {
    tutor-id: uint,
    display-name: (string-utf8 64),
    bio: (string-utf8 256),
    skills: (list 10 (string-utf8 32)),
    hourly-rate: uint,
    is-active: bool,
    registration-timestamp: uint,
    total-sessions: uint,
    completed-sessions: uint,
    total-earnings: uint,
    average-rating: uint,
    rating-count: uint,
    reputation-score: uint
})

;; Tutoring session management
(define-map tutoring-sessions uint {
    tutor: principal,
    student: principal,
    subject: (string-utf8 64),
    description: (string-utf8 256),
    duration-minutes: uint,
    hourly-rate: uint,
    total-cost: uint,
    platform-fee: uint,
    session-timestamp: uint,
    status: (string-utf8 16),
    created-at: uint,
    started-at: (optional uint),
    completed-at: (optional uint),
    cancelled-at: (optional uint)
})

;; Escrow management for payments
(define-map session-escrow uint {
    amount-locked: uint,
    platform-fee-locked: uint,
    funded-by: principal,
    funded-at: uint,
    is-funded: bool,
    released-to: (optional principal),
    released-at: (optional uint),
    refunded-to: (optional principal),
    refunded-at: (optional uint)
})

;; Session ratings and reviews
(define-map session-reviews uint {
    tutor-rating: (optional uint),
    student-rating: (optional uint),
    tutor-review: (optional (string-utf8 256)),
    student-review: (optional (string-utf8 256)),
    tutor-rated-at: (optional uint),
    student-rated-at: (optional uint)
})

;; Dispute management
(define-map session-disputes uint {
    raised-by: principal,
    dispute-reason: (string-utf8 256),
    raised-at: uint,
    status: (string-utf8 16),
    resolved-by: (optional principal),
    resolved-at: (optional uint),
    resolution-notes: (optional (string-utf8 256)),
    winner: (optional principal)
})

;; Tutor skill specializations
(define-map tutor-skills {tutor: principal, skill: (string-utf8 32)} {
    skill-level: uint,
    verified: bool,
    sessions-taught: uint,
    average-rating: uint,
    added-at: uint
})

;; Student session history
(define-map student-sessions principal {
    total-sessions: uint,
    completed-sessions: uint,
    total-spent: uint,
    average-rating-given: uint,
    ratings-given: uint,
    joined-at: uint
})

;; Session booking and scheduling
(define-map session-bookings uint {
    scheduled-for: uint,
    timezone-offset: int,
    meeting-link: (optional (string-utf8 256)),
    preparation-notes: (optional (string-utf8 256)),
    confirmed-by-tutor: bool,
    confirmed-by-student: bool,
    reminder-sent: bool
})

;; =============================================================================
;; PRIVATE FUNCTIONS
;; =============================================================================

(define-private (is-owner (account principal))
    (is-eq account CONTRACT_OWNER)
)

(define-private (is-valid-rating (rating uint))
    (and (>= rating MIN_RATING) (<= rating MAX_RATING))
)

(define-private (calculate-platform-fee (amount uint))
    (/ (* amount (var-get platform-fee-percentage)) u100)
)

(define-private (calculate-total-cost (hourly-rate uint) (duration-minutes uint))
    (/ (* hourly-rate duration-minutes) u60)
)

(define-private (update-tutor-stats (tutor principal) (rating uint) (earnings uint))
    (match (map-get? tutors tutor)
        tutor-data (let ((new-rating-count (+ (get rating-count tutor-data) u1))
                         (new-avg-rating (/ (+ (* (get average-rating tutor-data) (get rating-count tutor-data)) rating) new-rating-count)))
            (map-set tutors tutor (merge tutor-data {
                completed-sessions: (+ (get completed-sessions tutor-data) u1),
                total-earnings: (+ (get total-earnings tutor-data) earnings),
                average-rating: new-avg-rating,
                rating-count: new-rating-count,
                reputation-score: (calculate-reputation-score new-avg-rating new-rating-count (get completed-sessions tutor-data))
            }))
        )
        false
    )
)

(define-private (calculate-reputation-score (avg-rating uint) (rating-count uint) (sessions uint))
    ;; Simple reputation calculation: weighted average with session count bonus
    (+ (* avg-rating u20) 
       (if (< (* sessions u10) u200) (* sessions u10) u200)
       (if (< (* rating-count u5) u100) (* rating-count u5) u100))
)

(define-private (is-session-participant (session-id uint) (user principal))
    (match (map-get? tutoring-sessions session-id)
        session (or (is-eq (get tutor session) user) (is-eq (get student session) user))
        false
    )
)

;; =============================================================================
;; TUTOR REGISTRATION & MANAGEMENT
;; =============================================================================

(define-public (register-as-tutor 
    (display-name (string-utf8 64))
    (bio (string-utf8 256))
    (skills (list 10 (string-utf8 32)))
    (hourly-rate uint))
    
    (let ((tutor-id (var-get next-tutor-id)))
        (asserts! (is-none (map-get? tutors tx-sender)) ERR_ALREADY_REGISTERED)
        (asserts! (and (>= hourly-rate MIN_HOURLY_RATE) (<= hourly-rate MAX_HOURLY_RATE)) ERR_INSUFFICIENT_PAYMENT)
        
        (map-set tutors tx-sender {
            tutor-id: tutor-id,
            display-name: display-name,
            bio: bio,
            skills: skills,
            hourly-rate: hourly-rate,
            is-active: true,
            registration-timestamp: block-height,
            total-sessions: u0,
            completed-sessions: u0,
            total-earnings: u0,
            average-rating: u0,
            rating-count: u0,
            reputation-score: u0
        })
        
        ;; Add skill specializations
        (map register-tutor-skill skills)
        
        (var-set next-tutor-id (+ tutor-id u1))
        (var-set total-tutors (+ (var-get total-tutors) u1))
        
        (ok tutor-id)
    )
)

(define-private (register-tutor-skill (skill (string-utf8 32)))
    (map-set tutor-skills {tutor: tx-sender, skill: skill} {
        skill-level: u1,
        verified: false,
        sessions-taught: u0,
        average-rating: u0,
        added-at: block-height
    })
)

(define-public (update-tutor-profile
    (display-name (string-utf8 64))
    (bio (string-utf8 256))
    (hourly-rate uint))
    
    (match (map-get? tutors tx-sender)
        tutor-data (begin
            (asserts! (and (>= hourly-rate MIN_HOURLY_RATE) (<= hourly-rate MAX_HOURLY_RATE)) ERR_INSUFFICIENT_PAYMENT)
            (map-set tutors tx-sender (merge tutor-data {
                display-name: display-name,
                bio: bio,
                hourly-rate: hourly-rate
            }))
            (ok true)
        )
        ERR_TUTOR_NOT_REGISTERED
    )
)

(define-public (toggle-tutor-availability)
    (match (map-get? tutors tx-sender)
        tutor-data (begin
            (map-set tutors tx-sender (merge tutor-data {
                is-active: (not (get is-active tutor-data))
            }))
            (ok (not (get is-active tutor-data)))
        )
        ERR_TUTOR_NOT_REGISTERED
    )
)

;; =============================================================================
;; SESSION CREATION & BOOKING
;; =============================================================================

(define-public (create-tutoring-session
    (tutor principal)
    (subject (string-utf8 64))
    (description (string-utf8 256))
    (duration-minutes uint)
    (scheduled-for uint))
    
    (let ((session-id (var-get next-session-id))
          (tutor-data (unwrap! (map-get? tutors tutor) ERR_TUTOR_NOT_REGISTERED))
          (total-cost (calculate-total-cost (get hourly-rate tutor-data) duration-minutes))
          (platform-fee (calculate-platform-fee total-cost)))
        
        (asserts! (get is-active tutor-data) ERR_NOT_AUTHORIZED)
        (asserts! (and (>= duration-minutes MIN_SESSION_DURATION) (<= duration-minutes MAX_SESSION_DURATION)) ERR_INVALID_DURATION)
        (asserts! (> scheduled-for block-height) ERR_INVALID_SESSION_ID)
        
        ;; Create session record
        (map-set tutoring-sessions session-id {
            tutor: tutor,
            student: tx-sender,
            subject: subject,
            description: description,
            duration-minutes: duration-minutes,
            hourly-rate: (get hourly-rate tutor-data),
            total-cost: total-cost,
            platform-fee: platform-fee,
            session-timestamp: scheduled-for,
            status: u"pending",
            created-at: block-height,
            started-at: none,
            completed-at: none,
            cancelled-at: none
        })
        
        ;; Create booking record
        (map-set session-bookings session-id {
            scheduled-for: scheduled-for,
            timezone-offset: 0,
            meeting-link: none,
            preparation-notes: none,
            confirmed-by-tutor: false,
            confirmed-by-student: true,
            reminder-sent: false
        })
        
        ;; Initialize escrow (not funded yet)
        (map-set session-escrow session-id {
            amount-locked: total-cost,
            platform-fee-locked: platform-fee,
            funded-by: tx-sender,
            funded-at: u0,
            is-funded: false,
            released-to: none,
            released-at: none,
            refunded-to: none,
            refunded-at: none
        })
        
        (var-set next-session-id (+ session-id u1))
        (var-set total-sessions (+ (var-get total-sessions) u1))
        
        (ok session-id)
    )
)

(define-public (fund-session-escrow (session-id uint))
    (let ((session-data (unwrap! (map-get? tutoring-sessions session-id) ERR_SESSION_NOT_FOUND))
          (escrow-data (unwrap! (map-get? session-escrow session-id) ERR_SESSION_NOT_FOUND)))
        
        (asserts! (is-eq tx-sender (get student session-data)) ERR_UNAUTHORIZED_PARTICIPANT)
        (asserts! (not (get is-funded escrow-data)) ERR_SESSION_ALREADY_EXISTS)
        (asserts! (is-eq (get status session-data) u"pending") ERR_SESSION_NOT_ACTIVE)
        
        ;; Transfer payment to contract escrow
        (try! (stx-transfer? (+ (get amount-locked escrow-data) (get platform-fee-locked escrow-data)) 
                            tx-sender (as-contract tx-sender)))
        
        ;; Update escrow status
        (map-set session-escrow session-id (merge escrow-data {
            funded-at: block-height,
            is-funded: true
        }))
        
        ;; Update session status
        (map-set tutoring-sessions session-id (merge session-data {
            status: u"funded"
        }))
        
        (ok true)
    )
)

(define-public (confirm-session (session-id uint))
    (let ((session-data (unwrap! (map-get? tutoring-sessions session-id) ERR_SESSION_NOT_FOUND))
          (booking-data (unwrap! (map-get? session-bookings session-id) ERR_SESSION_NOT_FOUND)))
        
        (asserts! (is-session-participant session-id tx-sender) ERR_UNAUTHORIZED_PARTICIPANT)
        (asserts! (is-eq (get status session-data) u"funded") ERR_ESCROW_NOT_FUNDED)
        
        (let ((confirmed-by-tutor (or (get confirmed-by-tutor booking-data) 
                                    (is-eq tx-sender (get tutor session-data))))
              (confirmed-by-student (or (get confirmed-by-student booking-data) 
                                      (is-eq tx-sender (get student session-data)))))
            
            (map-set session-bookings session-id (merge booking-data {
                confirmed-by-tutor: confirmed-by-tutor,
                confirmed-by-student: confirmed-by-student
            }))
            
            ;; If both confirmed, mark as confirmed
            (if (and confirmed-by-tutor confirmed-by-student)
                (map-set tutoring-sessions session-id (merge session-data {
                    status: u"confirmed"
                }))
                true
            )
            
            (ok true)
        )
    )
)

;; =============================================================================
;; SESSION EXECUTION & COMPLETION
;; =============================================================================

(define-public (start-session (session-id uint))
    (let ((session-data (unwrap! (map-get? tutoring-sessions session-id) ERR_SESSION_NOT_FOUND)))
        
        (asserts! (is-eq tx-sender (get tutor session-data)) ERR_UNAUTHORIZED_PARTICIPANT)
        (asserts! (is-eq (get status session-data) u"confirmed") ERR_SESSION_NOT_ACTIVE)

        (map-set tutoring-sessions session-id (merge session-data {
            status: u"active",
            started-at: (some block-height)
        }))
        
        (ok true)
    )
)

(define-public (complete-session (session-id uint))
    (let ((session-data (unwrap! (map-get? tutoring-sessions session-id) ERR_SESSION_NOT_FOUND)))
        
        (asserts! (is-session-participant session-id tx-sender) ERR_UNAUTHORIZED_PARTICIPANT)
        (asserts! (is-eq (get status session-data) u"active") ERR_SESSION_NOT_ACTIVE)

        (map-set tutoring-sessions session-id (merge session-data {
            status: u"completed",
            completed-at: (some block-height)
        }))
        
        ;; Auto-release escrow after completion
        (try! (release-escrow-payment session-id))
        
        (ok true)
    )
)

(define-public (cancel-session (session-id uint) (reason (string-utf8 128)))
    (let ((session-data (unwrap! (map-get? tutoring-sessions session-id) ERR_SESSION_NOT_FOUND))
          (escrow-data (unwrap! (map-get? session-escrow session-id) ERR_SESSION_NOT_FOUND)))
        
        (asserts! (is-session-participant session-id tx-sender) ERR_UNAUTHORIZED_PARTICIPANT)
        (asserts! (not (is-eq (get status session-data) u"completed")) ERR_SESSION_ALREADY_COMPLETED)

        (map-set tutoring-sessions session-id (merge session-data {
            status: u"cancelled",
            cancelled-at: (some block-height)
        }))
        
        ;; Refund escrow if funded
        (if (get is-funded escrow-data)
            (try! (refund-escrow-payment session-id))
            true
        )
        
        (ok true)
    )
)

;; =============================================================================
;; PAYMENT & ESCROW MANAGEMENT
;; =============================================================================

(define-private (release-escrow-payment (session-id uint))
    (let ((session-data (unwrap! (map-get? tutoring-sessions session-id) ERR_SESSION_NOT_FOUND))
          (escrow-data (unwrap! (map-get? session-escrow session-id) ERR_SESSION_NOT_FOUND)))
        
        (asserts! (get is-funded escrow-data) ERR_ESCROW_NOT_FUNDED)
        (asserts! (is-none (get released-to escrow-data)) ERR_SESSION_ALREADY_COMPLETED)
        
        ;; Transfer payment to tutor
        (try! (as-contract (stx-transfer? (get amount-locked escrow-data) tx-sender (get tutor session-data))))
        
        ;; Transfer platform fee to treasury
        (var-set platform-treasury (+ (var-get platform-treasury) (get platform-fee-locked escrow-data)))
        
        ;; Update escrow status
        (map-set session-escrow session-id (merge escrow-data {
            released-to: (some (get tutor session-data)),
            released-at: (some block-height)
        }))
        
        ;; Update tutor earnings
        (match (map-get? tutors (get tutor session-data))
            tutor-data (map-set tutors (get tutor session-data) (merge tutor-data {
                total-sessions: (+ (get total-sessions tutor-data) u1),
                total-earnings: (+ (get total-earnings tutor-data) (get amount-locked escrow-data))
            }))
            false
        )
        
        (ok true)
    )
)

(define-private (refund-escrow-payment (session-id uint))
    (let ((session-data (unwrap! (map-get? tutoring-sessions session-id) ERR_SESSION_NOT_FOUND))
          (escrow-data (unwrap! (map-get? session-escrow session-id) ERR_SESSION_NOT_FOUND)))
        
        (asserts! (get is-funded escrow-data) ERR_ESCROW_NOT_FUNDED)
        (asserts! (is-none (get refunded-to escrow-data)) ERR_SESSION_ALREADY_COMPLETED)
        
        ;; Refund to student
        (try! (as-contract (stx-transfer? (+ (get amount-locked escrow-data) (get platform-fee-locked escrow-data))
                                         tx-sender (get student session-data))))
        
        ;; Update escrow status
        (map-set session-escrow session-id (merge escrow-data {
            refunded-to: (some (get student session-data)),
            refunded-at: (some block-height)
        }))
        
        (ok true)
    )
)

;; =============================================================================
;; RATING & REVIEW SYSTEM
;; =============================================================================

(define-public (rate-session
    (session-id uint)
    (rating uint)
    (review (optional (string-utf8 256))))
    
    (let ((session-data (unwrap! (map-get? tutoring-sessions session-id) ERR_SESSION_NOT_FOUND))
          (review-data (default-to 
            {tutor-rating: none, student-rating: none, tutor-review: none, 
             student-review: none, tutor-rated-at: none, student-rated-at: none}
            (map-get? session-reviews session-id))))
        
        (asserts! (is-session-participant session-id tx-sender) ERR_UNAUTHORIZED_PARTICIPANT)
        (asserts! (is-eq (get status session-data) u"completed") ERR_SESSION_NOT_ACTIVE)
        (asserts! (is-valid-rating rating) ERR_INVALID_RATING)
        
        (if (is-eq tx-sender (get student session-data))
            ;; Student rating tutor
            (begin
                (asserts! (is-none (get tutor-rating review-data)) ERR_SESSION_ALREADY_COMPLETED)
                (map-set session-reviews session-id (merge review-data {
                    tutor-rating: (some rating),
                    tutor-review: review,
                    tutor-rated-at: (some block-height)
                }))
                (update-tutor-stats (get tutor session-data) rating (get total-cost session-data))
            )
            ;; Tutor rating student  
            (begin
                (asserts! (is-none (get student-rating review-data)) ERR_SESSION_ALREADY_COMPLETED)
                (map-set session-reviews session-id (merge review-data {
                    student-rating: (some rating),
                    student-review: review,
                    student-rated-at: (some block-height)
                }))
            )
        )
        
        (ok true)
    )
)

;; =============================================================================
;; DISPUTE RESOLUTION
;; =============================================================================

(define-public (raise-dispute (session-id uint) (reason (string-utf8 256)))
    (let ((session-data (unwrap! (map-get? tutoring-sessions session-id) ERR_SESSION_NOT_FOUND)))
        
        (asserts! (var-get dispute-resolution-enabled) ERR_NOT_AUTHORIZED)
        (asserts! (is-session-participant session-id tx-sender) ERR_UNAUTHORIZED_PARTICIPANT)
        (asserts! (is-none (map-get? session-disputes session-id)) ERR_DISPUTE_ALREADY_RAISED)
        
        (map-set session-disputes session-id {
            raised-by: tx-sender,
            dispute-reason: reason,
            raised-at: block-height,
            status: u"pending",
            resolved-by: none,
            resolved-at: none,
            resolution-notes: none,
            winner: none
        })
        
        (ok true)
    )
)

(define-public (resolve-dispute 
    (session-id uint)
    (winner principal)
    (resolution-notes (string-utf8 256)))
    
    (let ((dispute-data (unwrap! (map-get? session-disputes session-id) ERR_NO_DISPUTE_EXISTS)))
        
        (asserts! (is-owner tx-sender) ERR_OWNER_ONLY)
        (asserts! (is-eq (get status dispute-data) u"pending") ERR_DISPUTE_ALREADY_RAISED)
        (asserts! (is-session-participant session-id winner) ERR_UNAUTHORIZED_PARTICIPANT)
        
        (map-set session-disputes session-id (merge dispute-data {
            status: u"resolved",
            resolved-by: (some tx-sender),
            resolved-at: (some block-height),
            resolution-notes: (some resolution-notes),
            winner: (some winner)
        }))
        
        ;; Handle payment based on resolution
        (let ((session-data (unwrap! (map-get? tutoring-sessions session-id) ERR_SESSION_NOT_FOUND)))
            (if (is-eq winner (get tutor session-data))
                (try! (release-escrow-payment session-id))
                (try! (refund-escrow-payment session-id))
            )
        )
        
        (ok true)
    )
)

;; =============================================================================
;; READ-ONLY FUNCTIONS
;; =============================================================================

(define-read-only (get-tutor-profile (tutor principal))
    (map-get? tutors tutor)
)

(define-read-only (get-session-details (session-id uint))
    (map-get? tutoring-sessions session-id)
)

(define-read-only (get-session-escrow (session-id uint))
    (map-get? session-escrow session-id)
)

(define-read-only (get-session-reviews (session-id uint))
    (map-get? session-reviews session-id)
)

(define-read-only (get-session-dispute (session-id uint))
    (map-get? session-disputes session-id)
)

(define-read-only (get-total-sessions)
    (var-get total-sessions)
)

(define-read-only (get-total-tutors)
    (var-get total-tutors)
)

(define-read-only (get-platform-treasury)
    (var-get platform-treasury)
)

(define-read-only (get-platform-fee-percentage)
    (var-get platform-fee-percentage)
)

;; =============================================================================
;; ADMINISTRATIVE FUNCTIONS
;; =============================================================================

(define-public (set-platform-fee-percentage (percentage uint))
    (begin
        (asserts! (is-owner tx-sender) ERR_OWNER_ONLY)
        (asserts! (<= percentage u20) ERR_INSUFFICIENT_PAYMENT) ;; Max 20%
        (var-set platform-fee-percentage percentage)
        (ok true)
    )
)

(define-public (withdraw-platform-fees (amount uint) (recipient principal))
    (let ((treasury-balance (var-get platform-treasury)))
        (asserts! (is-owner tx-sender) ERR_OWNER_ONLY)
        (asserts! (<= amount treasury-balance) ERR_INSUFFICIENT_PAYMENT)
        
        (try! (as-contract (stx-transfer? amount tx-sender recipient)))
        (var-set platform-treasury (- treasury-balance amount))
        
        (ok true)
    )
)

(define-public (toggle-dispute-resolution (enabled bool))
    (begin
        (asserts! (is-owner tx-sender) ERR_OWNER_ONLY)
        (var-set dispute-resolution-enabled enabled)
        (ok enabled)
    )
)