/**
 * Shape of the static merkle artifact produced by scripts/generate-merkle.ts
 * and served from /public/merkle.json. The frontend looks up the connected
 * wallet's proof here without needing any backend.
 */
export interface MerkleData {
  /** 0x-prefixed 32-byte merkle root (also set on-chain via setMerkleRoot). */
  root: `0x${string}`;
  /** Lowercased address => its merkle proof. */
  proofs: Record<string, `0x${string}`[]>;
  /** Metadata for display / sanity checks. */
  count: number;
  generatedAt: string;
}
