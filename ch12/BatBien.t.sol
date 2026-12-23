// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {console2 as console} from "forge-std/console2.sol";
import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {IUniswapV2Pair} from "v2-core/interfaces/IUniswapV2Pair.sol";
import {IUniswapV2Factory} from "v2-core/interfaces/IUniswapV2Factory.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

// Người quấy: gọi swap, mint, burn với tham số ngẫu nhiên có giới hạn, luôn trả đủ token.
// Mỗi thao tác là một giao dịch hợp lệ; bộ invariant kiểm tích dự trữ không giảm sau mỗi thao tác.
contract NguoiQuay is Test {
    IUniswapV2Pair pair;
    TokenThu t0;
    TokenThu t1;
    uint256 public soLanDoi;

    constructor(IUniswapV2Pair _pair, TokenThu _t0, TokenThu _t1) {
        pair = _pair;
        t0 = _t0;
        t1 = _t1;
    }

    function doi(uint256 vao, bool chieu) external {
        (uint112 r0, uint112 r1,) = pair.getReserves();
        if (r0 < 1000 || r1 < 1000) return;
        vao = bound(vao, 1, chieu ? uint256(r0) / 2 : uint256(r1) / 2);
        (uint256 rVao, uint256 rRa) = chieu ? (uint256(r0), uint256(r1)) : (uint256(r1), uint256(r0));
        uint256 ra = (vao * 997 * rRa) / (rVao * 1000 + vao * 997);
        if (ra == 0) return;
        (chieu ? t0 : t1).duc(address(pair), vao);
        pair.swap(chieu ? 0 : ra, chieu ? ra : 0, address(this), "");
        soLanDoi++;
    }

    function nap(uint256 a0) external {
        (uint112 r0, uint112 r1,) = pair.getReserves();
        if (r0 == 0) return;
        a0 = bound(a0, 1000, 1e24);
        uint256 a1 = (a0 * r1) / r0;
        if (a1 == 0) return;
        t0.duc(address(pair), a0);
        t1.duc(address(pair), a1);
        pair.mint(address(this));
    }

    function rut(uint256 phan) external {
        uint256 lp = pair.balanceOf(address(this));
        if (lp < 2) return;
        phan = bound(phan, 1, lp / 2);
        pair.transfer(address(pair), phan);
        pair.burn(address(this));
    }
}

// Mục 12.1 và 12.9: bộ invariant cho Uniswap v2. Bất biến: tích dự trữ không giảm sau một lệnh đổi (phí
// khiến nó tăng). Chạy từ thư mục code: forge test --match-path 'ch12/BatBien.t.sol'
contract BatBienTest is StdInvariant, Test {
    uint256 constant E18 = 1e18;
    IUniswapV2Pair pair;
    TokenThu t0;
    TokenThu t1;
    NguoiQuay quay;
    uint256 giaTriMotLP; // r0*r1*1e12 / totalSupply^2, không được giảm

    function _capNhatMoc() internal view returns (uint256) {
        (uint112 r0, uint112 r1,) = pair.getReserves();
        uint256 lp = pair.totalSupply();
        return uint256(r0) * uint256(r1) * 1e12 / (lp * lp);
    }

    function setUp() public {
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
        t1.duc(address(pair), 4000 * E18);
        pair.mint(address(this));
        giaTriMotLP = _capNhatMoc();
        quay = new NguoiQuay(pair, t0, t1);
        targetContract(address(quay));
    }

    // Giá trị của một đơn vị LP, đo bằng tích dự trữ trên bình phương tổng cung LP, không bao giờ giảm:
    // lệnh đổi cộng phí vào pool (tăng), nạp và rút giữ nguyên tỉ lệ (tới sai số làm tròn có lợi cho pool).
    function invariant_GiaTriLPKhongGiam() public view {
        assertGe(_capNhatMoc(), giaTriMotLP, "gia tri mot LP giam");
    }

    // bất biến thật: mô phỏng chỉ lệnh đổi (không nạp/rút), k không giảm
    function test_ChiDoi_KKhongGiam() public {
        uint256 kTruoc;
        for (uint256 i = 0; i < 50; i++) {
            (uint112 r0, uint112 r1,) = pair.getReserves();
            kTruoc = uint256(r0) * r1;
            quay.doi(uint256(keccak256(abi.encode(i))) % (300 * E18) + 1, i % 2 == 0);
            (r0, r1,) = pair.getReserves();
            assertGe(uint256(r0) * r1, kTruoc, "k giam sau mot lenh doi");
        }
        console.log("CHI_DOI");
        console.log("so_lan_doi", quay.soLanDoi());
        console.log("gia_tri_mot_LP_cuoi_tren_dau_phan_nghin", _capNhatMoc() * 1000 / giaTriMotLP);
    }
}
