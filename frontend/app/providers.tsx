"use client";

import { ReactNode, useState } from "react";
import { WagmiProvider } from "wagmi";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { wagmiConfig } from "@/lib/wagmi";

/**
 * Client-side provider tree. The app router renders Server Components by
 * default, so wagmi + react-query (both client-only) are isolated here and
 * mounted from the root layout.
 */
export function Providers({ children }: { children: ReactNode }) {
  // One QueryClient per browser session.
  const [queryClient] = useState(() => new QueryClient());

  return (
    <WagmiProvider config={wagmiConfig}>
      <QueryClientProvider client={queryClient}>{children}</QueryClientProvider>
    </WagmiProvider>
  );
}
