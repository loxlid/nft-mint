/**
 * On-chain config + a hand-written ABI for the {NftMint} contract.
 *
 * Only the fragments the dApp actually calls are included — this keeps the
 * bundle small and the types tight. Keep this in sync with contracts/src/NftMint.sol.
 */

export const CONTRACT_ADDRESS = (process.env.NEXT_PUBLIC_CONTRACT_ADDRESS ??
  "0x0000000000000000000000000000000000000000") as `0x${string}`;

/** Sale phases — must match the Solidity `enum Phase`. */
export enum Phase {
  Closed = 0,
  Allowlist = 1,
  Public = 2,
}

export const PHASE_LABEL: Record<Phase, string> = {
  [Phase.Closed]: "Closed",
  [Phase.Allowlist]: "Allowlist",
  [Phase.Public]: "Public",
};

export const nftMintAbi = [
  // ── reads ──────────────────────────────────────────────────────────────
  {
    type: "function",
    name: "phase",
    stateMutability: "view",
    inputs: [],
    outputs: [{ type: "uint8" }],
  },
  {
    type: "function",
    name: "price",
    stateMutability: "view",
    inputs: [],
    outputs: [{ type: "uint256" }],
  },
  {
    type: "function",
    name: "MAX_SUPPLY",
    stateMutability: "view",
    inputs: [],
    outputs: [{ type: "uint256" }],
  },
  {
    type: "function",
    name: "MAX_PER_WALLET",
    stateMutability: "view",
    inputs: [],
    outputs: [{ type: "uint256" }],
  },
  {
    type: "function",
    name: "totalMinted",
    stateMutability: "view",
    inputs: [],
    outputs: [{ type: "uint256" }],
  },
  {
    type: "function",
    name: "numberMinted",
    stateMutability: "view",
    inputs: [{ name: "account", type: "address" }],
    outputs: [{ type: "uint256" }],
  },
  {
    type: "function",
    name: "isAllowlisted",
    stateMutability: "view",
    inputs: [
      { name: "account", type: "address" },
      { name: "proof", type: "bytes32[]" },
    ],
    outputs: [{ type: "bool" }],
  },
  // ── writes ─────────────────────────────────────────────────────────────
  {
    type: "function",
    name: "allowlistMint",
    stateMutability: "payable",
    inputs: [
      { name: "quantity", type: "uint256" },
      { name: "proof", type: "bytes32[]" },
    ],
    outputs: [],
  },
  {
    type: "function",
    name: "publicMint",
    stateMutability: "payable",
    inputs: [{ name: "quantity", type: "uint256" }],
    outputs: [],
  },
] as const;
