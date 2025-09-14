import { Clarinet, Tx, Chain, Account, types } from 'https://deno.land/x/clarinet@v1.0.0/index.ts';
import { assertEquals } from 'https://deno.land/std@0.90.0/testing/asserts.ts';

Clarinet.test({
    name: "Ensure contract deploys successfully",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'get-total-supply', [], deployer.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.height, 2);
        
        block.receipts[0].result.expectUint(0);
    },
});

Clarinet.test({
    name: "Can mint credential NFT successfully",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const recipient = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'mint-credential', [
                types.principal(recipient.address),
                types.utf8("Blockchain Development"),
                types.utf8("Advanced smart contract development skills"),
                types.uint(5),
                types.some(types.utf8("https://example.com/metadata/1"))
            ], deployer.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        block.receipts[0].result.expectOk().expectUint(1);
        
        // Check if NFT was minted to correct recipient
        let ownerBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'get-owner', [types.uint(1)], deployer.address)
        ]);
        
        ownerBlock.receipts[0].result.expectOk().expectSome().expectPrincipal(recipient.address);
    },
});

Clarinet.test({
    name: "Cannot mint with invalid skill level",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const recipient = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'mint-credential', [
                types.principal(recipient.address),
                types.utf8("Invalid Skill"),
                types.utf8("This should fail"),
                types.uint(11), // Invalid level > 10
                types.none()
            ], deployer.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        block.receipts[0].result.expectErr().expectUint(108); // ERR_INVALID_SKILL_LEVEL
    },
});

Clarinet.test({
    name: "Can verify credential",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const recipient = accounts.get('wallet_1')!;
        const validator = accounts.get('wallet_2')!;
        
        // First authorize validator
        let authBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'authorize-validator', [
                types.principal(validator.address)
            ], deployer.address)
        ]);
        
        authBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Mint credential
        let mintBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'mint-credential', [
                types.principal(recipient.address),
                types.utf8("Data Science"),
                types.utf8("Machine learning and AI skills"),
                types.uint(7),
                types.none()
            ], deployer.address)
        ]);
        
        mintBlock.receipts[0].result.expectOk().expectUint(1);
        
        // Verify credential
        let verifyBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'verify-credential', [
                types.uint(1)
            ], validator.address)
        ]);
        
        verifyBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Check credential status
        let statusBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'get-credential-status', [
                types.uint(1)
            ], deployer.address)
        ]);
        
        const status = statusBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(status['is-verified'], true);
        assertEquals(status['verification-count'], types.uint(1));
    },
});

Clarinet.test({
    name: "Can revoke credential",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const recipient = accounts.get('wallet_1')!;
        
        // Mint credential
        let mintBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'mint-credential', [
                types.principal(recipient.address),
                types.utf8("Web Development"),
                types.utf8("Frontend and backend development"),
                types.uint(6),
                types.none()
            ], deployer.address)
        ]);
        
        mintBlock.receipts[0].result.expectOk().expectUint(1);
        
        // Revoke credential
        let revokeBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'revoke-credential', [
                types.uint(1),
                types.utf8("Skills outdated")
            ], deployer.address)
        ]);
        
        revokeBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Check if credential is inactive
        let statusBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'get-credential-status', [
                types.uint(1)
            ], deployer.address)
        ]);
        
        const status = statusBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(status['is-active'], false);
        assertEquals(status['revocation-reason'], types.some(types.utf8("Skills outdated")));
    },
});

Clarinet.test({
    name: "Can transfer NFT with valid conditions",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const sender = accounts.get('wallet_1')!;
        const recipient = accounts.get('wallet_2')!;
        
        // Mint credential to sender
        let mintBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'mint-credential', [
                types.principal(sender.address),
                types.utf8("Security Auditing"),
                types.utf8("Blockchain security analysis"),
                types.uint(8),
                types.none()
            ], deployer.address)
        ]);
        
        mintBlock.receipts[0].result.expectOk().expectUint(1);
        
        // Transfer NFT
        let transferBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'transfer', [
                types.uint(1),
                types.principal(sender.address),
                types.principal(recipient.address)
            ], sender.address)
        ]);
        
        transferBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Verify new owner
        let ownerBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'get-owner', [types.uint(1)], deployer.address)
        ]);
        
        ownerBlock.receipts[0].result.expectOk().expectSome().expectPrincipal(recipient.address);
    },
});

