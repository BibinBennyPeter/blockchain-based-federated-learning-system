// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/RewardToken.sol";
import "../src/ModelRegistry.sol";
import "../src/ModelNFT.sol";
import "../src/RewardDistributor.sol";

contract Deploy is Script {
    function run() external {
        vm.startBroadcast();

        address admin = msg.sender;
        
        // ---------- Deploy contracts ----------
        RewardToken reward = new RewardToken("DemoReward", "RWD", admin, 0);
        ModelRegistry registry = new ModelRegistry(admin);
        ModelNFT nft = new ModelNFT(address(registry), admin);
        RewardDistributor distributor = new RewardDistributor(address(reward), admin);

        // ---------- Setup roles ----------
        registry.grantRole(registry.RELAYER_ROLE(), admin);
        nft.grantRole(nft.PUBLISHER_ROLE(), admin);
        distributor.grantRole(distributor.RELAYER_ROLE(), admin);

        // ---------- Mint and fund distributor ----------
        reward.mint(admin, 1000 ether);
        reward.transfer(address(distributor), 1000 ether);

        // ---------- Setup contributors ----------
        address[] memory contributors = new address[](2);
        contributors[0] = address(uint160(uint256(keccak256(abi.encodePacked("contrib1")))));
        contributors[1] = address(uint160(uint256(keccak256(abi.encodePacked("contrib2")))));

        // ---------- Register commits ----------
        bytes32[] memory commitHashes = new bytes32[](2);
        commitHashes[0] = keccak256(abi.encodePacked("commitA"));
        commitHashes[1] = keccak256(abi.encodePacked("commitB"));
        
        uint256[] memory roundIds = new uint256[](2);
        roundIds[0] = 1;
        roundIds[1] = 1;

        registry.registerRoundCommits(commitHashes, roundIds, contributors);

        // ---------- Publish model ----------
        uint256 modelId = registry.publishModel(
            "ipfs://fakeModelCID",
            keccak256(abi.encodePacked("model-metadata-json")),
            950,
            10,
            contributors
        );

        // ---------- Mint NFT ----------
        uint256 tokenId = nft.mintModelNFT(
            contributors[0],
            modelId,
            "ipfs://nft-metadata",
            admin,
            500
        );

        registry.linkNFT(modelId, address(nft), tokenId);

        // ---------- Setup Merkle distribution ----------
        uint256[] memory payoutAmounts = new uint256[](2);
        payoutAmounts[0] = 100 ether;
        payoutAmounts[1] = 200 ether;

        bytes32[] memory leaves = new bytes32[](2);
        leaves[0] = keccak256(abi.encodePacked(uint256(0), contributors[0], payoutAmounts[0]));
        leaves[1] = keccak256(abi.encodePacked(uint256(1), contributors[1], payoutAmounts[1]));

        bytes32 merkleRoot = leaves[0] < leaves[1] ? keccak256(abi.encodePacked(leaves[0], leaves[1])) : keccak256(abi.encodePacked(leaves[1], leaves[0]));

        distributor.setDistributionMerkle(modelId, merkleRoot, 300 ether);

        // ---------- Simulate claim ----------
        bytes32[] memory proof = new bytes32[](1);
        proof[0] = leaves[0];
        distributor.claimMerkle(modelId, 1, contributors[1], payoutAmounts[1], proof);

        // ---------- Log results ----------
        console.log("Deployment completed");
        console.log("Reward Token:", address(reward));
        console.log("Model ID:", modelId);
        console.log("Token ID:", tokenId);

        vm.stopBroadcast();
    }
}
