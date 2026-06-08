# NFT-MINT

A gas-efficient NFT mint stack: an **ERC-721A** collection with a two-phase mint (Merkle-gated **allowlist** → open **public**) and a **Next.js + Wagmi** mint dApp. Built for **Base**.

The allowlist tree lives off-chain — only the 32-byte Merkle root is stored on-chain, so adding addresses costs nothing in gas. ERC-721A batches mints into a single storage write, so minting five tokens costs roughly the same as minting one.

> ⚠️ Demo project. The contracts compile and pass tests but are **not audited**. Don't deploy to mainnet with real funds without an independent review.

---

## How it works

```
   allowlist.json                  ┌──────────────────────────┐
        │                          │  NftMint.sol (ERC-721A)   │
        ▼  generate-merkle.ts      │                          │
   ┌──────────────┐  root          │  phase: Closed →         │
   │ merkle tree  │ ───────────────►  Allowlist → Public      │
   │ root+proofs  │  setMerkleRoot │                          │
   └──────────────┘                │  allowlistMint(qty,proof)│
        │ proofs                   │  publicMint(qty)         │
        ▼  public/merkle.json      │  • MAX_SUPPLY cap        │
   ┌──────────────┐  proof lookup  │  • MAX_PER_WALLET cap    │
   │ Next.js dApp │ ───────────────►  • MerkleProof.verify    │
   │ (Wagmi/viem) │   mint tx      │  • owner withdraw/reveal │
   └──────────────┘                └──────────────────────────┘
```

1. You build a Merkle tree from `allowlist.json` (`generate-merkle.ts`). The leaf for each address is `keccak256(abi.encodePacked(addr))`.
2. The 32-byte root goes on-chain via `setMerkleRoot`; the full proof set ships with the frontend as `public/merkle.json`.
3. During the **allowlist** phase, a wallet mints by submitting its proof — the contract verifies it against the stored root.
4. During the **public** phase, anyone can mint. Both phases share the global `MAX_SUPPLY` and per-wallet `MAX_PER_WALLET` caps.
5. The owner controls phase transitions, price, reveal, and withdrawal of proceeds.

---

## Repository layout

```
nft-mint/
├── contracts/                  Foundry project
│   ├── foundry.toml
│   ├── src/NftMint.sol         ERC-721A + Merkle allowlist + public mint
│   ├── script/Deploy.s.sol     env-driven deploy
│   ├── test/NftMint.t.sol      15 tests (allowlist, caps, withdraw, reveal)
│   └── Makefile
└── frontend/                   Next.js 14 (app router) + Wagmi v2 + viem
    ├── app/                    layout, page, providers, globals.css
    ├── components/             ConnectButton, MintCard
    ├── lib/                    contract ABI, wagmi config, merkle types
    ├── scripts/generate-merkle.ts
    └── allowlist.example.json
```

---

## Quick start

### Contracts (Foundry)

```bash
cd contracts
forge install        # pulls ERC721A, OpenZeppelin, forge-std
forge build
forge test           # 15 passing
```

Deploy (Base Sepolia shown). Parameters are read from the environment with sensible defaults:

```bash
cp ../.env.example ../.env   # set PRIVATE_KEY + RPC + explorer key
source ../.env

forge script script/Deploy.s.sol:DeployNftMint \
  --rpc-url base_sepolia \
  --broadcast --verify -vvvv
```

After deploy: `setMerkleRoot(root)` → `setPhase(1)` (allowlist) → `setPhase(2)` (public) → `reveal(baseURI)`.

### Allowlist tree

```bash
cd frontend
npm install
cp allowlist.example.json allowlist.json   # add your addresses
npm run merkle                              # writes public/merkle.json, prints root
```

Set the printed root on-chain with `setMerkleRoot`.

### Frontend (Next.js)

```bash
cd frontend
cp .env.example .env.local   # NEXT_PUBLIC_CONTRACT_ADDRESS, CHAIN_ID, RPC
npm run dev                  # http://localhost:3000
```

---

## Configuration

### Contract deploy params (env vars, with defaults)

- `NFT_NAME` — collection name (default `Loxee Genesis`)
- `NFT_SYMBOL` — symbol (default `LOXG`)
- `MAX_SUPPLY` — global cap (default `5000`)
- `MAX_PER_WALLET` — per-wallet cap across both phases (default `5`)
- `MINT_PRICE` — wei per token (default `0.01 ether`)
- `UNREVEALED_URI` — placeholder metadata until reveal
- `MERKLE_ROOT` — optional; set at deploy to be allowlist-ready immediately
- `PRIVATE_KEY` — deployer key (**never commit**)

### Frontend (`.env.local`)

- `NEXT_PUBLIC_CONTRACT_ADDRESS` — deployed `NftMint` address
- `NEXT_PUBLIC_CHAIN_ID` — `8453` (Base) or `84532` (Base Sepolia)
- `NEXT_PUBLIC_RPC_URL` — RPC endpoint
- `NEXT_PUBLIC_WALLETCONNECT_PROJECT_ID` — optional, enables WalletConnect

---

## Contract reference

`NftMint` is `ERC721A` + `Ownable`.

- `allowlistMint(uint256 quantity, bytes32[] proof)` — payable; allowlist phase only.
- `publicMint(uint256 quantity)` — payable; public phase only.
- `setPhase(Phase)` / `setMerkleRoot(bytes32)` / `setPrice(uint256)` — owner config.
- `reveal(string baseURI)` / `setBaseURI(string)` — metadata reveal.
- `withdraw()` — sweep proceeds to the owner.

Mint guards (shared by both phases): non-zero quantity, `MAX_SUPPLY`, `MAX_PER_WALLET` (via ERC721A's `_numberMinted`), and exact payment (`msg.value == price * quantity`).

---

## Tests

`forge test` covers: valid/invalid allowlist proofs, wrong-payment and wrong-phase reverts, per-wallet cap spanning both phases, max-supply enforcement, public mint, owner mint, the reveal flow, and access control on `setMerkleRoot` / `withdraw`. 15 tests, all passing.

---

## Tech stack

**Contracts:** Solidity 0.8.20 · Foundry · chiru-labs ERC721A · OpenZeppelin (MerkleProof, Ownable)
**Frontend:** Next.js 14 (app router) · TypeScript · Wagmi v2 · viem · TanStack Query

## License

MIT © Loxee
