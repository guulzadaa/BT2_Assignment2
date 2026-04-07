// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {MyToken} from "../src/MyToken.sol";
import {TokenHandler} from "./handlers/TokenHandler.sol";

contract MyTokenInvariantTest is StdInvariant, Test {
    MyToken token;
    TokenHandler handler;
    address user1 = address(0x1);
    address user2 = address(0x2);
    address user3 = address(0x3);
    address user4 = address(0x4);

    function setUp() public {
        token = new MyToken();
        token.mint(user1, 1000 ether);
        token.mint(user2, 1000 ether);
        token.mint(user3, 1000 ether);
        token.mint(user4, 1000 ether);
        handler = new TokenHandler(token);
        targetContract(address(handler));
    }

    function invariant_TotalSupplyNeverChangesAfterTransfers() public view {
        assertEq(token.totalSupply(), 4000 ether);
    }

    function invariant_NoUserBalanceExceedsTotalSupply() public view {
        assertLe(token.balanceOf(user1), token.totalSupply());
        assertLe(token.balanceOf(user2), token.totalSupply());
        assertLe(token.balanceOf(user3), token.totalSupply());
        assertLe(token.balanceOf(user4), token.totalSupply());
    }
}

