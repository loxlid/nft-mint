import type { Metadata } from "next";
import { Providers } from "./providers";
import "./globals.css";

export const metadata: Metadata = {
  title: "Loxee Genesis — Mint",
  description:
    "Mint dApp for the Loxee Genesis ERC-721A collection on Base. Allowlist + public phases, on-chain Merkle proof verification.",
  keywords: ["NFT", "mint", "ERC-721A", "Base", "Merkle allowlist", "web3", "Loxee"],
  authors: [{ name: "Loxee" }],
};

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en">
      <body>
        <Providers>{children}</Providers>
      </body>
    </html>
  );
}
