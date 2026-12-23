// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";
import {Currency} from "v4-core/types/Currency.sol";
import {V4Router} from "v4-periphery/V4Router.sol";
import {ReentrancyLock} from "v4-periphery/base/ReentrancyLock.sol";

interface ITokenKeo {
    function transferFrom(address from, address to, uint256 value) external returns (bool);
}

/// Router tối thiểu của sách: phần cụ thể nhỏ nhất cần thêm để dùng được hợp đồng trừu tượng V4Router
/// của v4-periphery. V4Router để lại hai hàm cho hợp đồng con: ai là người gọi (msgSender) và thu token
/// của người trả bằng cách nào (_pay). Ở đây người gọi là địa chỉ đã gọi thucThi, và token được thu
/// bằng transferFrom thông thường (người dùng approve cho router). Trên mainnet, vai này thuộc về
/// Universal Router (chương 10), thu token qua Permit2. Chưa qua kiểm toán: chỉ dùng trên chuỗi thử.
contract RouterToiThieu is V4Router, ReentrancyLock {
    constructor(IPoolManager _poolManager) V4Router(_poolManager) {}

    /// unlockData = abi.encode(bytes actions, bytes[] params)
    function thucThi(bytes calldata unlockData) external payable isNotLocked {
        _executeActions(unlockData);
    }

    function msgSender() public view override returns (address) {
        return _getLocker();
    }

    function _pay(Currency token, address payer, uint256 amount) internal override {
        if (payer == address(this)) {
            token.transfer(address(poolManager), amount);
        } else {
            ITokenKeo(Currency.unwrap(token)).transferFrom(payer, address(poolManager), amount);
        }
    }

    receive() external payable {}
}
