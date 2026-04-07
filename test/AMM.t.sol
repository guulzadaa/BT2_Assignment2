// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MockERC20} from "../src/MockERC20.sol";
import {AMM} from "../src/AMM.sol";
import {LPToken} from "../src/LPToken.sol";

contract AMMTest is Test {
    MockERC20 tokenA;
    MockERC20 tokenB;
    AMM amm;
    LPToken lpToken;

    address alice = address(0x1);
    address bob = address(0x2);

    function setUp() public {
        tokenA = new MockERC20("Token A", "TKA");
        tokenB = new MockERC20("Token B", "TKB");
        amm = new AMM(address(tokenA), address(tokenB));
        lpToken = amm.lpToken();

        tokenA.mint(alice, 1_000_000 ether);
        tokenB.mint(alice, 1_000_000 ether);
        tokenA.mint(bob, 1_000_000 ether);
        tokenB.mint(bob, 1_000_000 ether);

        vm.prank(alice);
        tokenA.approve(address(amm), type(uint256).max);
        vm.prank(alice);
        tokenB.approve(address(amm), type(uint256).max);

        vm.prank(bob);
        tokenA.approve(address(amm), type(uint256).max);
        vm.prank(bob);
        tokenB.approve(address(amm), type(uint256).max);
    }

    function _addInitialLiquidity() internal {
        vm.prank(alice);
        amm.addLiquidity(1000 ether, 1000 ether);
    }

    function testAddLiquidityFirstProvider() public {
        vm.prank(alice);
        uint256 lpMinted = amm.addLiquidity(1000 ether, 1000 ether);

        assertGt(lpMinted, 0);
        assertEq(amm.reserveA(), 1000 ether);
        assertEq(amm.reserveB(), 1000 ether);
        assertEq(lpToken.balanceOf(alice), lpMinted);
    }

    function testAddLiquiditySubsequentProvider() public {
        _addInitialLiquidity();

        vm.prank(bob);
        uint256 lpMinted = amm.addLiquidity(500 ether, 500 ether);

        assertGt(lpMinted, 0);
        assertEq(amm.reserveA(), 1500 ether);
        assertEq(amm.reserveB(), 1500 ether);
    }

    function testAddLiquidityRevertsOnZeroAmounts() public {
        vm.prank(alice);
        vm.expectRevert(AMM.ZeroAmount.selector);
        amm.addLiquidity(0, 100 ether);
    }

    function testAddLiquidityRevertsOnInvalidRatio() public {
        _addInitialLiquidity();

        vm.prank(bob);
        vm.expectRevert(AMM.InvalidRatio.selector);
        amm.addLiquidity(500 ether, 400 ether);
    }

    function testRemoveLiquidityPartial() public {
        vm.prank(alice);
        uint256 lpMinted = amm.addLiquidity(1000 ether, 1000 ether);

        vm.prank(alice);
        (uint256 amountAOut, uint256 amountBOut) = amm.removeLiquidity(lpMinted / 2);

        assertEq(amountAOut, 500 ether);
        assertEq(amountBOut, 500 ether);
        assertEq(amm.reserveA(), 500 ether);
        assertEq(amm.reserveB(), 500 ether);
    }

    function testRemoveLiquidityFull() public {
        vm.prank(alice);
        uint256 lpMinted = amm.addLiquidity(1000 ether, 1000 ether);

        vm.prank(alice);
        (uint256 amountAOut, uint256 amountBOut) = amm.removeLiquidity(lpMinted);

        assertEq(amountAOut, 1000 ether);
        assertEq(amountBOut, 1000 ether);
        assertEq(amm.reserveA(), 0);
        assertEq(amm.reserveB(), 0);
    }

    function testRemoveLiquidityRevertsOnZeroLp() public {
        _addInitialLiquidity();

        vm.prank(alice);
        vm.expectRevert(AMM.ZeroAmount.selector);
        amm.removeLiquidity(0);
    }

    function testSwapTokenAToTokenB() public {
        _addInitialLiquidity();

        vm.prank(bob);
        uint256 amountOut = amm.swap(address(tokenA), 100 ether, 1);

        assertGt(amountOut, 0);
        assertEq(tokenB.balanceOf(bob), 1_000_000 ether + amountOut);
    }

    function testSwapTokenBToTokenA() public {
        _addInitialLiquidity();

        vm.prank(bob);
        uint256 amountOut = amm.swap(address(tokenB), 100 ether, 1);

        assertGt(amountOut, 0);
        assertEq(tokenA.balanceOf(bob), 1_000_000 ether + amountOut);
    }

    function testGetAmountOutRevertsForInvalidToken() public {
        _addInitialLiquidity();

        vm.expectRevert(AMM.InvalidToken.selector);
        amm.getAmountOut(address(0x999), 100 ether);
    }

    function testSwapRevertsOnSlippageProtection() public {
        _addInitialLiquidity();

        vm.prank(bob);
        vm.expectRevert(AMM.InsufficientOutputAmount.selector);
        amm.swap(address(tokenA), 100 ether, 1000 ether);
    }

    function testSwapRevertsOnZeroAmount() public {
        _addInitialLiquidity();

        vm.prank(bob);
        vm.expectRevert(AMM.ZeroAmount.selector);
        amm.swap(address(tokenA), 0, 1);
    }

    function testKIncreasesOrStaysAfterSwap() public {
        _addInitialLiquidity();

        uint256 kBefore = amm.reserveA() * amm.reserveB();

        vm.prank(bob);
        amm.swap(address(tokenA), 100 ether, 1);

        uint256 kAfter = amm.reserveA() * amm.reserveB();

        assertGe(kAfter, kBefore);
    }

    function testLargeSwapCausesHighPriceImpact() public {
        _addInitialLiquidity();

        uint256 smallOut = amm.getAmountOut(address(tokenA), 10 ether);
        uint256 largeOut = amm.getAmountOut(address(tokenA), 500 ether);

        assertLt(largeOut / 500, smallOut / 10);
    }

    function testSingleSidedLiquidityFails() public {
        _addInitialLiquidity();

        vm.prank(bob);
        vm.expectRevert(AMM.ZeroAmount.selector);
        amm.addLiquidity(100 ether, 0);
    }

    function testGetAmountOutReturnsPositiveValue() public {
        _addInitialLiquidity();

        uint256 amountOut = amm.getAmountOut(address(tokenA), 100 ether);
        assertGt(amountOut, 0);
    }

    function testFuzzSwapAmountOut(uint256 amountIn) public {
        _addInitialLiquidity();

        amountIn = bound(amountIn, 1 ether, 100 ether);

        vm.prank(bob);
        uint256 amountOut = amm.swap(address(tokenA), amountIn, 1);

        assertGt(amountOut, 0);
    }
}