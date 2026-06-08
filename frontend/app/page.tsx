import { ConnectButton } from "@/components/ConnectButton";
import { MintCard } from "@/components/MintCard";

/**
 * Mint landing page.
 *
 * Server Component shell — the interactive bits (wallet connect, on-chain
 * reads, the mint transaction) live in the client components it renders.
 */
export default function Page() {
  return (
    <main className="page">
      <header className="topbar">
        <div className="brand">
          <span className="brand-mark">◆</span>
          <span className="brand-name">LOXEE</span>
        </div>
        <ConnectButton />
      </header>

      <div className="hero">
        <h1>Loxee Genesis</h1>
        <p className="tagline">
          A 5,000-piece ERC-721A collection on Base. Allowlist first, then open
          to the public. Proofs verified on-chain.
        </p>
      </div>

      <MintCard />

      <footer className="foot">
        <a href="https://github.com/loxee/nft-mint" target="_blank" rel="noreferrer">
          Contracts &amp; source on GitHub
        </a>
        <span className="dot">·</span>
        <span>Built on Base</span>
      </footer>
    </main>
  );
}
