// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/ModelRegistry.sol";

contract ModelRegistryTest is Test {
    ModelRegistry public registry;

    address public admin = address(this);
    address public relayer;
    address public contributorA;
    address public contributorB;
    address public nftContract;

    function setUp() public {
        // deterministic test addresses using vm.addr
        relayer = vm.addr(1);
        contributorA = vm.addr(2);
        contributorB = vm.addr(3);
        nftContract = vm.addr(4);

        // deploy registry with admin == this test contract
        registry = new ModelRegistry(admin);

        // grant RELAYER_ROLE to relayer
        bytes32 RELAYER_ROLE = registry.RELAYER_ROLE();
        registry.grantRole(RELAYER_ROLE, relayer);
    }

    function testRegisterRoundCommitByContributor() public {
        bytes32 commitHash = keccak256(abi.encodePacked("commit1"));
        uint256 roundId = 1;

        vm.prank(contributorA);
        uint256 commitId = registry.registerRoundCommit(commitHash, roundId);

        (bytes32 h, address who, uint256 r, uint256 ts) = registry.getCommit(commitId);
        assertEq(h, commitHash);
        assertEq(who, contributorA);
        assertEq(r, roundId);
        assertTrue(ts > 0);

        assertEq(registry.totalCommits(), 1);
    }

    function testRegisterRoundCommitsBatchByRelayer() public {
        // declare arrays with proper memory allocation
        bytes32[] memory hashes = new bytes32[](2);
        uint256[] memory rounds = new uint256[](2);
        address[] memory contribs = new address[](2);

        hashes[0] = keccak256(abi.encodePacked("c1"));
        hashes[1] = keccak256(abi.encodePacked("c2"));
        rounds[0] = 10;
        rounds[1] = 10;
        contribs[0] = contributorA;
        contribs[1] = contributorB;

        vm.prank(relayer);
        registry.registerRoundCommits(hashes, rounds, contribs);

        assertEq(registry.totalCommits(), 2);
    }

    function testDuplicateCommitHashReverts() public {
        bytes32 commitHash = keccak256(abi.encodePacked("commitX"));
        vm.prank(contributorA);
        registry.registerRoundCommit(commitHash, 1);

        vm.prank(contributorB);
        vm.expectRevert(bytes("ModelRegistry: hash used"));
        registry.registerRoundCommit(commitHash, 1);
    }

    function testPublishModelAndGetModel() public {
        // declare contributor array with proper memory allocation
        address[] memory contribs = new address[](2);
        contribs[0] = contributorA;
        contribs[1] = contributorB;

        string memory cid = "ipfs://fakeCid";
        bytes32 metaHash = keccak256(abi.encodePacked("meta"));
        uint256 quality = 900; // demo metric
        uint256 dpEps = 10;

        vm.prank(relayer);
        uint256 modelId = registry.publishModel(cid, metaHash, quality, dpEps, contribs);

        (
            uint256 idOut,
            string memory ipfsOut,
            bytes32 mh,
            uint256 q,
            uint256 dp,
            address[] memory cs,
            uint256 ts,
            address publisher
        ) = registry.getModel(modelId);

        assertEq(idOut, modelId);
        assertEq(ipfsOut, cid);
        assertEq(mh, metaHash);
        assertEq(q, quality);
        assertEq(dp, dpEps);
        assertEq(cs.length, 2);
        assertEq(publisher, relayer);
    }

    function testLinkNFTByRelayer() public {
        // prepare contributors
        address[] memory contribs = new address[](1);
        contribs[0] = contributorA;

        vm.prank(relayer);
        uint256 modelId = registry.publishModel("ipfs://c2", keccak256(abi.encodePacked("m2")), 200, 3, contribs);

        uint256 tokenId = 123;
        vm.prank(relayer);
        registry.linkNFT(modelId, nftContract, tokenId);

        uint256 linked = registry.nftLinks(modelId, nftContract);
        assertEq(linked, tokenId);
    }

    function testAccessControlRejectsUnauthorizedBatch() public {
        bytes32[] memory hashes = new bytes32[](1);
        uint256[] memory rounds = new uint256[](1);
        address[] memory contribs = new address[](1);

        hashes[0] = keccak256(abi.encodePacked("x"));
        rounds[0] = 1;
        contribs[0] = contributorA;

        // contributor (not relayer) cannot call batch
        vm.prank(contributorA);
        vm.expectRevert(); // AccessControl revert
        registry.registerRoundCommits(hashes, rounds, contribs);
    }
}