Clarinet.test({
    name: "Tracks user skill progression correctly",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const user = accounts.get('wallet_1')!;
        
        // Mint first credential
        let mint1Block = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'mint-credential', [
                types.principal(user.address),
                types.utf8("JavaScript"),
                types.utf8("Beginner JavaScript programming"),
                types.uint(3),
                types.none()
            ], deployer.address)
        ]);
        
        mint1Block.receipts[0].result.expectOk().expectUint(1);
        
        // Mint second credential with higher level
        let mint2Block = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'mint-credential', [
                types.principal(user.address),
                types.utf8("JavaScript"),
                types.utf8("Advanced JavaScript programming"),
                types.uint(7),
                types.none()
            ], deployer.address)
        ]);
        
        mint2Block.receipts[0].result.expectOk().expectUint(2);
        
        // Check user progress
        let progressBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'get-user-skill-progress', [
                types.principal(user.address),
                types.utf8("JavaScript")
            ], deployer.address)
        ]);
        
        const progress = progressBlock.receipts[0].result.expectSome().expectTuple();
        assertEquals(progress['current-level'], types.uint(7)); // Should be highest level
        assertEquals(progress['credentials-earned'], types.uint(2));
        assertEquals(progress['first-credential'], types.uint(1));
        assertEquals(progress['latest-credential'], types.uint(2));
    },
});

Clarinet.test({
    name: "Only authorized users can mint credentials",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const unauthorized = accounts.get('wallet_1')!;
        const recipient = accounts.get('wallet_2')!;
        
        // Try to mint without authorization
        let block = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'mint-credential', [
                types.principal(recipient.address),
                types.utf8("Unauthorized Skill"),
                types.utf8("This should fail"),
                types.uint(5),
                types.none()
            ], unauthorized.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        block.receipts[0].result.expectErr().expectUint(101); // ERR_NOT_AUTHORIZED
    },
});

Clarinet.test({
    name: "Can set and update mint price",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        
        // Get initial mint price
        let initialBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'get-mint-price', [], deployer.address)
        ]);
        
        initialBlock.receipts[0].result.expectUint(1000000); // 1 STX default
        
        // Update mint price
        let updateBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'set-mint-price', [
                types.uint(2000000) // 2 STX
            ], deployer.address)
        ]);
        
        updateBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Verify new price
        let newPriceBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'get-mint-price', [], deployer.address)
        ]);
        
        newPriceBlock.receipts[0].result.expectUint(2000000);
    },
});

Clarinet.test({
    name: "Credential validation works correctly",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const recipient = accounts.get('wallet_1')!;
        
        // Mint credential
        let mintBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'mint-credential', [
                types.principal(recipient.address),
                types.utf8("Cloud Computing"),
                types.utf8("AWS and Azure expertise"),
                types.uint(6),
                types.none()
            ], deployer.address)
        ]);
        
        mintBlock.receipts[0].result.expectOk().expectUint(1);
        
        // Check if credential is valid
        let validBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'is-credential-valid', [
                types.uint(1)
            ], deployer.address)
        ]);
        
        validBlock.receipts[0].result.expectBool(true);
        
        // Revoke credential
        let revokeBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'revoke-credential', [
                types.uint(1),
                types.utf8("Testing revocation")
            ], deployer.address)
        ]);
        
        revokeBlock.receipts[0].result.expectOk().expectBool(true);
        
        // Check if credential is now invalid
        let invalidBlock = chain.mineBlock([
            Tx.contractCall('skill-credential-nft', 'is-credential-valid', [
                types.uint(1)
            ], deployer.address)
        ]);
        
        invalidBlock.receipts[0].result.expectBool(false);
    },
});