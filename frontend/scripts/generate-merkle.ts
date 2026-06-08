/**
 * generate-merkle.ts
 *
 * Builds the allowlist Merkle tree consumed by both the contract and the dApp.
 *
 *   input :  allowlist.json   — a JSON array of addresses, e.g.
 *              ["0xAbc...", "0xDef...", ...]
 *   output:  public/merkle.json — { root, proofs, count, generatedAt }
 *
 * The scheme matches `NftMint.sol` exactly:
 *   - leaf      = keccak256(abi.encodePacked(address))   (single hash, 20-byte packed addr)
 *   - parent    = keccak256(sortedPair(left, right))     (commutative, OZ MerkleProof style)
 *
 * After running, set the printed `root` on-chain with `setMerkleRoot(root)` and
 * ship public/merkle.json with the frontend so wallets can look up their proof.
 *
 * Usage:
 *   npx tsx scripts/generate-merkle.ts [path/to/allowlist.json]
 */

import { readFileSync, writeFileSync, mkdirSync, existsSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { keccak256, encodePacked, isAddress, getAddress, type Hex } from "viem";

const INPUT = process.argv[2] ?? resolve(process.cwd(), "allowlist.json");
const OUTPUT = resolve(process.cwd(), "public/merkle.json");

/** keccak256(abi.encodePacked(addr)) — the tree leaf for one allowlisted address. */
function leafOf(addr: Hex): Hex {
  return keccak256(encodePacked(["address"], [addr]));
}

/** keccak256 of the two children in ascending byte order (commutative hashing). */
function hashPair(a: Hex, b: Hex): Hex {
  const [lo, hi] = a.toLowerCase() < b.toLowerCase() ? [a, b] : [b, a];
  return keccak256(encodePacked(["bytes32", "bytes32"], [lo, hi]));
}

/** Build every tree level bottom-up. Returns layers[0] = leaves, last = [root]. */
function buildLayers(leaves: Hex[]): Hex[][] {
  if (leaves.length === 0) throw new Error("allowlist is empty");
  const layers: Hex[][] = [leaves];
  while (layers[layers.length - 1].length > 1) {
    const prev = layers[layers.length - 1];
    const next: Hex[] = [];
    for (let i = 0; i < prev.length; i += 2) {
      // Odd node out is promoted unchanged (standard OZ-compatible behaviour).
      next.push(i + 1 < prev.length ? hashPair(prev[i], prev[i + 1]) : prev[i]);
    }
    layers.push(next);
  }
  return layers;
}

/** Sibling path from a leaf index up to the root. */
function proofFor(layers: Hex[][], index: number): Hex[] {
  const proof: Hex[] = [];
  let idx = index;
  for (let level = 0; level < layers.length - 1; level++) {
    const layer = layers[level];
    const pairIndex = idx % 2 === 0 ? idx + 1 : idx - 1;
    if (pairIndex < layer.length) proof.push(layer[pairIndex]);
    idx = Math.floor(idx / 2);
  }
  return proof;
}

function main() {
  if (!existsSync(INPUT)) {
    console.error(`✗ allowlist file not found: ${INPUT}`);
    console.error('  Create one: ["0xabc...", "0xdef...", ...]');
    process.exit(1);
  }

  const raw = JSON.parse(readFileSync(INPUT, "utf8")) as string[];
  if (!Array.isArray(raw)) throw new Error("allowlist.json must be a JSON array of addresses");

  // Normalise: checksum, validate, dedupe.
  const seen = new Set<string>();
  const addresses: Hex[] = [];
  for (const a of raw) {
    if (!isAddress(a)) {
      console.warn(`  skipping invalid address: ${a}`);
      continue;
    }
    const checksummed = getAddress(a);
    if (seen.has(checksummed.toLowerCase())) continue;
    seen.add(checksummed.toLowerCase());
    addresses.push(checksummed);
  }

  if (addresses.length === 0) throw new Error("no valid addresses after validation");

  // Leaves are sorted so the tree is deterministic regardless of input order.
  const sorted = [...addresses].sort((x, y) => (x.toLowerCase() < y.toLowerCase() ? -1 : 1));
  const leaves = sorted.map(leafOf);
  const layers = buildLayers(leaves);
  const root = layers[layers.length - 1][0];

  // Map each address to its proof (keyed lowercased, as the dApp expects).
  const proofs: Record<string, Hex[]> = {};
  sorted.forEach((addr, i) => {
    proofs[addr.toLowerCase()] = proofFor(layers, i);
  });

  const artifact = {
    root,
    proofs,
    count: sorted.length,
    generatedAt: new Date().toISOString(),
  };

  mkdirSync(dirname(OUTPUT), { recursive: true });
  writeFileSync(OUTPUT, JSON.stringify(artifact, null, 2));

  console.log(`✓ ${sorted.length} addresses → ${OUTPUT}`);
  console.log(`  merkle root: ${root}`);
  console.log(`  next: setMerkleRoot("${root}") on-chain`);
}

main();
