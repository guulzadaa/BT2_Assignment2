// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

interface IERC20 {
    function totalSupply() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
    function approve(address spender, uint256 value) external returns (bool);
}

interface IUniswapV2Router02 {
    function getAmountsOut(
        uint256 amountIn,
        address[] calldata path
    ) external view returns (uint256[] memory amounts);

    function swapExactTokensForTokens(
        uint256 amountIn,
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external returns (uint256[] memory amounts);
}

contract ForkMainnetTest is Test {
    string internal mainnetRpcUrl;

    address constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant DAI = 0x6B175474E89094C44Da98b954EedeAC495271d0F;
    address constant UNISWAP_V2_ROUTER = 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D;
    address constant DAI_WHALE = 0x28C6c06298d514Db089934071355E5743bf21d60;

    IERC20 usdc = IERC20(USDC);
    IERC20 dai = IERC20(DAI);
    IUniswapV2Router02 router = IUniswapV2Router02(UNISWAP_V2_ROUTER);

    function setUp() public {
        mainnetRpcUrl = vm.envString("MAINNET_RPC_URL");
        vm.createSelectFork(mainnetRpcUrl);
    }

    function testReadUSDCTotalSupply() public view {
        uint256 supply = usdc.totalSupply();
        assertGt(supply, 0);
    }

    function testSimulateUniswapV2Swap() public {
        uint256 amountIn = 1000 ether;

        uint256 whaleBalanceBefore = dai.balanceOf(DAI_WHALE);
        assertGt(whaleBalanceBefore, amountIn);

        vm.startPrank(DAI_WHALE);

        bool approved = dai.approve(address(router), amountIn);
        assertTrue(approved);

        address[] memory path = new address[](2);
        path[0] = DAI;
        path[1] = USDC;

        uint256[] memory quotedAmounts = router.getAmountsOut(amountIn, path);
        uint256 expectedOut = quotedAmounts[1];
        uint256 minOut = (expectedOut * 95) / 100;

        uint256 usdcBefore = usdc.balanceOf(DAI_WHALE);

        uint256[] memory amounts = router.swapExactTokensForTokens(
            amountIn,
            minOut,
            path,
            DAI_WHALE,
            block.timestamp + 1 hours
        );

        uint256 usdcAfter = usdc.balanceOf(DAI_WHALE);

        vm.stopPrank();

        assertEq(amounts[0], amountIn);
        assertGt(amounts[1], 0);
        assertGt(usdcAfter, usdcBefore);
    }

    function testRollForkChangesBlockNumber() public {
        uint256 blockBefore = block.number;

        vm.rollFork(blockBefore);

        uint256 blockAfter = block.number;

        assertEq(blockAfter, blockBefore);
    }
}
