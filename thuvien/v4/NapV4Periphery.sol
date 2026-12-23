// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

// Tệp này chỉ để Foundry biên dịch nguyên bản các hợp đồng của v4-periphery dùng 44.444.444 lượt tối
// ưu (thiết lập mặc định của kho): V4Quoter, StateView và một router tối thiểu của kho thử.
// PositionManager biên dịch riêng ở thuvien/v4posm/ với 30.000 lượt, như foundry.toml của kho.
import "v4-periphery/lens/V4Quoter.sol";
import "v4-periphery/lens/StateView.sol";
