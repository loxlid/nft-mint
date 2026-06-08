// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import { Test } from "forge-std/Test.sol";
import { NftMint } from "../src/NftMint.sol";

/// @notice Tests for the NftMint ERC-721A collection.
/// @dev The allowlist Merkle tree is built in-test from four leaves. OpenZeppelin's
///      {MerkleProof} hashes node pairs in *sorted* order, so the helpers below mirror
///      that (commutative) hashing to produce valid roots and proofs on the fly.
contract NftMintTest is Test {
    NftMint internal nft;

    address internal owner = address(this);
    address internal treasury = address(0x7EE);

    // Allowlist members.
    address internal alice = address(0xA11CE);
    address internal bob = address(0xB0B);
    address internal carol = address(0xCA0);
    address internal dave = address(0xDA7E);
    // NOT on the allowlist.
    address internal mallory = address(0xBADBEEF);

    uint256 internal constant MAX_SUPPLY = 100;
    uint256 internal constant MAX_PER_WALLET = 5;
    uint256 internal constant PRICE = 0.01 ether;

    bytes32 internal root;
    // Cached leaves for proof construction.
    bytes32[4] internal leaves;

    function setUp() public {
        nft = new NftMint(
            "Loxee Genesis", "LOXG", MAX_SUPPLY, MAX_PER_WALLET, PRICE, "ipfs://hidden/hidden.json"
        );

        // Build a 4-leaf tree: [alice, bob, carol, dave].
        leaves[0] = _leaf(alice);
        leaves[1] = _leaf(bob);
        leaves[2] = _leaf(carol);
        leaves[3] = _leaf(dave);
        root = _root4(leaves[0], leaves[1], leaves[2], leaves[3]);

        nft.setMerkleRoot(root);

        // Fund participants.
        vm.deal(alice, 10 ether);
        vm.deal(bob, 10 ether);
        vm.deal(mallory, 10 ether);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Allowlist phase
    // ─────────────────────────────────────────────────────────────────────────

    function test_AllowlistMint_ValidProof() public {
        nft.setPhase(NftMint.Phase.Allowlist);
        bytes32[] memory proof = _proofFor(0); // alice

        vm.prank(alice);
        nft.allowlistMint{ value: 2 * PRICE }(2, proof);

        assertEq(nft.balanceOf(alice), 2);
        assertEq(nft.totalMinted(), 2);
        assertEq(nft.ownerOf(1), alice);
    }

    function test_RevertWhen_AllowlistMint_InvalidProof() public {
        nft.setPhase(NftMint.Phase.Allowlist);
        // Use alice's proof but mint as mallory -> leaf mismatch -> invalid.
        bytes32[] memory proof = _proofFor(0);

        vm.prank(mallory);
        vm.expectRevert(NftMint.InvalidProof.selector);
        nft.allowlistMint{ value: PRICE }(1, proof);
    }

    function test_RevertWhen_AllowlistMint_WrongPhase() public {
        // Phase is Closed by default.
        bytes32[] memory proof = _proofFor(0);
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(
                NftMint.WrongPhase.selector, NftMint.Phase.Allowlist, NftMint.Phase.Closed
            )
        );
        nft.allowlistMint{ value: PRICE }(1, proof);
    }

    function test_RevertWhen_AllowlistMint_WrongPayment() public {
        nft.setPhase(NftMint.Phase.Allowlist);
        bytes32[] memory proof = _proofFor(1); // bob

        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSelector(NftMint.IncorrectPayment.selector, PRICE, 2 * PRICE));
        nft.allowlistMint{ value: PRICE }(2, proof);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Public phase
    // ─────────────────────────────────────────────────────────────────────────

    function test_PublicMint() public {
        nft.setPhase(NftMint.Phase.Public);

        vm.prank(mallory); // anyone can mint in public phase
        nft.publicMint{ value: 3 * PRICE }(3);

        assertEq(nft.balanceOf(mallory), 3);
        assertEq(nft.totalMinted(), 3);
    }

    function test_RevertWhen_PublicMint_WrongPhase() public {
        nft.setPhase(NftMint.Phase.Allowlist);
        vm.prank(mallory);
        vm.expectRevert(
            abi.encodeWithSelector(
                NftMint.WrongPhase.selector, NftMint.Phase.Public, NftMint.Phase.Allowlist
            )
        );
        nft.publicMint{ value: PRICE }(1);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Caps
    // ─────────────────────────────────────────────────────────────────────────

    function test_RevertWhen_ExceedsMaxPerWallet() public {
        nft.setPhase(NftMint.Phase.Public);
        vm.deal(alice, 100 ether);

        // Mint up to the cap.
        vm.prank(alice);
        nft.publicMint{ value: MAX_PER_WALLET * PRICE }(MAX_PER_WALLET);
        assertEq(nft.numberMinted(alice), MAX_PER_WALLET);

        // One more should revert.
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(NftMint.ExceedsWalletLimit.selector, 1, MAX_PER_WALLET)
        );
        nft.publicMint{ value: PRICE }(1);
    }

    function test_PerWalletCap_SpansBothPhases() public {
        // Mint 3 on allowlist...
        nft.setPhase(NftMint.Phase.Allowlist);
        bytes32[] memory proof = _proofFor(0); // alice
        vm.prank(alice);
        nft.allowlistMint{ value: 3 * PRICE }(3, proof);

        // ...then attempting 3 more in public (total 6 > 5) reverts.
        nft.setPhase(NftMint.Phase.Public);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(NftMint.ExceedsWalletLimit.selector, 3, 3));
        nft.publicMint{ value: 3 * PRICE }(3);
    }

    function test_RevertWhen_ExceedsMaxSupply() public {
        // Deploy a tiny collection so we can exhaust supply cheaply.
        NftMint small = new NftMint("Tiny", "TNY", 3, 10, PRICE, "ipfs://hidden");
        small.setPhase(NftMint.Phase.Public);

        vm.deal(alice, 100 ether);
        vm.prank(alice);
        small.publicMint{ value: 3 * PRICE }(3); // exactly maxSupply
        assertEq(small.totalMinted(), 3);

        vm.prank(bob);
        vm.deal(bob, 10 ether);
        vm.expectRevert(abi.encodeWithSelector(NftMint.ExceedsMaxSupply.selector, 1, 0));
        small.publicMint{ value: PRICE }(1);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Withdraw
    // ─────────────────────────────────────────────────────────────────────────

    function test_Withdraw() public {
        nft.setPhase(NftMint.Phase.Public);
        vm.prank(alice);
        nft.publicMint{ value: 4 * PRICE }(4);
        assertEq(address(nft).balance, 4 * PRICE);

        uint256 before = treasury.balance;
        nft.withdraw(payable(treasury));
        assertEq(address(nft).balance, 0);
        assertEq(treasury.balance, before + 4 * PRICE);
    }

    function test_RevertWhen_WithdrawNotOwner() public {
        nft.setPhase(NftMint.Phase.Public);
        vm.prank(alice);
        nft.publicMint{ value: PRICE }(1);

        vm.prank(alice);
        vm.expectRevert(); // OwnableUnauthorizedAccount
        nft.withdraw(payable(alice));
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Reveal / metadata
    // ─────────────────────────────────────────────────────────────────────────

    function test_RevealFlow() public {
        nft.setPhase(NftMint.Phase.Public);
        vm.prank(alice);
        nft.publicMint{ value: PRICE }(1);

        // Pre-reveal: placeholder.
        assertEq(nft.tokenURI(1), "ipfs://hidden/hidden.json");

        // Post-reveal: base + id + .json.
        nft.reveal("ipfs://realcid/");
        assertEq(nft.tokenURI(1), "ipfs://realcid/1.json");
    }

    function test_OwnerMint() public {
        nft.ownerMint(treasury, 10); // reserve bypasses per-wallet cap
        assertEq(nft.balanceOf(treasury), 10);
        assertEq(nft.totalMinted(), 10);
    }

    function test_RevertWhen_SetMerkleRootNotOwner() public {
        vm.prank(alice);
        vm.expectRevert();
        nft.setMerkleRoot(bytes32(uint256(1)));
    }

    function test_IsAllowlisted() public view {
        bytes32[] memory proof = _proofFor(2); // carol
        assertTrue(nft.isAllowlisted(carol, proof));
        assertFalse(nft.isAllowlisted(mallory, proof));
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Merkle helpers (mirror OZ sorted-pair hashing)
    // ─────────────────────────────────────────────────────────────────────────

    function _leaf(address a) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(a));
    }

    /// @dev Commutative hash of two nodes (OZ {MerkleProof} sorts the pair before hashing).
    function _hashPair(bytes32 a, bytes32 b) internal pure returns (bytes32) {
        return a < b ? keccak256(abi.encodePacked(a, b)) : keccak256(abi.encodePacked(b, a));
    }

    /// @dev Root of a balanced 4-leaf tree.
    function _root4(bytes32 l0, bytes32 l1, bytes32 l2, bytes32 l3)
        internal
        pure
        returns (bytes32)
    {
        return _hashPair(_hashPair(l0, l1), _hashPair(l2, l3));
    }

    /// @dev Proof for leaf index `i` in the 4-leaf tree built in {setUp}.
    function _proofFor(uint256 i) internal view returns (bytes32[] memory proof) {
        proof = new bytes32[](2);
        if (i == 0) {
            proof[0] = leaves[1];
            proof[1] = _hashPair(leaves[2], leaves[3]);
        } else if (i == 1) {
            proof[0] = leaves[0];
            proof[1] = _hashPair(leaves[2], leaves[3]);
        } else if (i == 2) {
            proof[0] = leaves[3];
            proof[1] = _hashPair(leaves[0], leaves[1]);
        } else {
            proof[0] = leaves[2];
            proof[1] = _hashPair(leaves[0], leaves[1]);
        }
    }
}
