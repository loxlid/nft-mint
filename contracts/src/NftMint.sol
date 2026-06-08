// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import { ERC721A } from "erc721a/contracts/ERC721A.sol";
import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";
import { MerkleProof } from "@openzeppelin/contracts/utils/cryptography/MerkleProof.sol";
import { Strings } from "@openzeppelin/contracts/utils/Strings.sol";

/// @title NftMint
/// @author Loxee
/// @notice A gas-efficient ERC-721A collection with a two-phase mint:
///         a Merkle-tree gated **allowlist** phase followed by an open **public** phase.
/// @dev Design goals:
///        - Cheap batch minting via chiru-labs ERC721A (one SSTORE per batch, not per token).
///        - Allowlist proven on-chain with OpenZeppelin {MerkleProof}; the tree itself lives
///          off-chain (see frontend/scripts/generate-merkle.ts) and only the 32-byte root is
///          stored here, so adding addresses costs nothing on-chain.
///        - Per-wallet and global supply caps enforced across *both* phases.
///        - Owner-controlled phase switch, pricing, reveal, and proceeds withdrawal.
contract NftMint is ERC721A, Ownable {
    using Strings for uint256;

    /// @notice Sale lifecycle. Minting is only open in {Allowlist} and {Public}.
    enum Phase {
        Closed, // 0 — no minting (default at deploy)
        Allowlist, // 1 — only addresses with a valid Merkle proof may mint
        Public // 2 — anyone may mint
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Immutable / config
    // ─────────────────────────────────────────────────────────────────────────

    /// @notice Hard cap on the number of tokens that can ever be minted.
    uint256 public immutable MAX_SUPPLY;

    /// @notice Maximum tokens a single wallet may mint across all phases combined.
    uint256 public immutable MAX_PER_WALLET;

    /// @notice Price per token in wei (same for both phases). Owner-adjustable.
    uint256 public price;

    /// @notice Current sale phase.
    Phase public phase;

    /// @notice Root of the allowlist Merkle tree. Leaves are keccak256(abi.encodePacked(addr)).
    bytes32 public merkleRoot;

    // ─────────────────────────────────────────────────────────────────────────
    // Metadata / reveal
    // ─────────────────────────────────────────────────────────────────────────

    /// @notice Whether metadata has been revealed. Before reveal every token returns {_unrevealedURI}.
    bool public revealed;

    /// @dev Base URI used post-reveal; tokenURI = baseURI + tokenId + ".json".
    string private _baseTokenURI;

    /// @dev Placeholder metadata returned for all tokens pre-reveal.
    string private _unrevealedURI;

    // ─────────────────────────────────────────────────────────────────────────
    // Events
    // ─────────────────────────────────────────────────────────────────────────

    event PhaseChanged(Phase indexed previous, Phase indexed current);
    event MerkleRootUpdated(bytes32 indexed root);
    event PriceUpdated(uint256 price);
    event Revealed(string baseURI);
    event Withdrawn(address indexed to, uint256 amount);

    // ─────────────────────────────────────────────────────────────────────────
    // Errors
    // ─────────────────────────────────────────────────────────────────────────

    error MintNotActive(Phase current);
    error WrongPhase(Phase expected, Phase current);
    error InvalidProof();
    error ExceedsMaxSupply(uint256 requested, uint256 remaining);
    error ExceedsWalletLimit(uint256 requested, uint256 alreadyMinted);
    error IncorrectPayment(uint256 sent, uint256 required);
    error ZeroQuantity();
    error WithdrawFailed();
    error NonexistentToken(uint256 tokenId);

    /// @param name_ Collection name.
    /// @param symbol_ Collection symbol.
    /// @param maxSupply_ Global mint cap.
    /// @param maxPerWallet_ Per-wallet mint cap (both phases combined).
    /// @param price_ Price per token in wei.
    /// @param unrevealedURI_ Placeholder metadata URI used until {reveal} is called.
    constructor(
        string memory name_,
        string memory symbol_,
        uint256 maxSupply_,
        uint256 maxPerWallet_,
        uint256 price_,
        string memory unrevealedURI_
    ) ERC721A(name_, symbol_) Ownable(msg.sender) {
        require(maxSupply_ > 0, "maxSupply=0");
        require(maxPerWallet_ > 0, "maxPerWallet=0");
        MAX_SUPPLY = maxSupply_;
        MAX_PER_WALLET = maxPerWallet_;
        price = price_;
        _unrevealedURI = unrevealedURI_;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Minting
    // ─────────────────────────────────────────────────────────────────────────

    /// @notice Mint during the allowlist phase. Caller must supply a valid Merkle proof.
    /// @param quantity Number of tokens to mint.
    /// @param proof Merkle proof for leaf = keccak256(abi.encodePacked(msg.sender)).
    function allowlistMint(uint256 quantity, bytes32[] calldata proof) external payable {
        if (phase != Phase.Allowlist) revert WrongPhase(Phase.Allowlist, phase);

        bytes32 leaf = keccak256(abi.encodePacked(msg.sender));
        if (!MerkleProof.verifyCalldata(proof, merkleRoot, leaf)) revert InvalidProof();

        _mintChecked(msg.sender, quantity);
    }

    /// @notice Mint during the open public phase.
    /// @param quantity Number of tokens to mint.
    function publicMint(uint256 quantity) external payable {
        if (phase != Phase.Public) revert WrongPhase(Phase.Public, phase);
        _mintChecked(msg.sender, quantity);
    }

    /// @dev Shared mint path: validates quantity, supply, wallet cap, and payment, then mints.
    function _mintChecked(address to, uint256 quantity) internal {
        if (quantity == 0) revert ZeroQuantity();

        uint256 remaining = MAX_SUPPLY - _totalMinted();
        if (quantity > remaining) revert ExceedsMaxSupply(quantity, remaining);

        // _numberMinted is ERC721A's per-address mint counter (independent of transfers).
        uint256 already = _numberMinted(to);
        if (already + quantity > MAX_PER_WALLET) revert ExceedsWalletLimit(quantity, already);

        uint256 cost = price * quantity;
        if (msg.value != cost) revert IncorrectPayment(msg.value, cost);

        _mint(to, quantity);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Owner controls
    // ─────────────────────────────────────────────────────────────────────────

    /// @notice Advance / change the sale phase.
    function setPhase(Phase newPhase) external onlyOwner {
        Phase previous = phase;
        phase = newPhase;
        emit PhaseChanged(previous, newPhase);
    }

    /// @notice Set or rotate the allowlist Merkle root.
    function setMerkleRoot(bytes32 root) external onlyOwner {
        merkleRoot = root;
        emit MerkleRootUpdated(root);
    }

    /// @notice Update the per-token mint price (wei).
    function setPrice(uint256 newPrice) external onlyOwner {
        price = newPrice;
        emit PriceUpdated(newPrice);
    }

    /// @notice Reveal the collection by setting the post-reveal base URI.
    /// @dev Once revealed, {tokenURI} returns `baseURI + tokenId + ".json"`.
    function reveal(string calldata baseURI) external onlyOwner {
        revealed = true;
        _baseTokenURI = baseURI;
        emit Revealed(baseURI);
    }

    /// @notice Update the post-reveal base URI without toggling reveal state.
    function setBaseURI(string calldata baseURI) external onlyOwner {
        _baseTokenURI = baseURI;
    }

    /// @notice Update the pre-reveal placeholder URI.
    function setUnrevealedURI(string calldata uri) external onlyOwner {
        _unrevealedURI = uri;
    }

    /// @notice Owner-only mint reserved for team / treasury (still bounded by MAX_SUPPLY).
    /// @dev Bypasses payment and the per-wallet cap; intended for a small reserve only.
    function ownerMint(address to, uint256 quantity) external onlyOwner {
        if (quantity == 0) revert ZeroQuantity();
        uint256 remaining = MAX_SUPPLY - _totalMinted();
        if (quantity > remaining) revert ExceedsMaxSupply(quantity, remaining);
        _mint(to, quantity);
    }

    /// @notice Withdraw all accumulated mint proceeds to `to`.
    function withdraw(address payable to) external onlyOwner {
        uint256 balance = address(this).balance;
        (bool ok,) = to.call{ value: balance }("");
        if (!ok) revert WithdrawFailed();
        emit Withdrawn(to, balance);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Views
    // ─────────────────────────────────────────────────────────────────────────

    /// @notice Total tokens minted so far (never decreases, even on burn).
    function totalMinted() external view returns (uint256) {
        return _totalMinted();
    }

    /// @notice Number of tokens `account` has minted (used for the per-wallet cap).
    function numberMinted(address account) external view returns (uint256) {
        return _numberMinted(account);
    }

    /// @notice Convenience helper: verify a proof for `account` against the current root.
    function isAllowlisted(address account, bytes32[] calldata proof) external view returns (bool) {
        bytes32 leaf = keccak256(abi.encodePacked(account));
        return MerkleProof.verifyCalldata(proof, merkleRoot, leaf);
    }

    /// @inheritdoc ERC721A
    function tokenURI(uint256 tokenId) public view override returns (string memory) {
        if (!_exists(tokenId)) revert NonexistentToken(tokenId);
        if (!revealed) return _unrevealedURI;
        string memory base = _baseTokenURI;
        return bytes(base).length == 0 ? "" : string.concat(base, tokenId.toString(), ".json");
    }

    /// @dev ERC721A starts token ids at 0 by default; start at 1 for friendlier metadata.
    function _startTokenId() internal pure override returns (uint256) {
        return 1;
    }
}
