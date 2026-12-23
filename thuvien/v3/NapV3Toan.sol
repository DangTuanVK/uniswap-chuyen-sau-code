// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity =0.7.6;

// Tệp này chỉ để Foundry biên dịch các hợp đồng thử của v3-core, là lớp vỏ mỏng gọi thẳng
// các thư viện số học nguyên bản (TickMath, SqrtPriceMath, FullMath, LiquidityMath).
import "v3-core/test/TickMathTest.sol";
import "v3-core/test/SqrtPriceMathTest.sol";
import "v3-core/test/FullMathTest.sol";
import "v3-core/test/LiquidityMathTest.sol";
