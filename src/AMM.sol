// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {LPToken} from "./LPToken.sol";

contract AMM {
    IERC20 public immutable tokenA;
    IERC20 public immutable tokenB;
    LPToken public immutable lpToken;
    uint256 public reserveA;
    uint256 public reserveB;
    error InvalidToken();
    error ZeroAmount();
    error InsufficientLiquidityMinted();
    error InsufficientLiquidityBurned();
    error InsufficientOutputAmount();
    error InsufficientLiquidity();
    error InvalidRatio();
    event LiquidityAdded(
        address indexed provider,
        uint256 amountA,
        uint256 amountB,
        uint256 lpMinted
    );

    event LiquidityRemoved(
        address indexed provider,
        uint256 amountA,
        uint256 amountB,
        uint256 lpBurned
    );

    event Swap(
        address indexed user,
        address indexed tokenIn,
        uint256 amountIn,
        address indexed tokenOut,
        uint256 amountOut
    );

    constructor(address _tokenA, address _tokenB) {
        require(_tokenA != _tokenB, "IDENTICAL_TOKENS");
        tokenA = IERC20(_tokenA);
        tokenB = IERC20(_tokenB);
        lpToken = new LPToken();
    }

    function addLiquidity(uint256 amountAIn, uint256 amountBIn) external returns (uint256 lpMinted) {
        if (amountAIn == 0 || amountBIn == 0) revert ZeroAmount();
        uint256 totalSupply = lpToken.totalSupply();
        if (totalSupply == 0) {
            lpMinted = Math.sqrt(amountAIn * amountBIn);
            if (lpMinted == 0) revert InsufficientLiquidityMinted();
        } else {
            if (reserveA * amountBIn != reserveB * amountAIn) revert InvalidRatio();
            uint256 lpFromA = (amountAIn * totalSupply) / reserveA;
            uint256 lpFromB = (amountBIn * totalSupply) / reserveB;
            lpMinted = lpFromA < lpFromB ? lpFromA : lpFromB;
            if (lpMinted == 0) revert InsufficientLiquidityMinted();
        }

        bool okA = tokenA.transferFrom(msg.sender, address(this), amountAIn);
        bool okB = tokenB.transferFrom(msg.sender, address(this), amountBIn);
        require(okA && okB, "TRANSFER_FAILED");
        reserveA += amountAIn;
        reserveB += amountBIn;
        lpToken.mint(msg.sender, lpMinted);
        emit LiquidityAdded(msg.sender, amountAIn, amountBIn, lpMinted);
    }

    function removeLiquidity(uint256 lpAmount) external returns (uint256 amountAOut, uint256 amountBOut) {
        if (lpAmount == 0) revert ZeroAmount();
        uint256 totalSupply = lpToken.totalSupply();
        if (totalSupply == 0) revert InsufficientLiquidity();
        amountAOut = (lpAmount * reserveA) / totalSupply;
        amountBOut = (lpAmount * reserveB) / totalSupply;
        if (amountAOut == 0 || amountBOut == 0) revert InsufficientLiquidityBurned();
        lpToken.burn(msg.sender, lpAmount);
        reserveA -= amountAOut;
        reserveB -= amountBOut;
        bool okA = tokenA.transfer(msg.sender, amountAOut);
        bool okB = tokenB.transfer(msg.sender, amountBOut);
        require(okA && okB, "TRANSFER_FAILED");
        emit LiquidityRemoved(msg.sender, amountAOut, amountBOut, lpAmount);
    }

    function getAmountOut(address tokenIn, uint256 amountIn) public view returns (uint256 amountOut) {
        if (amountIn == 0) revert ZeroAmount();
        bool isTokenAIn = tokenIn == address(tokenA);
        bool isTokenBIn = tokenIn == address(tokenB);
        if (!isTokenAIn && !isTokenBIn) revert InvalidToken();
        uint256 reserveIn = isTokenAIn ? reserveA : reserveB;
        uint256 reserveOut = isTokenAIn ? reserveB : reserveA;
        if (reserveIn == 0 || reserveOut == 0) revert InsufficientLiquidity();
        uint256 amountInWithFee = amountIn * 997;
        uint256 numerator = amountInWithFee * reserveOut;
        uint256 denominator = (reserveIn * 1000) + amountInWithFee;
        amountOut = numerator / denominator;
    }

    function swap(address tokenIn, uint256 amountIn, uint256 minAmountOut) external returns (uint256 amountOut) {
        if (amountIn == 0) revert ZeroAmount();
        bool isTokenAIn = tokenIn == address(tokenA);
        bool isTokenBIn = tokenIn == address(tokenB);
        if (!isTokenAIn && !isTokenBIn) revert InvalidToken();
        IERC20 inToken = isTokenAIn ? tokenA : tokenB;
        IERC20 outToken = isTokenAIn ? tokenB : tokenA;
        amountOut = getAmountOut(tokenIn, amountIn);
        if (amountOut < minAmountOut) revert InsufficientOutputAmount();
        bool okIn = inToken.transferFrom(msg.sender, address(this), amountIn);
        require(okIn, "TRANSFER_IN_FAILED");
        bool okOut = outToken.transfer(msg.sender, amountOut);
        require(okOut, "TRANSFER_OUT_FAILED");
        if (isTokenAIn) {
            reserveA += amountIn;
            reserveB -= amountOut;
            emit Swap(msg.sender, address(tokenA), amountIn, address(tokenB), amountOut);
        } else {
            reserveB += amountIn;
            reserveA -= amountOut;
            emit Swap(msg.sender, address(tokenB), amountIn, address(tokenA), amountOut);
        }
    }

    function getK() external view returns (uint256) {
        return reserveA * reserveB;
    }
}