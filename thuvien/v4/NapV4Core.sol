// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.26;

// Tệp này chỉ để Foundry biên dịch PoolManager của v4-core nguyên bản, với thiết lập của kho
// (foundry.toml của v4-core: Solidity 0.8.26, EVM cancun, via_ir, 44.444.444 lượt tối ưu).
//
// Tiền tố "v4-core/" do Foundry tự dò trong ../code-uniswap. Không khai báo remapping tương đối cho
// tiền tố này trong foundry.toml: khi đó PoolManager.sol mang hai tên nguồn khác nhau và trình biên
// dịch báo lỗi 2449 ở IPoolManager.
import "v4-core/PoolManager.sol";
