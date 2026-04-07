// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MyToken} from "../../src/MyToken.sol";

contract TokenHandler is Test {
    MyToken public token;
    address[] public users;
    constructor(MyToken _token) {
        token = _token;
        users.push(address(0x1));
        users.push(address(0x2));
        users.push(address(0x3));
        users.push(address(0x4));
    }

    function transferRandom(uint256 fromIndex, uint256 toIndex, uint256 amount) public {
        fromIndex = bound(fromIndex, 0, users.length - 1);
        toIndex = bound(toIndex, 0, users.length - 1);
        address from = users[fromIndex];
        address to = users[toIndex];
        if (from == to) return;
        uint256 balance = token.balanceOf(from);
        if (balance == 0) return;
        amount = bound(amount, 1, balance);
        vm.prank(from);
        bool success = token.transfer(to, amount);
        assertTrue(success);
    }

    function getUsersLength() external view returns (uint256) {
        return users.length;
    }

    function getUser(uint256 index) external view returns (address) {
        return users[index];
    }
}