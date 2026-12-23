// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {console2 as console} from "forge-std/console2.sol";
import {Test} from "forge-std/Test.sol";
import {IUniswapV2Pair} from "v2-core/interfaces/IUniswapV2Pair.sol";
import {IUniswapV2Factory} from "v2-core/interfaces/IUniswapV2Factory.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

// Mục 12.4 và 12.5: thao túng giá tức thời, nguồn giá trung bình theo thời gian (TWAP), và kẹp lệnh
// (sandwich) trên Uniswap v2. Mọi thao tác chạy trên chuỗi cục bộ.
// Chạy từ thư mục code: forge test --match-path 'ch12/ThaoTung.t.sol' -vv
contract ThaoTungTest is Test {
    uint256 constant E18 = 1e18;
    IUniswapV2Pair pair;
    TokenThu t0;
    TokenThu t1;

    function setUp() public {
        vm.warp(1_800_000_000);
        string memory json = vm.readFile("thuvien/v2/ban-dung/UniswapV2Factory.json");
        bytes memory ma = abi.encodePacked(vm.parseBytes(string.concat("0x", vm.parseJsonString(json, ".evm.bytecode.object"))), abi.encode(address(0)));
        address a;
        assembly {
            a := create(0, add(ma, 0x20), mload(ma))
        }
        TokenThu x = new TokenThu("A", "A");
        TokenThu y = new TokenThu("B", "B");
        (t0, t1) = address(x) < address(y) ? (x, y) : (y, x);
        pair = IUniswapV2Pair(IUniswapV2Factory(a).createPair(address(t0), address(t1)));
        t0.duc(address(pair), 1000 * E18);
        t1.duc(address(pair), 1000 * E18); // giá đầu: 1 B cho 1 A
        pair.mint(address(this));
    }

    // đổi vào token0 (trả thẳng), nhận token1
    function _doi0(uint256 vao, address nguoiNhan) internal returns (uint256 ra) {
        (uint112 r0, uint112 r1,) = pair.getReserves();
        ra = (vao * 997 * r1) / (uint256(r0) * 1000 + vao * 997);
        t0.duc(address(pair), vao);
        pair.swap(0, ra, nguoiNhan, "");
    }

    function _doi1(uint256 vao, address nguoiNhan) internal returns (uint256 ra) {
        (uint112 r0, uint112 r1,) = pair.getReserves();
        ra = (vao * 997 * r0) / (uint256(r1) * 1000 + vao * 997);
        t1.duc(address(pair), vao);
        pair.swap(ra, 0, nguoiNhan, "");
    }

    function _giaTucThoi() internal view returns (uint256) {
        (uint112 r0, uint112 r1,) = pair.getReserves();
        return uint256(r1) * E18 / r0; // B cho 1 A
    }

    // Mục 12.4: giá tức thời đọc từ dự trữ đổi được rất nhiều trong một giao dịch
    function test_GiaTucThoi() public {
        console.log("GIA_TUC_THOI");
        console.log("gia_dau", _giaTucThoi());
        _doi0(1000 * E18, address(this)); // đổi 1000 A: gấp đôi dự trữ A
        console.log("gia_sau_khi_doi_1000_A", _giaTucThoi());
        // một hợp đồng đọc giá tức thời làm nguồn giá sẽ thấy giá này
    }

    // Mục 12.4: TWAP qua price0CumulativeLast chỉ tích lũy theo thời gian; đổi rồi đảo ngay trong một khối
    // gần như không dời trung bình, vì chưa có thời gian trôi qua ở mức giá bị dời.
    function test_TWAP() public {
        console.log("TWAP");
        uint256 c0 = pair.price0CumulativeLast();
        // 100 giây ở giá 1, sau đó sync để tích lũy
        vm.warp(block.timestamp + 100);
        pair.sync();
        uint256 c1 = pair.price0CumulativeLast();
        console.log("tich_luy_sau_100s_gia_1", (c1 - c0) >> 112); // ~100
        // đẩy giá A lên rồi đảo lại, tất cả trong cùng một khối (không để thời gian trôi)
        uint256 muaA = _doi1(3000 * E18, address(this));
        pair.sync();
        uint256 c2 = pair.price0CumulativeLast();
        console.log("tich_luy_day_gia_roi_dao_cung_khoi", (c2 - c1) >> 112); // 0: timeElapsed = 0
        _doi0(muaA, address(this)); // trả A lại pool, giá về gần 1
        // đẩy giá A lên và để 10 giây trôi qua trước khi tích lũy
        _doi1(3000 * E18, address(this));
        vm.warp(block.timestamp + 10);
        pair.sync();
        uint256 c3 = pair.price0CumulativeLast();
        console.log("tich_luy_sau_10s_o_gia_cao", (c3 - c2) >> 112);
    }

    function _soDuA() internal view returns (uint256) {
        return t0.balanceOf(address(this));
    }

    // Mục 12.5: kẹp một lệnh của nạn nhân. Kẻ kẹp mua trước, nạn nhân mua ở giá xấu hơn, kẻ kẹp bán lại.
    function test_Sandwich() public {
        console.log("SANDWICH");
        address keKep = address(0xBAD);
        address nanNhan = address(0xC0FFEE);
        // nạn nhân dự định đổi 100 A, nếu không bị kẹp nhận:
        (uint112 r0, uint112 r1,) = pair.getReserves();
        uint256 raKhongKep = (100 * E18 * 997 * r1) / (uint256(r0) * 1000 + 100 * E18 * 997);
        console.log("nan_nhan_nhan_neu_khong_bi_kep", raKhongKep);
        // 1. kẻ kẹp đổi trước 500 A
        uint256 kepNhan = _doi0(500 * E18, keKep);
        console.log("ke_kep_mua_500_A_nhan_B", kepNhan);
        // 2. nạn nhân đổi 100 A ở giá đã xấu đi
        uint256 raBiKep = _doi0(100 * E18, nanNhan);
        console.log("nan_nhan_thuc_nhan", raBiKep);
        console.log("nan_nhan_mat_vi_bi_kep", raKhongKep - raBiKep);
        // 3. kẻ kẹp bán lại toàn bộ B vừa mua
        uint256 kepThuHoi = _doi1(kepNhan, keKep);
        console.log("ke_kep_ban_lai_B_nhan_A", kepThuHoi);
        console.log("ke_kep_lai_A", int256(kepThuHoi) - int256(500 * E18));
    }
}
