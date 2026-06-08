-include ../.env
-include .env

.PHONY: install build test fmt snapshot clean coverage deploy-base-sepolia deploy-base

## install — fetch dependencies (forge-std, ERC721A, OpenZeppelin)
## Note: OpenZeppelin is pinned to v5.0.2 because it is the last 5.x line that
## compiles under solc 0.8.20 (later releases require ^0.8.24).
install:
	forge install foundry-rs/forge-std \
		chiru-labs/ERC721A \
		OpenZeppelin/openzeppelin-contracts@v5.0.2

## build — compile contracts
build:
	forge build

## test — run the full test suite (verbose)
test:
	forge test -vvv

## fmt — format Solidity sources
fmt:
	forge fmt

## snapshot — gas snapshot of the test suite
snapshot:
	forge snapshot

## coverage — line/branch coverage report
coverage:
	forge coverage

## clean — remove build artifacts
clean:
	forge clean

## deploy-base-sepolia — deploy to Base Sepolia testnet
deploy-base-sepolia:
	forge script script/Deploy.s.sol:DeployNftMint \
		--rpc-url $(BASE_SEPOLIA_RPC_URL) --broadcast --verify -vvvv

## deploy-base — deploy to Base mainnet
deploy-base:
	forge script script/Deploy.s.sol:DeployNftMint \
		--rpc-url $(BASE_RPC_URL) --broadcast --verify -vvvv
