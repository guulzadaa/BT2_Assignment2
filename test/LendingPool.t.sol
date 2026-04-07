// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MockERC20} from "../src/MockERC20.sol";
import {LendingPool} from "../src/LendingPool.sol";

contract LendingPoolTest is Test {
    MockERC20 collateralToken;
    MockERC20 borrowToken;
    LendingPool pool;

    address symbat = address(0x1);
    address amina = address(0x2);

    function setUp() public {
        collateralToken = new MockERC20("Collateral Token", "COL");
        borrowToken = new MockERC20("Borrow Token", "BRW");

        pool = new LendingPool(address(collateralToken), address(borrowToken));

        collateralToken.mint(symbat, 1_000_000 ether);
        borrowToken.mint(address(pool), 1_000_000 ether);

        collateralToken.mint(amina, 1_000_000 ether);
        borrowToken.mint(amina, 1_000_000 ether);

        vm.prank(symbat);
        collateralToken.approve(address(pool), type(uint256).max);
        vm.prank(symbat);
        borrowToken.approve(address(pool), type(uint256).max);

        vm.prank(amina);
        collateralToken.approve(address(pool), type(uint256).max);
        vm.prank(amina);
        borrowToken.approve(address(pool), type(uint256).max);
    }

    function _depositSymbat(uint256 amount) internal {
        vm.prank(symbat);
        pool.deposit(amount);
    }

    function testDepositWorks() public {
        _depositSymbat(1000 ether);

        (uint256 collateralAmount,,,) = pool.getPosition(symbat);
        assertEq(collateralAmount, 1000 ether);
    }

    function testDepositRevertsOnZeroAmount() public {
        vm.prank(symbat);
        vm.expectRevert(LendingPool.ZeroAmount.selector);
        pool.deposit(0);
    }

    function testBorrowWithinLTVWorks() public {
        _depositSymbat(1000 ether);

        vm.prank(symbat);
        pool.borrow(700 ether);

        (,uint256 borrowedAmount,,) = pool.getPosition(symbat);
        assertEq(borrowedAmount, 700 ether);
    }

    function testBorrowExceedingLTVReverts() public {
        _depositSymbat(1000 ether);

        vm.prank(symbat);
        vm.expectRevert(LendingPool.ExceedsLTV.selector);
        pool.borrow(800 ether);
    }

    function testBorrowWithZeroCollateralReverts() public {
        vm.prank(symbat);
        vm.expectRevert(LendingPool.ExceedsLTV.selector);
        pool.borrow(100 ether);
    }

    function testRepayPartialWorks() public {
        _depositSymbat(1000 ether);

        vm.prank(symbat);
        pool.borrow(600 ether);

        vm.prank(symbat);
        pool.repay(200 ether);

        (,uint256 borrowedAmount,,) = pool.getPosition(symbat);
        assertEq(borrowedAmount, 400 ether);
    }

    function testRepayFullWorks() public {
        _depositSymbat(1000 ether);

        vm.prank(symbat);
        pool.borrow(600 ether);

        vm.prank(symbat);
        pool.repay(600 ether);

        (,uint256 borrowedAmount,,) = pool.getPosition(symbat);
        assertEq(borrowedAmount, 0);
    }

    function testRepayRevertsWhenNoDebt() public {
        vm.prank(symbat);
        vm.expectRevert(LendingPool.NothingToRepay.selector);
        pool.repay(100 ether);
    }

    function testWithdrawWorksWhenNoDebt() public {
        _depositSymbat(1000 ether);

        vm.prank(symbat);
        pool.withdraw(400 ether);

        (uint256 collateralAmount,,,) = pool.getPosition(symbat);
        assertEq(collateralAmount, 600 ether);
    }

    function testWithdrawRevertsWhenOutstandingDebtMakesPositionUnsafe() public {
        _depositSymbat(1000 ether);

        vm.prank(symbat);
        pool.borrow(700 ether);

        vm.prank(symbat);
        vm.expectRevert(LendingPool.OutstandingDebt.selector);
        pool.withdraw(100 ether);
    }

    function testInterestAccruesOverTime() public {
        _depositSymbat(1000 ether);

        vm.prank(symbat);
        pool.borrow(500 ether);

        uint256 debtBefore = pool.currentDebt(symbat);

        vm.warp(block.timestamp + 30 days);

        uint256 debtAfter = pool.currentDebt(symbat);

        assertGt(debtAfter, debtBefore);
    }

    function testLiquidationWorksAfterPriceDrop() public {
        _depositSymbat(1000 ether);

        vm.prank(symbat);
        pool.borrow(700 ether);

        pool.setCollateralPrice(8e17); 

        uint256 hf = pool.healthFactor(symbat);
        assertLt(hf, 1e18);

        uint256 aminaCollateralBefore = collateralToken.balanceOf(amina);

        vm.prank(amina);
        pool.liquidate(symbat, 300 ether);

        uint256 aminaCollateralAfter = collateralToken.balanceOf(amina);
        assertGt(aminaCollateralAfter, aminaCollateralBefore);
    }

    function testLiquidationRevertsForHealthyPosition() public {
        _depositSymbat(1000 ether);

        vm.prank(symbat);
        pool.borrow(500 ether);

        vm.prank(amina);
        vm.expectRevert(LendingPool.HealthyPosition.selector);
        pool.liquidate(symbat, 100 ether);
    }

    function testHealthFactorGreaterThanOneForSafePosition() public {
        _depositSymbat(1000 ether);

        vm.prank(symbat);
        pool.borrow(500 ether);

        uint256 hf = pool.healthFactor(symbat);
        assertGt(hf, 1e18);
    }

    function testHealthFactorMaxWhenNoDebt() public {
        _depositSymbat(1000 ether);

        uint256 hf = pool.healthFactor(symbat);
        assertEq(hf, type(uint256).max);
    }
}