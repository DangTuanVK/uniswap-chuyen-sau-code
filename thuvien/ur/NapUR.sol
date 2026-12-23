// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

// Kéo UniversalRouter vào bản dựng của sách với thiết lập của kho gốc (via_ir, 44.444.444 lượt tối ưu,
// EVM cancun). Các phép thử triển khai hợp đồng bằng deployCode("UniversalRouter.sol:UniversalRouter").
import {UniversalRouter} from "universal-router/UniversalRouter.sol";
import {WETH} from "solmate/src/tokens/WETH.sol";
