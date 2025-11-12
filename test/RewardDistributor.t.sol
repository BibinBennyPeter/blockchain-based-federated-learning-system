// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/RewardDistributor.sol";
import "../src/RewardToken.sol";

contract RewardDistributorTest is Test {
    RewardDistributor public distributor;
    RewardToken public rewardToken;

    address public admin = address(this);
    address public relayer;
    address public alice;
    address public bob;
    address public carol;

    function setUp() public {
        // deterministic addresses
        relayer = vm.addr(1);
        alice = vm.addr(2);
        bob = vm.addr(3);
        carol = vm.addr(4);

        // Deploy reward token and mint tokens to admin (this)
        rewardToken = new RewardToken("DemoReward", "RWD", admin, 0); // uncapped for test
        // mint some tokens to this test (admin)
        rewardToken.mint(admin, 1000 ether);

        // Deploy distributor and fund it from admin
        distributor = new RewardDistributor(address(rewardToken), admin);

        // grant RELAYER_ROLE to relayer (admin has DEFAULT_ADMIN_ROLE)
        bytes32 RELAYER_ROLE = distributor.RELAYER_ROLE();
        distributor.grantRole(RELAYER_ROLE, relayer);
    }

    /* ---------- Helper: build merkle root & proof for small set ---------- */

    // Build leaves: keccak256(abi.encodePacked(index, account, amount))
    function _buildLeaves(address[] memory accounts, uint256[] memory amounts) internal pure returns (bytes32[] memory leaves) {
        require(accounts.length == amounts.length, "len mismatch");
        uint256 n = accounts.length;
        leaves = new bytes32[](n);
        for (uint256 i = 0; i < n; ++i) {
            leaves[i] = keccak256(abi.encodePacked(i, accounts[i], amounts[i]));
        }
    }

    // Canonical pair hash (matches OpenZeppelin MerkleProof ordering)
    function _hashPair(bytes32 a, bytes32 b) internal pure returns (bytes32) {
        return a < b ? keccak256(abi.encodePacked(a, b)) : keccak256(abi.encodePacked(b, a));
    }

    // Compute merkle root using canonical ordering (matches OpenZeppelin)
    function _computeRoot(bytes32[] memory leaves) internal pure returns (bytes32) {
        require(leaves.length > 0, "no leaves");
        // If single leaf, root is leaf
        if (leaves.length == 1) return leaves[0];

        // copy into a working array
        bytes32[] memory layer = leaves;

        while (layer.length > 1) {
            uint256 nextLen = (layer.length + 1) / 2;
            bytes32[] memory nextLayer = new bytes32[](nextLen);
            uint256 j = 0;
            for (uint256 i = 0; i < layer.length; i += 2) {
                if (i + 1 < layer.length) {
                    nextLayer[j] = _hashPair(layer[i], layer[i + 1]);
                } else {
                    // odd element, carry up
                    nextLayer[j] = layer[i];
                }
                j++;
            }
            layer = nextLayer;
        }
        return layer[0];
    }

    /* ---------- Tests ---------- */

    function testSetDistributionAndClaim_singleAndMultiple() public {
        // Build a small distribution for 3 recipients: alice, bob, carol
        address[] memory accounts = new address[](3);
        uint256[] memory amounts = new uint256[](3);

        accounts[0] = alice;
        accounts[1] = bob;
        accounts[2] = carol;

        amounts[0] = 10 ether;
        amounts[1] = 20 ether;
        amounts[2] = 30 ether;

        // Build leaves and merkle root
        bytes32[] memory leaves = _buildLeaves(accounts, amounts);
        bytes32 root = _computeRoot(leaves);

        uint256 modelId = 42;
        uint256 totalReward = amounts[0] + amounts[1] + amounts[2];

        // Transfer tokens from admin to distributor to fund it
        rewardToken.transfer(address(distributor), totalReward);

        // Set merkle root by relayer
        vm.prank(relayer);
        distributor.setDistributionMerkle(modelId, root, totalReward);

        // Verify distribution mapping created
        (bytes32 storedRoot, uint256 storedTotal, uint256 claimed) = distributor.distributions(modelId);
        assertEq(storedRoot, root);
        assertEq(storedTotal, totalReward);
        assertEq(claimed, 0);

        // Build proof for bob (index 1) manually for 3-leaf tree:
        // leaves: L0, L1, L2
        // layer1: H01 = hashPair(L0, L1), H2 = L2 (carried)
        // root = hashPair(H01, H2)
        
        // Compute intermediate hash using canonical ordering
        bytes32 H01 = _hashPair(leaves[0], leaves[1]);
        bytes32 rootExpected = _hashPair(H01, leaves[2]);
        assertEq(root, rootExpected);

        // bob's proof = [L0, L2]
        // Note: OpenZeppelin's MerkleProof will handle the ordering
        bytes32[] memory proofForBob = new bytes32[](2);
        proofForBob[0] = leaves[0]; // sibling at same layer
        proofForBob[1] = leaves[2]; // sibling at parent layer

        // Bob claims
        uint256 bobAmount = amounts[1];
        vm.prank(bob);
        distributor.claimMerkle(modelId, 1, bob, bobAmount, proofForBob);

        // Bob's balance should increase
        assertEq(rewardToken.balanceOf(bob), bobAmount);

        // Claimed amount updated in distribution
        (, , uint256 claimedAfter) = distributor.distributions(modelId);
        assertEq(claimedAfter, bobAmount);

        // Attempt double-claim should revert
        vm.prank(bob);
        vm.expectRevert(); // AlreadyClaimed
        distributor.claimMerkle(modelId, 1, bob, bobAmount, proofForBob);
    }
}
