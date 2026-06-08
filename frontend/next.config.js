/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  // viem/wagmi ship modern ESM; nothing special needed for the app router.
  // Allow IPFS gateway images if you render token art client-side.
  images: {
    remotePatterns: [
      { protocol: "https", hostname: "ipfs.io" },
      { protocol: "https", hostname: "*.ipfs.nftstorage.link" },
    ],
  },
};

module.exports = nextConfig;
