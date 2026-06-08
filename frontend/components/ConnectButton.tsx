"use client";

import { useAccount, useConnect, useDisconnect } from "wagmi";

/** Shorten an address for display, e.g. 0x1234…abcd. */
function truncate(addr: string) {
  return `${addr.slice(0, 6)}…${addr.slice(-4)}`;
}

/**
 * Minimal connect/disconnect control.
 *
 * When disconnected it offers the first available connector (typically the
 * injected browser wallet). A production build would render a modal listing
 * every connector; this keeps the demo focused on the mint flow.
 */
export function ConnectButton() {
  const { address, isConnected } = useAccount();
  const { connect, connectors, isPending } = useConnect();
  const { disconnect } = useDisconnect();

  if (isConnected && address) {
    return (
      <button className="btn btn-ghost" onClick={() => disconnect()}>
        {truncate(address)} · Disconnect
      </button>
    );
  }

  const connector = connectors[0];
  return (
    <button
      className="btn"
      disabled={!connector || isPending}
      onClick={() => connector && connect({ connector })}
    >
      {isPending ? "Connecting…" : "Connect Wallet"}
    </button>
  );
}
