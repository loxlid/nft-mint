// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import { Script, console2 } from "forge-std/Script.sol";
import { NftMint } from "../src/NftMint.sol";

/// @title DeployNftMint
/// @author Loxee
/// @notice Deploys the {NftMint} collection using parameters from the environment.
/// @dev All collection parameters are read from env vars so the same script works across
///      networks. After deploy you typically: (1) setMerkleRoot, (2) setPhase(Allowlist),
///      then later (3) setPhase(Public), and finally (4) reveal once art is pinned.
///
/// Usage:
///   forge script script/Deploy.s.sol:DeployNftMint \
///     --rpc-url $BASE_SEPOLIA_RPC_URL --broadcast --verify -vvvv
contract DeployNftMint is Script {
    function run() external returns (NftMint nft) {
        // Collection config (with sensible defaults so the script runs out-of-the-box on a fork).
        string memory name = vm.envOr("NFT_NAME", string("Loxee Genesis"));
        string memory symbol = vm.envOr("NFT_SYMBOL", string("LOXG"));
        uint256 maxSupply = vm.envOr("MAX_SUPPLY", uint256(5000));
        uint256 maxPerWallet = vm.envOr("MAX_PER_WALLET", uint256(5));
        uint256 mintPrice = vm.envOr("MINT_PRICE", uint256(0.01 ether));
        string memory unrevealedURI =
            vm.envOr("UNREVEALED_URI", string("ipfs://REPLACE_WITH_PREREVEAL_CID/hidden.json"));
        bytes32 merkleRoot = vm.envOr("MERKLE_ROOT", bytes32(0));

        uint256 pk = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(pk);

        nft = new NftMint(name, symbol, maxSupply, maxPerWallet, mintPrice, unrevealedURI);

        // If a root was supplied, set it now so the collection is allowlist-ready on deploy.
        if (merkleRoot != bytes32(0)) {
            nft.setMerkleRoot(merkleRoot);
        }

        vm.stopBroadcast();

        console2.log("NftMint deployed at:", address(nft));
        console2.log("  name:          ", name);
        console2.log("  symbol:        ", symbol);
        console2.log("  maxSupply:     ", maxSupply);
        console2.log("  maxPerWallet:  ", maxPerWallet);
        console2.log("  price (wei):   ", mintPrice);
        console2.log("");
        console2.log("Next steps:");
        console2.log("  1) setMerkleRoot(root)   if not set above");
        console2.log("  2) setPhase(1)           open allowlist");
        console2.log("  3) setPhase(2)           open public");
        console2.log("  4) reveal(baseURI)       after art is pinned");
    }
}
