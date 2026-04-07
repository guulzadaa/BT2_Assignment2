// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MyToken} from "../src/MyToken.sol";

contract MyTokenTest is Test {
    MyToken token;
    address alice = address(0x1);
    address bob = address(0x2);
    address charlie = address(0x3);

    function setUp() public {
        token = new MyToken();
        token.mint(alice, 1000 ether);
        token.mint(bob, 500 ether);
    }

    function testOwnerIsDeployer() public view {
        assertEq(token.owner(), address(this));
    }

    function testMintIncreasesReceiverBalance() public {
        token.mint(charlie, 200 ether);
        assertEq(token.balanceOf(charlie), 200 ether);
    }

    function testMintIncreasesTotalSupply() public {
        uint256 beforeSupply = token.totalSupply();
        token.mint(charlie, 100 ether);
        assertEq(token.totalSupply(), beforeSupply + 100 ether);
    }

    function testOnlyOwnerCanMint() public {
        vm.prank(alice);
        vm.expectRevert(MyToken.NotOwner.selector);
        token.mint(alice, 1 ether);
    }

    function testMintToZeroAddressReverts() public {
        vm.expectRevert(MyToken.ZeroAddress.selector);
        token.mint(address(0), 100 ether);
    }

    function testMintZeroAmountReverts() public {
        vm.expectRevert(MyToken.ZeroAmount.selector);
        token.mint(alice, 0);
    }

    function testTransferWorks() public {
        vm.prank(alice);
        bool success = token.transfer(bob, 100 ether);
        assertTrue(success);
        assertEq(token.balanceOf(alice), 900 ether);
        assertEq(token.balanceOf(bob), 600 ether);
    }

    function testTransferRevertsWhenBalanceTooLow() public {
        vm.prank(alice);
        vm.expectRevert();
        bool success = token.transfer(bob, 5000 ether);
        success; 
    }

    function testApproveSetsAllowance() public {
        vm.prank(alice);
        bool success = token.approve(bob, 250 ether);
        assertTrue(success);
        assertEq(token.allowance(alice, bob), 250 ether);
    }

    function testTransferFromWorks() public {
        vm.prank(alice);
        token.approve(bob, 300 ether);
        vm.prank(bob);
        bool success = token.transferFrom(alice, charlie, 300 ether);
        assertTrue(success);
        assertEq(token.balanceOf(alice), 700 ether);
        assertEq(token.balanceOf(charlie), 300 ether);
        assertEq(token.allowance(alice, bob), 0);
    }

    function testTransferFromRevertsWithoutApproval() public {
        vm.prank(bob);
        vm.expectRevert();
        bool success = token.transferFrom(alice, charlie, 100 ether);
        success;
    }

    function testTransferFromRevertsWhenAllowanceTooLow() public {
        vm.prank(alice);
        token.approve(bob, 50 ether);
        vm.prank(bob);
        vm.expectRevert();
        bool success = token.transferFrom(alice, charlie, 100 ether);
        success;
    }

    function testTransferFromRevertsWhenBalanceTooLow() public {
        vm.prank(alice);
        token.approve(bob, 2000 ether);
        vm.prank(bob);
        vm.expectRevert();
        bool success = token.transferFrom(alice, charlie, 2000 ether);
        success;
    }

    function testFuzz_Transfer(address receiver, uint256 amount) public {
        vm.assume(receiver != address(0));
        vm.assume(receiver != alice);
        vm.assume(amount > 0);
        vm.assume(amount <= token.balanceOf(alice));
        uint256 aliceBefore = token.balanceOf(alice);
        uint256 receiverBefore = token.balanceOf(receiver);

        vm.prank(alice);
        bool success = token.transfer(receiver, amount);
        assertTrue(success);
        assertEq(token.balanceOf(alice), aliceBefore - amount);
        assertEq(token.balanceOf(receiver), receiverBefore + amount);
    }

    function testFuzz_Approve(address spender, uint256 amount) public {
        vm.assume(spender != address(0));
        vm.prank(alice);
        bool success = token.approve(spender, amount);
        assertTrue(success);
        assertEq(token.allowance(alice, spender), amount);
    }
}