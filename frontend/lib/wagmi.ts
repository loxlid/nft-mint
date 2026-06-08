import { http, createConfig, cookieStorage, createStorage } from "wagmi";
import { base, baseSepolia } from "wagmi/chains";
import { coinbaseWallet, injected, walletConnect } from "wagmi/connectors";

/**
 * Target chain selection.
 *
 * We support Base mainnet (8453) and Base Sepolia (84532). The active chain is
 * chosen from NEXT_PUBLIC_CHAIN_ID so the same build can point at testnet or
 * mainnet without code changes.
 */
const CHAIN_ID = Number(process.env.NEXT_PUBLIC_CHAIN_ID ?? base.id);
export const activeChain = CHAIN_ID === baseSepolia.id ? baseSepolia : base;

const rpcUrl = process.env.NEXT_PUBLIC_RPC_URL ?? activeChain.rpcUrls.default.http[0];
const walletConnectProjectId = process.env.NEXT_PUBLIC_WALLETCONNECT_PROJECT_ID ?? "";

/**
 * wagmi config.
 *
 * - `injected` covers MetaMask / Rabby / browser wallets.
 * - `coinbaseWallet` is first-class on Base.
 * - `walletConnect` is included only when a project id is configured.
 *
 * SSR-safe storage (cookies) is used so the app router doesn't hydrate-mismatch.
 */
export const wagmiConfig = createConfig({
  chains: [activeChain],
  connectors: [
    injected({ shimDisconnect: true }),
    coinbaseWallet({ appName: "Loxee Genesis Mint", preference: "all" }),
    ...(walletConnectProjectId
      ? [walletConnect({ projectId: walletConnectProjectId, showQrModal: true })]
      : []),
  ],
  storage: createStorage({ storage: cookieStorage }),
  ssr: true,
  transports: {
    [activeChain.id]: http(rpcUrl),
  },
});

declare module "wagmi" {
  interface Register {
    config: typeof wagmiConfig;
  }
}
