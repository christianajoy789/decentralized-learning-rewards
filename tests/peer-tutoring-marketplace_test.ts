import { Clarinet, Tx, Chain, Account, types } from 'https://deno.land/x/clarinet@v1.0.0/index.ts';
import { assertEquals } from 'https://deno.land/std@0.90.0/testing/asserts.ts';

Clarinet.test({
    name: "Ensure marketplace contract deploys successfully",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'get-total-tutors', [], deployer.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.height, 2);
        
        block.receipts[0].result.expectUint(0);
    },
});

Clarinet.test({
    name: "Can register as tutor successfully",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const tutor = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'register-as-tutor', [
                types.utf8("John Smith"),
                types.utf8("Experienced blockchain developer with 5+ years in Web3"),
                types.list([
                    types.utf8("Solidity"),
                    types.utf8("Rust"),
                    types.utf8("JavaScript")
                ]),
                types.uint(5000000) // 5 STX per hour
            ], tutor.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        block.receipts[0].result.expectOk().expectUint(1);
        
        // Check tutor profile
        let profileBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'get-tutor-profile', [
                types.principal(tutor.address)
            ], tutor.address)
        ]);
        
        const profile = profileBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(profile['display-name'], types.utf8("John Smith"));
        assertEquals(profile['hourly-rate'], types.uint(5000000));
        assertEquals(profile['is-active'], true);
    },
});

Clarinet.test({
    name: "Cannot register with invalid hourly rate",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const tutor = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'register-as-tutor', [
                types.utf8("Invalid Tutor"),
                types.utf8("This should fail"),
                types.list([types.utf8("Invalid")]),
                types.uint(50000) // Too low (less than 0.1 STX)
            ], tutor.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        block.receipts[0].result.expectErr().expectUint(205); // ERR_INSUFFICIENT_PAYMENT
    },
});

Clarinet.test({
    name: "Can create tutoring session successfully",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const tutor = accounts.get('wallet_1')!;
        const student = accounts.get('wallet_2')!;
        
        // First register tutor
        let registerBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'register-as-tutor', [
                types.utf8("Math Tutor"),
                types.utf8("Expert in advanced mathematics"),
                types.list([types.utf8("Calculus"), types.utf8("Algebra")]),
                types.uint(3000000) // 3 STX per hour
            ], tutor.address)
        ]);
        
        registerBlock.receipts[0].result.expectOk().expectUint(1);
        
        // Create tutoring session
        let sessionBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'create-tutoring-session', [
                types.principal(tutor.address),
                types.utf8("Calculus Help"),
                types.utf8("Need help with derivatives and integrals"),
                types.uint(60), // 60 minutes
                types.uint(1000) // Scheduled for block 1000
            ], student.address)
        ]);
        
        sessionBlock.receipts[0].result.expectOk().expectUint(1);
        
        // Check session details
        let detailsBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'get-session-details', [
                types.uint(1)
            ], student.address)
        ]);
        
        const session = detailsBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(session['tutor'], types.principal(tutor.address));
        assertEquals(session['student'], types.principal(student.address));
        assertEquals(session['subject'], types.utf8("Calculus Help"));
        assertEquals(session['duration-minutes'], types.uint(60));
        assertEquals(session['status'], types.utf8("pending"));
    },
});

Clarinet.test({
    name: "Can fund session escrow",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const tutor = accounts.get('wallet_1')!;
        const student = accounts.get('wallet_2')!;
        
        // Register tutor
        let registerBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'register-as-tutor', [
                types.utf8("Science Tutor"),
                types.utf8("PhD in Physics and Chemistry"),
                types.list([types.utf8("Physics"), types.utf8("Chemistry")]),
                types.uint(4000000) // 4 STX per hour
            ], tutor.address)
        ]);
        
        registerBlock.receipts[0].result.expectOk().expectUint(1);
        
        // Create session
        let sessionBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'create-tutoring-session', [
                types.principal(tutor.address),
                types.utf8("Physics Tutorial"),
                types.utf8("Quantum mechanics fundamentals"),
                types.uint(90), // 90 minutes = 6 STX total cost
                types.uint(500)
            ], student.address)
        ]);
        
        sessionBlock.receipts[0].result.expectOk().expectUint(1);
        
        // Fund escrow (6 STX + 5% platform fee = 6.3 STX)
        let fundBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'fund-session-escrow', [
                types.uint(1)
            ], student.address)
        ]);
        
        fundBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Check escrow status
        let escrowBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'get-session-escrow', [
                types.uint(1)
            ], student.address)
        ]);
        
        const escrow = escrowBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(escrow['is-funded'], true);
        assertEquals(escrow['funded-by'], types.principal(student.address));
    },
});

