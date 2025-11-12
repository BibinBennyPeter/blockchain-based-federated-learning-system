// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/RewardToken.sol";

contract RewardTokenTest is Test {
    RewardToken public token;

    address public admin = address(this); // test contract acts as admin
    address public alice = address(0xABCD);
    address public bob   = address(0xBEEF);

    uint256 constant DECIMALS = 1e18;
    uint256 constant CAP = 1_000_000 * DECIMALS;

    function setUp() public {
        token = new RewardToken("DemoReward", "RWD", admin, CAP);
    }

    function testMintByAdmin() public {
        uint256 amount = 100 * DECIMALS;
        token.mint(alice, amount);
        assertEq(token.balanceOf(alice), amount);
        assertEq(token.totalSupply(), amount);
    }

    function testMintFailsForNonMinter() public {
        uint256 amount = 10 * DECIMALS;
        vm.prank(alice);
        vm.expectRevert(); 
        token.mint(alice, amount);
    }

    function testCapEnforced() public {
        token.mint(alice, CAP);
        assertEq(token.totalSupply(), CAP);

        vm.expectRevert(bytes("RewardToken: cap exceeded"));
        token.mint(bob, 1 * DECIMALS);
    }

    function testPauseBlocksTransfersAndUnpauseAllows() public {
        uint256 amount = 50 * DECIMALS;
        token.mint(alice, amount);

        token.pause();

        vm.prank(alice);
        vm.expectRevert(bytes("RewardToken: token transfer while paused"));
        token.transfer(bob, 10 * DECIMALS);

        token.unpause();

        vm.prank(alice);
        token.transfer(bob, 10 * DECIMALS);

        assertEq(token.balanceOf(bob), 10 * DECIMALS);
        assertEq(token.balanceOf(alice), amount - 10 * DECIMALS);
    }

    function testBurnReducesSupply() public {
        uint256 amount = 20 * DECIMALS;
        token.mint(alice, amount);

        vm.prank(alice);
        token.burn(amount / 2);

        assertEq(token.balanceOf(alice), amount / 2);
        assertEq(token.totalSupply(), amount / 2);
    }
}
