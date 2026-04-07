// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract LendingPool {
    IERC20 public immutable collateralToken;
    IERC20 public immutable borrowToken;

    uint256 public constant LTV = 75;
    uint256 public constant LIQUIDATION_BONUS = 5;
    uint256 public constant PRECISION = 1e18;
    uint256 public interestRatePerSecond = 3170979198;
    uint256 public collateralPrice = 1e18;

    address public owner;

    struct Position {
        uint256 collateralAmount;
        uint256 borrowedAmount; 
        uint256 lastUpdateTimestamp; 
    }

    mapping(address => Position) public positions;

    error ZeroAmount();
    error ExceedsLTV();
    error InsufficientCollateral();
    error OutstandingDebt();
    error HealthyPosition();
    error NothingToRepay();
    error NoDebt();
    error NotOwner();

    event Deposited(address indexed user, uint256 amount);
    event Borrowed(address indexed user, uint256 amount);
    event Repaid(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event Liquidated(address indexed liquidator, address indexed user, uint256 repaidAmount, uint256 collateralSeized);
    event CollateralPriceUpdated(uint256 newPrice);

    constructor(address _collateralToken, address _borrowToken) {
        collateralToken = IERC20(_collateralToken);
        borrowToken = IERC20(_borrowToken);
        owner = msg.sender;
    }

    function deposit(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();

        _accrueInterest(msg.sender);

        positions[msg.sender].collateralAmount += amount;

        bool ok = collateralToken.transferFrom(msg.sender, address(this), amount);
        require(ok, "COLLATERAL_TRANSFER_FAILED");

        emit Deposited(msg.sender, amount);
    }

    function borrow(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();

        _accrueInterest(msg.sender);

        Position storage position = positions[msg.sender];
        uint256 newDebt = position.borrowedAmount + amount;

        if (newDebt > _maxBorrowable(position.collateralAmount)) revert ExceedsLTV();

        position.borrowedAmount = newDebt;

        bool ok = borrowToken.transfer(msg.sender, amount);
        require(ok, "BORROW_TRANSFER_FAILED");

        emit Borrowed(msg.sender, amount);
    }

    function repay(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();

        _accrueInterest(msg.sender);

        Position storage position = positions[msg.sender];
        if (position.borrowedAmount == 0) revert NothingToRepay();

        uint256 repayAmount = amount > position.borrowedAmount ? position.borrowedAmount : amount;

        position.borrowedAmount -= repayAmount;

        bool ok = borrowToken.transferFrom(msg.sender, address(this), repayAmount);
        require(ok, "REPAY_TRANSFER_FAILED");

        emit Repaid(msg.sender, repayAmount);
    }

    function withdraw(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();

        _accrueInterest(msg.sender);

        Position storage position = positions[msg.sender];
        if (amount > position.collateralAmount) revert InsufficientCollateral();

        uint256 newCollateral = position.collateralAmount - amount;

        if (position.borrowedAmount > 0) {
            uint256 maxBorrowAfterWithdraw = _maxBorrowable(newCollateral);
            if (position.borrowedAmount >= maxBorrowAfterWithdraw) revert OutstandingDebt();
        }

        position.collateralAmount = newCollateral;

        bool ok = collateralToken.transfer(msg.sender, amount);
        require(ok, "WITHDRAW_TRANSFER_FAILED");

        emit Withdrawn(msg.sender, amount);
    }

    function liquidate(address user, uint256 repayAmount) external {
        if (repayAmount == 0) revert ZeroAmount();

        _accrueInterest(user);

        Position storage position = positions[user];

        if (position.borrowedAmount == 0) revert NoDebt();
        if (healthFactor(user) >= PRECISION) revert HealthyPosition();

        uint256 actualRepay = repayAmount > position.borrowedAmount ? position.borrowedAmount : repayAmount;

        bool ok = borrowToken.transferFrom(msg.sender, address(this), actualRepay);
        require(ok, "LIQUIDATION_REPAY_FAILED");

        uint256 collateralEquivalent = (actualRepay * PRECISION) / collateralPrice;
        uint256 bonus = (collateralEquivalent * LIQUIDATION_BONUS) / 100;
        uint256 collateralToSeize = collateralEquivalent + bonus;

        if (collateralToSeize > position.collateralAmount) {
            collateralToSeize = position.collateralAmount;
        }

        position.borrowedAmount -= actualRepay;
        position.collateralAmount -= collateralToSeize;

        bool transferOk = collateralToken.transfer(msg.sender, collateralToSeize);
        require(transferOk, "LIQUIDATION_TRANSFER_FAILED");

        emit Liquidated(msg.sender, user, actualRepay, collateralToSeize);
    }

    function healthFactor(address user) public view returns (uint256) {
        Position memory position = positions[user];

        uint256 debt = currentDebt(user);
        if (debt == 0) return type(uint256).max;

        uint256 collateralValue = (position.collateralAmount * collateralPrice) / PRECISION;
        uint256 liquidationThresholdValue = (collateralValue * LTV) / 100;

        return (liquidationThresholdValue * PRECISION) / debt;
    }

    function currentDebt(address user) public view returns (uint256) {
        Position memory position = positions[user];
        if (position.borrowedAmount == 0) return 0;

        uint256 elapsed = block.timestamp - position.lastUpdateTimestamp;
        uint256 interest = (position.borrowedAmount * interestRatePerSecond * elapsed) / PRECISION;

        return position.borrowedAmount + interest;
    }

    function getPosition(address user)
        external
        view
        returns (uint256 collateralAmount, uint256 borrowedAmount, uint256 currentDebtAmount, uint256 hf)
    {
        Position memory position = positions[user];
        collateralAmount = position.collateralAmount;
        borrowedAmount = position.borrowedAmount;
        currentDebtAmount = currentDebt(user);
        hf = healthFactor(user);
    }

    function setCollateralPrice(uint256 newPrice) external {
        if (msg.sender != owner) revert NotOwner();
        collateralPrice = newPrice;
        emit CollateralPriceUpdated(newPrice);
    }

    function _accrueInterest(address user) internal {
        Position storage position = positions[user];

        if (position.borrowedAmount > 0) {
            uint256 elapsed = block.timestamp - position.lastUpdateTimestamp;
            uint256 interest = (position.borrowedAmount * interestRatePerSecond * elapsed) / PRECISION;
            position.borrowedAmount += interest;
        }

        position.lastUpdateTimestamp = block.timestamp;
    }

    function _maxBorrowable(uint256 collateralAmount) internal view returns (uint256) {
        uint256 collateralValue = (collateralAmount * collateralPrice) / PRECISION;
        return (collateralValue * LTV) / 100;
    }
}