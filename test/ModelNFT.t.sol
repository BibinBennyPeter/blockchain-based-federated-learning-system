// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/ModelRegistry.sol";
import "../src/ModelNFT.sol";

contract ModelNFTTest is Test {
    ModelRegistry public registry;
    ModelNFT public nft;

    address public admin = address(this);
    address public relayer;
    address public contributor;
    address public royaltyReceiver;

    function setUp() public {
        relayer = vm.addr(1);
        contributor = vm.addr(2);
        royaltyReceiver = vm.addr(3);

        // Deploy ModelRegistry and give RELAYER_ROLE to relayer
        registry = new ModelRegistry(admin);
        bytes32 RELAYER_ROLE = registry.RELAYER_ROLE();
        registry.grantRole(RELAYER_ROLE, relayer);

        // Deploy ModelNFT
        nft = new ModelNFT(address(registry), admin);

        // Grant PUBLISHER_ROLE to relayer so it can mint
        bytes32 PUBLISHER_ROLE = nft.PUBLISHER_ROLE();
        nft.grantRole(PUBLISHER_ROLE, relayer);
    }

    function testMintByRelayerForPublishedModel() public {
        // publish a model via relayer
        address[] memory contribs = new address[](1);
        contribs[0] = contributor;

        vm.prank(relayer);
        uint256 modelId = registry.publishModel("ipfs://model1", keccak256(abi.encodePacked("meta1")), 1000, 5, contribs);

        // relayer mints NFT for model
        string memory uri = "ipfs://nftmeta1";
        uint96 royaltyBps = 500; // 5%
        vm.prank(relayer);
        uint256 tokenId = nft.mintModelNFT(contributor, modelId, uri, royaltyReceiver, royaltyBps);

        // verify token ownership and mappings
        assertEq(nft.ownerOf(tokenId), contributor);
        assertEq(nft.modelIdByToken(tokenId), modelId);
        assertEq(nft.tokenIdByModel(modelId), tokenId);

        // tokenURI returns stored value
        assertEq(nft.tokenURI(tokenId), uri);

        // Verify royaltyInfo - for sale price X, receiver and amount match
        uint256 salePrice = 1_000_00; // 100,000 (arbitrary)
        (address recv, uint256 amount) = nft.royaltyInfo(tokenId, salePrice);
        assertEq(recv, royaltyReceiver);
        // expected amount = salePrice * royaltyBps / 10000
        assertEq(amount, (salePrice * royaltyBps) / 10000);
    }

    function testUnauthorizedCannotMint() public {
        // publish a model via relayer
        address[] memory contribs = new address[](1);
        contribs[0] = contributor;

        vm.prank(relayer);
        uint256 modelId = registry.publishModel("ipfs://model2", keccak256(abi.encodePacked("meta2")), 500, 2, contribs);

        // try mint with an unauthorized address (not relayer nor publisher)
        vm.prank(contributor);
        vm.expectRevert(); // UnauthorizedMinter
        nft.mintModelNFT(contributor, modelId, "ipfs://x", royaltyReceiver, 100);
    }

    function testMintInvalidModelReverts() public {
        // modelId 999 does not exist yet
        vm.prank(relayer);
        vm.expectRevert(); // InvalidModelId custom error
        nft.mintModelNFT(contributor, 999, "ipfs://x", royaltyReceiver, 100);
    }

    function testRoyaltyTooHighReverts() public {
        // publish a model
        address[] memory contribs = new address[](1);
        contribs[0] = contributor;

        vm.prank(relayer);
        uint256 modelId = registry.publishModel("ipfs://model3", keccak256(abi.encodePacked("meta3")), 700, 1, contribs);

        // try to mint with royalty too high
        vm.prank(relayer);
        vm.expectRevert(); // RoyaltyTooHigh
        nft.mintModelNFT(contributor, modelId, "ipfs://x", royaltyReceiver, 2000); // >1000 cap
    }
}