Clarinet.test({
    name: "Can confirm session by both parties",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const tutor = accounts.get('wallet_1')!;
        const student = accounts.get('wallet_2')!;
        
        // Setup: Register tutor, create session, fund escrow
        let setupBlocks = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'register-as-tutor', [
                types.utf8("Language Tutor"),
                types.utf8("Native Spanish speaker"),
                types.list([types.utf8("Spanish"), types.utf8("English")]),
                types.uint(2500000)
            ], tutor.address),
            Tx.contractCall('peer-tutoring-marketplace', 'create-tutoring-session', [
                types.principal(tutor.address),
                types.utf8("Spanish Conversation"),
                types.utf8("Practice conversational Spanish"),
                types.uint(45),
                types.uint(300)
            ], student.address),
            Tx.contractCall('peer-tutoring-marketplace', 'fund-session-escrow', [
                types.uint(1)
            ], student.address)
        ]);
        
        // Tutor confirms session
        let tutorConfirmBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'confirm-session', [
                types.uint(1)
            ], tutor.address)
        ]);
        
        tutorConfirmBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Check session status (should be confirmed since student auto-confirmed)
        let statusBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'get-session-details', [
                types.uint(1)
            ], student.address)
        ]);
        
        const session = statusBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(session['status'], types.utf8("confirmed"));
    },
});

Clarinet.test({
    name: "Can start and complete session",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const tutor = accounts.get('wallet_1')!;
        const student = accounts.get('wallet_2')!;
        
        // Setup: Register, create, fund, and confirm session
        let setupBlocks = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'register-as-tutor', [
                types.utf8("Art Tutor"),
                types.utf8("Professional artist and instructor"),
                types.list([types.utf8("Drawing"), types.utf8("Painting")]),
                types.uint(3500000)
            ], tutor.address),
            Tx.contractCall('peer-tutoring-marketplace', 'create-tutoring-session', [
                types.principal(tutor.address),
                types.utf8("Drawing Basics"),
                types.utf8("Learn fundamental drawing techniques"),
                types.uint(120),
                types.uint(400)
            ], student.address),
            Tx.contractCall('peer-tutoring-marketplace', 'fund-session-escrow', [
                types.uint(1)
            ], student.address),
            Tx.contractCall('peer-tutoring-marketplace', 'confirm-session', [
                types.uint(1)
            ], tutor.address)
        ]);
        
        // Start session (only tutor can start)
        let startBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'start-session', [
                types.uint(1)
            ], tutor.address)
        ]);
        
        startBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Complete session (either party can complete)
        let completeBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'complete-session', [
                types.uint(1)
            ], student.address)
        ]);
        
        completeBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Check final status
        let finalBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'get-session-details', [
                types.uint(1)
            ], student.address)
        ]);
        
        const session = finalBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(session['status'], types.utf8("completed"));
    },
});

Clarinet.test({
    name: "Can rate session after completion",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const tutor = accounts.get('wallet_1')!;
        const student = accounts.get('wallet_2')!;
        
        // Setup complete session
        let setupBlocks = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'register-as-tutor', [
                types.utf8("Music Tutor"),
                types.utf8("Professional musician and teacher"),
                types.list([types.utf8("Piano"), types.utf8("Theory")]),
                types.uint(4500000)
            ], tutor.address),
            Tx.contractCall('peer-tutoring-marketplace', 'create-tutoring-session', [
                types.principal(tutor.address),
                types.utf8("Piano Lessons"),
                types.utf8("Beginner piano techniques"),
                types.uint(60),
                types.uint(200)
            ], student.address),
            Tx.contractCall('peer-tutoring-marketplace', 'fund-session-escrow', [
                types.uint(1)
            ], student.address),
            Tx.contractCall('peer-tutoring-marketplace', 'confirm-session', [
                types.uint(1)
            ], tutor.address),
            Tx.contractCall('peer-tutoring-marketplace', 'start-session', [
                types.uint(1)
            ], tutor.address),
            Tx.contractCall('peer-tutoring-marketplace', 'complete-session', [
                types.uint(1)
            ], tutor.address)
        ]);
        
        // Student rates tutor
        let rateBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'rate-session', [
                types.uint(1),
                types.uint(5), // 5-star rating
                types.some(types.utf8("Excellent teacher, very patient and knowledgeable!"))
            ], student.address)
        ]);
        
        rateBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Check reviews
        let reviewBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'get-session-reviews', [
                types.uint(1)
            ], student.address)
        ]);
        
        const reviews = reviewBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(reviews['tutor-rating'], types.some(types.uint(5)));
        assertEquals(reviews['tutor-review'], types.some(types.utf8("Excellent teacher, very patient and knowledgeable!")));
    },
});

