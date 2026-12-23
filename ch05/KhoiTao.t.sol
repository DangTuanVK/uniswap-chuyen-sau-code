// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {console2 as console} from "forge-std/console2.sol";
import {IUniswapV3Pool} from "v3-core/interfaces/IUniswapV3Pool.sol";
import {DungV3} from "../thuvien/v3/DungV3.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

interface IKhoiTaoPool {
    function createAndInitializePoolIfNecessary(address token0, address token1, uint24 fee, uint160 sqrtPriceX96)
        external
        payable
        returns (address pool);
}

// Mục 5.3.9: hàm createAndInitializePoolIfNecessary của PoolInitializer, hợp đồng cha của NonfungiblePositionManager.
// Chạy từ thư mục code: forge test --match-path 'ch05/KhoiTao.t.sol' -vv
contract KhoiTaoTest is DungV3 {
    function _gia(address pool) internal view returns (uint160 s) {
        (s,,,,,,) = IUniswapV3Pool(pool).slot0();
    }

    function test_KhoiTaoNeuCan() public {
        _dungV3();
        IKhoiTaoPool ql = IKhoiTaoPool(
            deployCode("NonfungiblePositionManager.sol:NonfungiblePositionManager", abi.encode(address(nhaMayV3), wethV3, address(0)))
        );
        TokenThu x = new TokenThu("Token A", "A");
        TokenThu y = new TokenThu("Token B", "B");
        (address t0, address t1) = address(x) < address(y) ? (address(x), address(y)) : (address(y), address(x));
        console.log("KHOI_TAO_NEU_CAN");
        // 1) pool chưa có: tạo và khởi tạo giá
        address p1 = ql.createAndInitializePoolIfNecessary(t0, t1, 500, 2 * Q96);
        console.log("lan_1_pool_khop_nha_may", p1 == nhaMayV3.getPool(t0, t1, 500));
        console.log("lan_1_gia_la_2_nhan_Q96", _gia(p1) == 2 * Q96);
        // 2) pool đã có và đã có giá: không làm gì, giá cũ giữ nguyên dù tham số giá khác
        address p2 = ql.createAndInitializePoolIfNecessary(t0, t1, 500, Q96);
        console.log("lan_2_cung_dia_chi", p2 == p1);
        console.log("lan_2_gia_giu_nguyen", _gia(p2) == 2 * Q96);
        // 3) pool đã được tạo ở nhà máy nhưng chưa có giá: hàm chỉ khởi tạo giá
        address p3 = nhaMayV3.createPool(t0, t1, 10000);
        console.log("pool_chua_co_gia", _gia(p3) == 0);
        address p4 = ql.createAndInitializePoolIfNecessary(t0, t1, 10000, 3 * Q96);
        console.log("lan_3_cung_dia_chi", p4 == p3);
        console.log("lan_3_gia_la_3_nhan_Q96", _gia(p3) == 3 * Q96);
        // 4) thứ tự token sai: hủy
        vm.expectRevert();
        ql.createAndInitializePoolIfNecessary(t1, t0, 3000, Q96);
        console.log("token_sai_thu_tu bi_huy");
    }
}
