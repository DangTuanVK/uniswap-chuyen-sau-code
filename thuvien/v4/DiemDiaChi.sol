// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {VanityAddressLib} from "v4-periphery/libraries/VanityAddressLib.sol";

// Lớp vỏ gọi thư viện chấm điểm địa chỉ của v4-periphery (dùng trong cuộc thi tìm địa chỉ cho PoolManager).
contract DiemDiaChi {
    function diem(address a) external pure returns (uint256) {
        return VanityAddressLib.score(a);
    }
}
