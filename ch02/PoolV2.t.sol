// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {console2 as console} from "forge-std/console2.sol";
import {IUniswapV2Pair} from "v2-core/interfaces/IUniswapV2Pair.sol";
import {DungV2} from "../thuvien/v2/DungV2.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

// Ví dụ xuyên suốt của chương 2: pool có 1000 token A và 4000 token B (18 chữ số thập phân).
// Chạy: forge test --match-path 'ch02/PoolV2.t.sol' -vv
contract PoolV2Test is DungV2 {
    uint256 constant E18 = 1e18;
    TokenThu t0;
    TokenThu t1;
    IUniswapV2Pair pool;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        _dungV2();
        (t0, t1, pool) = _taoPool();
        vm.label(address(pool), "Pool");
        vm.label(address(router), "Router02");
        vm.label(address(t0), "TokenA");
        vm.label(address(t1), "TokenB");
        vm.label(alice, "Alice");
        vm.label(bob, "Bob");
    }

    function _duTru() internal view returns (uint256 r0, uint256 r1) {
        (uint112 a, uint112 b,) = pool.getReserves();
        (r0, r1) = (a, b);
    }

    // 2.7.1 Nạp thanh khoản lần đầu: căn bậc hai của tích, trừ MINIMUM_LIQUIDITY.
    function test_NapLanDau() public {
        uint256 lp = _nap(pool, t0, t1, 1000 * E18, 4000 * E18, alice);
        (uint256 r0, uint256 r1) = _duTru();
        console.log("NAP_LAN_DAU");
        console.log("du_tru_0", r0);
        console.log("du_tru_1", r1);
        console.log("lp_alice", lp);
        console.log("lp_khoa_o_dia_chi_0", pool.balanceOf(address(0)));
        console.log("tong_cung_lp", pool.totalSupply());
        assertEq(lp, 2000 * E18 - 1000);
        assertEq(pool.totalSupply(), 2000 * E18);
    }

    // 2.7.2 Swap 100 A lấy B, gọi thẳng pool. Lượng ra lớn nhất theo công thức có phí.
    function test_Swap100A() public {
        _nap(pool, t0, t1, 1000 * E18, 4000 * E18, alice);
        uint256 vao = 100 * E18;
        uint256 ra = (vao * 997 * 4000 * E18) / (1000 * E18 * 1000 + vao * 997);
        t0.duc(address(pool), vao); // người dùng chuyển A vào pool trước
        // xin thêm 1 đơn vị nhỏ nhất thì vi phạm bất biến
        vm.expectRevert(bytes("UniswapV2: K"));
        pool.swap(0, ra + 1, bob, "");
        pool.swap(0, ra, bob, "");
        (uint256 r0, uint256 r1) = _duTru();
        console.log("SWAP_100_A");
        console.log("luong_ra_B", ra);
        console.log("du_tru_0_sau", r0);
        console.log("du_tru_1_sau", r1);
        console.log("k_truoc", uint256(1000 * E18) * (4000 * E18) / E18 / E18);
        console.log("k_sau_x1e6", r0 * r1 / 1e30);
        assertEq(t1.balanceOf(bob), ra);
        assertGt(r0 * r1, uint256(1000 * E18) * (4000 * E18));
    }

    // Cùng lệnh swap trên số nhỏ (đơn vị nhỏ nhất) để thấy làm tròn.
    function test_SwapSoNho() public {
        _nap(pool, t0, t1, 1000, 4000, alice);
        t0.duc(address(pool), 100);
        vm.expectRevert(bytes("UniswapV2: K"));
        pool.swap(0, 363, bob, "");
        pool.swap(0, 362, bob, "");
        (uint256 r0, uint256 r1) = _duTru();
        console.log("SWAP_SO_NHO");
        console.log("lp_alice", pool.balanceOf(alice));
        console.log("du_tru_0_sau", r0);
        console.log("du_tru_1_sau", r1);
        console.log("k_sau", r0 * r1);
        assertEq(r0 * r1, 1100 * 3638);
    }

    // 2.6 Cùng lệnh swap, đi qua router (dùng cho mục "lần theo").
    function test_SwapQuaRouter() public {
        _nap(pool, t0, t1, 1000 * E18, 4000 * E18, alice);
        t0.duc(bob, 100 * E18);
        address[] memory duong = new address[](2);
        duong[0] = address(t0);
        duong[1] = address(t1);
        vm.startPrank(bob);
        t0.approve(address(router), type(uint256).max);
        uint256[] memory luong = router.swapExactTokensForTokens(100 * E18, 0, duong, bob, block.timestamp);
        vm.stopPrank();
        console.log("SWAP_QUA_ROUTER");
        console.log("luong_vao", luong[0]);
        console.log("luong_ra", luong[1]);
        assertEq(luong[1], t1.balanceOf(bob));
    }

    // 2.7.3 Phí ở lại pool: Alice rút sau một vòng swap đi và về.
    function test_PhiChoNguoiCungCap() public {
        uint256 lp = _nap(pool, t0, t1, 1000 * E18, 4000 * E18, alice);
        // Bob đổi 100 A lấy B, sau đó đổi toàn bộ B nhận được lấy lại A
        t0.duc(address(pool), 100 * E18);
        uint256 raB = (100 * E18 * 997 * 4000 * E18) / (1000 * E18 * 1000 + 100 * E18 * 997);
        pool.swap(0, raB, bob, "");
        (uint256 r0, uint256 r1) = _duTru();
        vm.prank(bob);
        t1.transfer(address(pool), raB);
        uint256 raA = (raB * 997 * r0) / (r1 * 1000 + raB * 997);
        pool.swap(raA, 0, bob, "");
        // Alice rút toàn bộ
        vm.prank(alice);
        pool.transfer(address(pool), lp);
        (uint256 a0, uint256 a1) = pool.burn(alice);
        console.log("PHI_CHO_NGUOI_CUNG_CAP");
        console.log("bob_nhan_lai_A", raA);
        console.log("bob_mat_A", 100 * E18 - raA);
        console.log("alice_rut_A", a0);
        console.log("alice_rut_B", a1);
        (r0, r1) = _duTru();
        console.log("con_lai_trong_pool_A", r0);
        console.log("con_lai_trong_pool_B", r1);
        assertGt(a0, 1000 * E18);
    }

    // 2.7.4 Phí giao thức: bật feeTo, sau đó một lần nạp nhỏ kích hoạt _mintFee.
    function test_PhiGiaoThuc() public {
        address kho = address(0x7EA5);
        vm.prank(NGUOI_DAT_PHI);
        nhaMay.setFeeTo(kho);
        _nap(pool, t0, t1, 1000 * E18, 4000 * E18, alice); // kLast được ghi vì feeOn
        uint256 kLast = pool.kLast();
        // một lệnh swap làm k tăng
        t0.duc(address(pool), 100 * E18);
        uint256 raB = (100 * E18 * 997 * 4000 * E18) / (1000 * E18 * 1000 + 100 * E18 * 997);
        pool.swap(0, raB, bob, "");
        (uint256 r0, uint256 r1) = _duTru();
        uint256 tongTruoc = pool.totalSupply();
        // lần nạp kế tiếp gọi _mintFee trước khi đúc cho người nạp
        _nap(pool, t0, t1, r0 / 1000, r1 / 1000, bob);
        uint256 lpKho = pool.balanceOf(kho);
        console.log("PHI_GIAO_THUC");
        console.log("kLast_x1e-36", kLast / 1e36);
        console.log("can_k_truoc", _can(kLast));
        console.log("can_k_sau", _can(r0 * r1));
        console.log("tong_cung_truoc", tongTruoc);
        console.log("lp_duc_cho_kho", lpKho);
        // phần của kho trong tổng cung ngay sau khi đúc phí
        console.log("ti_le_kho_x1e12", lpKho * 1e12 / (tongTruoc + lpKho));
        // mức tăng tương đối của can(k)
        console.log("tang_can_k_x1e12", (_can(r0 * r1) - _can(kLast)) * 1e12 / _can(r0 * r1));
        assertGt(lpKho, 0);
    }

    // 2.7.5 Flash swap: vay 500 B, trả lại bằng B trong cùng giao dịch.
    function test_FlashSwap() public {
        _nap(pool, t0, t1, 1000 * E18, 4000 * E18, alice);
        NguoiVay nv = new NguoiVay(pool, t1);
        uint256 vay = 500 * E18;
        uint256 phaiTra = vay * 1000 / 997 + 1;
        t1.duc(address(nv), phaiTra - vay); // người vay chỉ cần có sẵn phần phí
        nv.vay(vay, phaiTra);
        (uint256 r0, uint256 r1) = _duTru();
        console.log("FLASH_SWAP");
        console.log("vay_B", vay);
        console.log("phai_tra_B", phaiTra);
        console.log("phi_B", phaiTra - vay);
        console.log("so_du_trong_callback", nv.soDuKhiDuocGoi());
        console.log("du_tru_0_sau", r0);
        console.log("du_tru_1_sau", r1);
        // trả thiếu 1 đơn vị thì cả giao dịch bị hủy
        NguoiVay nv2 = new NguoiVay(pool, t1);
        t1.duc(address(nv2), phaiTra - vay);
        vm.expectRevert(bytes("UniswapV2: K"));
        nv2.vay(vay, phaiTra - 2);
    }

    // 2.7.6 Giá tích lũy và giá trung bình theo thời gian.
    function test_GiaTichLuy() public {
        vm.warp(1_000_000);
        _nap(pool, t0, t1, 1000 * E18, 4000 * E18, alice); // giá 4 B cho 1 A
        uint256 p0 = pool.price0CumulativeLast();
        vm.warp(1_000_000 + 600); // 10 phút ở giá 4
        t0.duc(address(pool), 100 * E18);
        uint256 raB = (100 * E18 * 997 * 4000 * E18) / (1000 * E18 * 1000 + 100 * E18 * 997);
        pool.swap(0, raB, bob, ""); // _update cộng 4 * 600 vào bộ tích lũy
        uint256 p1 = pool.price0CumulativeLast();
        (uint256 r0, uint256 r1) = _duTru();
        vm.warp(1_000_000 + 600 + 300); // 5 phút ở giá mới
        pool.sync();
        uint256 p2 = pool.price0CumulativeLast();
        console.log("GIA_TICH_LUY");
        console.log("tich_luy_ban_dau", p0);
        console.log("gia_600s_dau_x1e6", (p1 - p0) * 1e6 / 600 >> 112);
        console.log("gia_moi_x1e6", r1 * 1e6 / r0);
        console.log("gia_300s_sau_x1e6", (p2 - p1) * 1e6 / 300 >> 112);
        console.log("gia_trung_binh_900s_x1e6", (p2 - p0) * 1e6 / 900 >> 112);
        assertEq((p1 - p0) / 600 >> 112, 4);
    }

    // 2.7.7 Người nạp đầu tiên thổi giá một đơn vị thanh khoản: 1000 đơn vị bị khóa làm việc đó đắt.
    function test_NguoiNapDauTien() public {
        // kẻ tấn công nạp lượng nhỏ nhất có thể
        uint256 lp = _nap(pool, t0, t1, 1001, 1001, alice);
        // và tặng thẳng 1000 token mỗi loại cho pool
        t0.duc(address(pool), 1000 * E18);
        t1.duc(address(pool), 1000 * E18);
        pool.sync();
        (uint256 r0,) = _duTru();
        uint256 tong = pool.totalSupply();
        console.log("NGUOI_NAP_DAU_TIEN");
        console.log("lp_ke_tan_cong", lp);
        console.log("tong_cung_lp", tong);
        console.log("token_A_moi_don_vi_lp", r0 / tong);
        console.log("ke_tan_cong_rut_duoc_A", r0 * lp / tong);
        console.log("bi_khoa_vinh_vien_A", r0 * 1000 / tong);
        // người nạp sau góp ít hơn giá một đơn vị thanh khoản thì bị từ chối
        t0.duc(address(pool), r0 / tong - 1);
        t1.duc(address(pool), r0 / tong - 1);
        vm.expectRevert(bytes("UniswapV2: INSUFFICIENT_LIQUIDITY_MINTED"));
        pool.mint(bob);
        assertEq(lp, 1);
    }

    // 2.7.8 Ví dụ ở phương trình (8) của whitepaper v2: nạp 100 DAI và 1 ETH, sau đó pool có 96 DAI và 1,5 ETH.
    function test_ViDuWhitepaper() public {
        address kho = address(0x7EA5);
        vm.prank(NGUOI_DAT_PHI);
        nhaMay.setFeeTo(kho);
        // gọi token0 là ETH, token1 là DAI
        uint256 lp = _nap(pool, t0, t1, 1 * E18, 100 * E18, alice);
        // một lệnh swap đưa 0,5 ETH vào và lấy 4 DAI ra (rất có lợi cho pool, nên thỏa bất biến)
        t0.duc(address(pool), E18 / 2);
        pool.swap(0, 4 * E18, bob, "");
        (uint256 r0, uint256 r1) = _duTru();
        // người nạp đầu tiên rút: burn gọi _mintFee trước
        vm.prank(alice);
        pool.transfer(address(pool), lp);
        pool.burn(alice);
        console.log("VI_DU_WHITEPAPER");
        console.log("co_phan_ban_dau_s1", lp + 1000);
        console.log("du_tru_ETH", r0);
        console.log("du_tru_DAI", r1);
        console.log("co_phan_duc_cho_kho_sm", pool.balanceOf(kho));
        assertEq(pool.balanceOf(kho), uint256(10 * E18) * 2 / 70);
    }

    function _can(uint256 y) internal pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        } else if (y != 0) {
            z = 1;
        }
    }
}

// Hợp đồng vay chớp nhoáng: nhận B từ pool, trả lại B kèm phí trong uniswapV2Call.
contract NguoiVay {
    IUniswapV2Pair immutable pool;
    TokenThu immutable token;
    uint256 public soDuKhiDuocGoi;
    uint256 traLai;

    constructor(IUniswapV2Pair p, TokenThu t) {
        pool = p;
        token = t;
    }

    function vay(uint256 luong, uint256 _traLai) external {
        traLai = _traLai;
        pool.swap(0, luong, address(this), abi.encode("vay"));
    }

    function uniswapV2Call(address, uint256, uint256, bytes calldata) external {
        require(msg.sender == address(pool), "chi pool duoc goi");
        soDuKhiDuocGoi = token.balanceOf(address(this)); // đã có token trong tay trước khi trả
        token.transfer(address(pool), traLai);
    }
}