Clarinet.test({
    name: "Can cancel session and get refund",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const tutor = accounts.get('wallet_1')!;
        const student = accounts.get('wallet_2')!;
        
        // Setup: Register, create, and fund session
        let setupBlocks = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'register-as-tutor', [
                types.utf8("History Tutor"),
                types.utf8("PhD in History"),
                types.list([types.utf8("History"), types.utf8("Research")]),
                types.uint(3000000)
            ], tutor.address),
            Tx.contractCall('peer-tutoring-marketplace', 'create-tutoring-session', [
                types.principal(tutor.address),
                types.utf8("World History"),
                types.utf8("Ancient civilizations overview"),
                types.uint(90),
                types.uint(100)
            ], student.address),
            Tx.contractCall('peer-tutoring-marketplace', 'fund-session-escrow', [
                types.uint(1)
            ], student.address)
        ]);
        
        // Cancel session
        let cancelBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'cancel-session', [
                types.uint(1),
                types.utf8("Schedule conflict")
            ], student.address)
        ]);
        
        cancelBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Check session status
        let statusBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'get-session-details', [
                types.uint(1)
            ], student.address)
        ]);
        
        const session = statusBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(session['status'], types.utf8("cancelled"));
        
        // Check escrow was refunded
        let escrowBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'get-session-escrow', [
                types.uint(1)
            ], student.address)
        ]);
        
        const escrow = escrowBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(escrow['refunded-to'], types.some(types.principal(student.address)));
    },
});

Clarinet.test({
    name: "Can raise and resolve disputes",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const tutor = accounts.get('wallet_1')!;
        const student = accounts.get('wallet_2')!;
        
        // Setup active session
        let setupBlocks = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'register-as-tutor', [
                types.utf8("Coding Tutor"),
                types.utf8("Senior software engineer"),
                types.list([types.utf8("Python"), types.utf8("JavaScript")]),
                types.uint(6000000)
            ], tutor.address),
            Tx.contractCall('peer-tutoring-marketplace', 'create-tutoring-session', [
                types.principal(tutor.address),
                types.utf8("Python Programming"),
                types.utf8("Learn Python basics"),
                types.uint(75),
                types.uint(50)
            ], student.address),
            Tx.contractCall('peer-tutoring-marketplace', 'fund-session-escrow', [
                types.uint(1)
            ], student.address)
        ]);
        
        // Raise dispute
        let disputeBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'raise-dispute', [
                types.uint(1),
                types.utf8("Tutor did not show up for scheduled session")
            ], student.address)
        ]);
        
        disputeBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Resolve dispute in favor of student (refund)
        let resolveBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'resolve-dispute', [
                types.uint(1),
                types.principal(student.address), // Student wins
                types.utf8("Investigation confirmed tutor no-show. Refund issued.")
            ], deployer.address)
        ]);
        
        resolveBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Check dispute resolution
        let disputeStatusBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'get-session-dispute', [
                types.uint(1)
            ], deployer.address)
        ]);
        
        const dispute = disputeStatusBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(dispute['status'], types.utf8("resolved"));
        assertEquals(dispute['winner'], types.some(types.principal(student.address)));
    },
});

Clarinet.test({
    name: "Can update tutor profile",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const tutor = accounts.get('wallet_1')!;
        
        // Register tutor
        let registerBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'register-as-tutor', [
                types.utf8("Original Name"),
                types.utf8("Original bio"),
                types.list([types.utf8("Skill1")]),
                types.uint(2000000)
            ], tutor.address)
        ]);
        
        registerBlock.receipts[0].result.expectOk().expectUint(1);
        
        // Update profile
        let updateBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'update-tutor-profile', [
                types.utf8("Updated Name"),
                types.utf8("Updated bio with more experience"),
                types.uint(3500000) // New higher rate
            ], tutor.address)
        ]);
        
        updateBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Check updated profile
        let profileBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'get-tutor-profile', [
                types.principal(tutor.address)
            ], tutor.address)
        ]);
        
        const profile = profileBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(profile['display-name'], types.utf8("Updated Name"));
        assertEquals(profile['bio'], types.utf8("Updated bio with more experience"));
        assertEquals(profile['hourly-rate'], types.uint(3500000));
    },
});

Clarinet.test({
    name: "Can toggle tutor availability",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const tutor = accounts.get('wallet_1')!;
        
        // Register tutor (initially active)
        let registerBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'register-as-tutor', [
                types.utf8("Available Tutor"),
                types.utf8("Initially available"),
                types.list([types.utf8("Math")]),
                types.uint(2500000)
            ], tutor.address)
        ]);
        
        registerBlock.receipts[0].result.expectOk().expectUint(1);
        
        // Toggle availability (should become inactive)
        let toggleBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'toggle-tutor-availability', [], tutor.address)
        ]);
        
        toggleBlock.receipts[0].result.expectOk().expectBool(false); // Returns new status (inactive)
        
        // Check profile shows inactive
        let profileBlock = chain.mineBlock([
            Tx.contractCall('peer-tutoring-marketplace', 'get-tutor-profile', [
                types.principal(tutor.address)
            ], tutor.address)
        ]);
        
        const profile = profileBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(profile['is-active'], false);
    },
});