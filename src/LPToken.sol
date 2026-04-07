// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract LPToken is ERC20 {
    address public amm;

    error NotAMM();

    constructor() ERC20("LP Token", "LPT") {
        amm = msg.sender;
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != amm) revert NotAMM();
        _mint(to, amount);
    }

    function burn(address from, uint256 amount) external {
        if (msg.sender != amm) revert NotAMM();
        _burn(from, amount);
    }
}

