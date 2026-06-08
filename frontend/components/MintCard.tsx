"use client";

import { useEffect, useMemo, useState } from "react";
import { useAccount, useReadContract, useReadContracts, useWriteContract, useWaitForTransactionReceipt } from "wagmi";
import { formatEther } from "viem";
import { CONTRACT_ADDRESS, nftMintAbi, Phase, PHASE_LABEL } from "@/lib/contract";
import type { MerkleData } from "@/lib/merkle";

/**
 * MintCard — the core of the dApp.
 *
 * Responsibilities:
 *  - Read collection state (phase, price, supply, per-wallet cap) from chain.
 *  - Look up the connected wallet's Merkle proof from the static /merkle.json.
 *  - Drive the correct mint call (allowlistMint vs publicMint) for the phase.
 *  - Reflect transaction lifecycle (submitted → mining → confirmed).
 */
export function MintCard() {
  const { address, isConnected } = useAccount();
  const [quantity, setQuantity] = useState(1);
  const [merkle, setMerkle] = useState<MerkleData | null>(null);

  // Load the static merkle artifact once. Served from /public/merkle.json.
  useEffect(() => {
    fetch("/merkle.json")
      .then((r) => (r.ok ? r.json() : null))
      .then((data: MerkleData | null) => setMerkle(data))
      .catch(() => setMerkle(null));
  }, []);

  // Batch the collection reads into a single multicall.
  const { data: reads, refetch } = useReadContracts({
    contracts: [
      { address: CONTRACT_ADDRESS, abi: nftMintAbi, functionName: "phase" },
      { address: CONTRACT_ADDRESS, abi: nftMintAbi, functionName: "price" },
      { address: CONTRACT_ADDRESS, abi: nftMintAbi, functionName: "MAX_SUPPLY" },
      { address: CONTRACT_ADDRESS, abi: nftMintAbi, functionName: "MAX_PER_WALLET" },
      { address: CONTRACT_ADDRESS, abi: nftMintAbi, functionName: "totalMinted" },
    ],
    query: { refetchInterval: 15_000 },
  });

  const phase = (reads?.[0]?.result ?? Phase.Closed) as Phase;
  const price = (reads?.[1]?.result ?? 0n) as bigint;
  const maxSupply = (reads?.[2]?.result ?? 0n) as bigint;
  const maxPerWallet = (reads?.[3]?.result ?? 0n) as bigint;
  const totalMinted = (reads?.[4]?.result ?? 0n) as bigint;

  // How many the connected wallet has already minted (for the per-wallet cap).
  const { data: minted } = useReadContract({
    address: CONTRACT_ADDRESS,
    abi: nftMintAbi,
    functionName: "numberMinted",
    args: address ? [address] : undefined,
    query: { enabled: Boolean(address) },
  });
  const alreadyMinted = (minted ?? 0n) as bigint;

  // Proof lookup: addresses are stored lowercased in the artifact.
  const proof = useMemo<`0x${string}`[]>(() => {
    if (!merkle || !address) return [];
    return merkle.proofs[address.toLowerCase()] ?? [];
  }, [merkle, address]);

  const isOnAllowlist = proof.length > 0 || (merkle?.proofs?.[address?.toLowerCase() ?? ""] !== undefined);

  // Write + receipt tracking.
  const { writeContract, data: txHash, isPending, error: writeError } = useWriteContract();
  const { isLoading: isConfirming, isSuccess: isConfirmed } = useWaitForTransactionReceipt({
    hash: txHash,
  });

  // Refresh supply once a mint confirms.
  useEffect(() => {
    if (isConfirmed) refetch();
  }, [isConfirmed, refetch]);

  const remaining = maxSupply > totalMinted ? maxSupply - totalMinted : 0n;
  const soldOut = remaining === 0n && maxSupply > 0n;
  const walletRemaining = maxPerWallet > alreadyMinted ? maxPerWallet - alreadyMinted : 0n;
  const cost = price * BigInt(quantity);

  // Can the connected wallet mint right now?
  const allowlistReady = phase === Phase.Allowlist && isOnAllowlist && proof.length >= 0;
  const canMint =
    isConnected &&
    !soldOut &&
    walletRemaining >= BigInt(quantity) &&
    quantity > 0 &&
    (phase === Phase.Public || (phase === Phase.Allowlist && isOnAllowlist));

  function handleMint() {
    if (phase === Phase.Allowlist) {
      writeContract({
        address: CONTRACT_ADDRESS,
        abi: nftMintAbi,
        functionName: "allowlistMint",
        args: [BigInt(quantity), proof],
        value: cost,
      });
    } else if (phase === Phase.Public) {
      writeContract({
        address: CONTRACT_ADDRESS,
        abi: nftMintAbi,
        functionName: "publicMint",
        args: [BigInt(quantity)],
        value: cost,
      });
    }
  }

  const supplyPct = maxSupply > 0n ? Number((totalMinted * 100n) / maxSupply) : 0;

  return (
    <section className="card">
      <div className="card-head">
        <h2>Loxee Genesis</h2>
        <span className={`badge phase-${phase}`}>{PHASE_LABEL[phase]} phase</span>
      </div>

      {/* Supply counter */}
      <div className="supply">
        <div className="supply-row">
          <span>Minted</span>
          <strong>
            {totalMinted.toString()} / {maxSupply.toString()}
          </strong>
        </div>
        <div className="progress">
          <div className="progress-bar" style={{ width: `${supplyPct}%` }} />
        </div>
      </div>

      {/* Allowlist status */}
      {phase === Phase.Allowlist && isConnected && (
        <p className={`note ${isOnAllowlist ? "ok" : "warn"}`}>
          {isOnAllowlist
            ? "✓ Your wallet is on the allowlist."
            : "✗ This wallet is not on the allowlist. Switch wallets or wait for the public phase."}
        </p>
      )}

      {/* Quantity selector */}
      <div className="qty">
        <button
          className="btn btn-ghost"
          onClick={() => setQuantity((q) => Math.max(1, q - 1))}
          disabled={quantity <= 1}
        >
          −
        </button>
        <span className="qty-val">{quantity}</span>
        <button
          className="btn btn-ghost"
          onClick={() =>
            setQuantity((q) => Math.min(Number(walletRemaining) || 1, q + 1))
          }
          disabled={BigInt(quantity) >= walletRemaining}
        >
          +
        </button>
      </div>

      <div className="cost-row">
        <span>Total</span>
        <strong>{price > 0n ? `${formatEther(cost)} ETH` : "—"}</strong>
      </div>

      {/* Mint button */}
      <button className="btn btn-primary" onClick={handleMint} disabled={!canMint || isPending || isConfirming}>
        {!isConnected
          ? "Connect to mint"
          : soldOut
            ? "Sold out"
            : phase === Phase.Closed
              ? "Mint not open"
              : isPending
                ? "Confirm in wallet…"
                : isConfirming
                  ? "Minting…"
                  : `Mint ${quantity}`}
      </button>

      {/* Feedback */}
      {walletRemaining === 0n && isConnected && !soldOut && (
        <p className="note warn">You've reached the per-wallet limit ({maxPerWallet.toString()}).</p>
      )}
      {isConfirmed && <p className="note ok">Minted! Welcome to Loxee Genesis. 🎉</p>}
      {writeError && (
        <p className="note err">{(writeError as { shortMessage?: string }).shortMessage ?? "Transaction failed."}</p>
      )}
    </section>
  );
}
