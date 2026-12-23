// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {console2 as console} from "forge-std/console2.sol";
import {IUniswapV2Pair} from "v2-core/interfaces/IUniswapV2Pair.sol";
import {DungV2} from "../thuvien/v2/DungV2.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";
import {TokenPhi} from "../thuvien/TokenPhi.sol";

interface INgoaiViThu {
    function giaTichLuyHienTai(address pair) external view returns (uint256 p0, uint256 p1, uint32 t);
    function lenhChenhLech(uint256 giaA, uint256 giaB, uint256 duTruA, uint256 duTruB) external pure returns (bool, uint256);
    function duTruSauChenhLech(address nhaMay, address a, address b, uint256 giaA, uint256 giaB) external view returns (uint256, uint256);
    function giaTriThanhKhoan(address nhaMay, address a, address b, uint256 coPhan) external view returns (uint256, uint256);
}

// Mục 2.3.6: phần còn lại của v2-periphery. Các hàm của router ngoài swapExactTokensForTokens, và hai thư viện
// UniswapV2OracleLibrary, UniswapV2LiquidityMathLibrary (gọi qua lớp vỏ thuvien/v2/NgoaiViThu.sol).
// Chạy từ thư mục code: forge test --match-path 'ch02/NgoaiViV2.t.sol' -vv
contract NgoaiViV2Test is DungV2 {
    uint256 constant E18 = 1e18;
    uint256 constant KHOA_ALICE = 0xA11CE;
    address alice;
    address bob = address(0xB0B);
    TokenThu tA;
    TokenThu tB;
    IUniswapV2Pair pool;
    INgoaiViThu vo;

    function setUp() public {
        vm.warp(1_800_000_000);
        _dungV2();
        alice = vm.addr(KHOA_ALICE);
        tA = new TokenThu("Token A", "A");
        tB = new TokenThu("Token B", "B");
        pool = IUniswapV2Pair(nhaMay.createPair(address(tA), address(tB)));
        tA.duc(address(pool), 1000 * E18);
        tB.duc(address(pool), 4000 * E18);
        pool.mint(alice); // Alice là người nạp đầu tiên: 1000 A và 4000 B
        vo = INgoaiViThu(deployCode("NgoaiViThu.sol:NgoaiViThu"));
    }

    function _duong(address x, address y) internal pure returns (address[] memory d) {
        d = new address[](2);
        d[0] = x;
        d[1] = y;
    }

    // addLiquidityETH và swapExactETHForTokens: router bọc ETH thành WETH rồi đi như một token thường
    function test_DoiBangETH() public {
        vm.deal(alice, 1000 ether);
        tA.duc(alice, 4000 * E18);
        vm.startPrank(alice);
        tA.approve(address(router), type(uint256).max);
        (uint256 a, uint256 e, uint256 cp) = router.addLiquidityETH{value: 1000 ether}(address(tA), 4000 * E18, 0, 0, alice, block.timestamp);
        vm.stopPrank();
        address poolETH = nhaMay.getPair(address(tA), weth);
        console.log("DOI_BANG_ETH");
        console.log("nap_A", a);
        console.log("nap_ETH", e);
        console.log("co_phan", cp);
        console.log("WETH_trong_pool", TokenThu(weth).balanceOf(poolETH));
        console.log("ETH_cua_router", address(router).balance);
        vm.deal(bob, 100 ether);
        vm.prank(bob);
        uint256[] memory kq = router.swapExactETHForTokens{value: 100 ether}(0, _duong(weth, address(tA)), bob, block.timestamp);
        console.log("bob_gui_ETH", kq[0]);
        console.log("bob_nhan_A", kq[1]);
        assertEq(tA.balanceOf(bob), kq[1]);
        assertEq(address(router).balance, 0);
    }

    // swapTokensForExactTokens: lượng ra cho trước, getAmountsIn làm tròn lên
    function test_LuongRaChoTruoc() public {
        tA.duc(bob, 200 * E18);
        vm.startPrank(bob);
        tA.approve(address(router), type(uint256).max);
        uint256[] memory kq = router.swapTokensForExactTokens(362 * E18, 200 * E18, _duong(address(tA), address(tB)), bob, block.timestamp);
        vm.stopPrank();
        console.log("LUONG_RA_CHO_TRUOC");
        console.log("bob_nhan_B", kq[1]);
        console.log("bob_tra_A", kq[0]);
        uint256 tu = 1000 * E18 * 362 * E18 * 1000;
        uint256 mau = (4000 * E18 - 362 * E18) * 997;
        console.log("cong_thuc_lam_tron_xuong", tu / mau);
        assertEq(kq[0], tu / mau + 1);
        assertEq(tB.balanceOf(bob), 362 * E18);
    }

    // removeLiquidityWithPermit: Alice không gọi approve; chữ ký EIP-712 trên cổ phần thay cho giao dịch đó
    function test_RutBangChuKy() public {
        uint256 coPhan = pool.balanceOf(alice);
        uint256 han = block.timestamp + 600;
        bytes32 cauTruc = keccak256(abi.encode(pool.PERMIT_TYPEHASH(), alice, address(router), coPhan, pool.nonces(alice), han));
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", pool.DOMAIN_SEPARATOR(), cauTruc));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(KHOA_ALICE, digest);
        console.log("RUT_BANG_CHU_KY");
        console.log("co_phan_cua_alice", coPhan);
        console.log("han_muc_truoc", pool.allowance(alice, address(router)));
        console.log("nonce_truoc", pool.nonces(alice));
        vm.prank(alice);
        (uint256 a, uint256 b) = router.removeLiquidityWithPermit(address(tA), address(tB), coPhan, 0, 0, alice, han, false, v, r, s);
        console.log("alice_nhan_A", a);
        console.log("alice_nhan_B", b);
        console.log("han_muc_sau", pool.allowance(alice, address(router)));
        console.log("nonce_sau", pool.nonces(alice));
        console.log("co_phan_con_lai_trong_pool", pool.totalSupply());
        assertEq(pool.balanceOf(alice), 0);
        // dùng lại chữ ký: nonce đã tăng nên bị từ chối
        vm.prank(alice);
        vm.expectRevert(bytes("UniswapV2: INVALID_SIGNATURE"));
        router.removeLiquidityWithPermit(address(tA), address(tB), 1, 0, 0, alice, han, false, v, r, s);
        console.log("dung_lai_chu_ky UniswapV2: INVALID_SIGNATURE");
    }

    // token thu phí khi chuyển: hàm đổi thường thất bại ở phép kiểm K, hàm SupportingFeeOnTransferTokens chạy được
    function test_TokenThuPhi() public {
        TokenPhi p = new TokenPhi();
        IUniswapV2Pair pp = IUniswapV2Pair(nhaMay.createPair(address(p), address(tB)));
        p.duc(address(pp), 1000 * E18);
        tB.duc(address(pp), 4000 * E18);
        pp.mint(alice);
        p.duc(bob, 200 * E18);
        vm.startPrank(bob);
        p.approve(address(router), type(uint256).max);
        console.log("TOKEN_THU_PHI");
        vm.expectRevert(bytes("UniswapV2: K"));
        router.swapExactTokensForTokens(100 * E18, 0, _duong(address(p), address(tB)), bob, block.timestamp);
        console.log("swapExactTokensForTokens UniswapV2: K");
        router.swapExactTokensForTokensSupportingFeeOnTransferTokens(100 * E18, 0, _duong(address(p), address(tB)), bob, block.timestamp);
        vm.stopPrank();
        console.log("ban_SupportingFeeOnTransferTokens_bob_nhan_B", tB.balanceOf(bob));
        console.log("pool_nhan_token_phi", p.balanceOf(address(pp)) - 1000 * E18);
        uint256 vao = 99 * E18;
        assertEq(tB.balanceOf(bob), (vao * 997 * 4000 * E18) / (1000 * E18 * 1000 + vao * 997));
    }

    // UniswapV2OracleLibrary: bộ tích lũy "tính tới hiện tại" mà không cần giao dịch nào chạm vào pool
    function test_ThuVienOracle() public {
        uint256 luuTruoc = pool.price0CumulativeLast();
        vm.warp(block.timestamp + 600);
        (uint256 p0, uint256 p1, uint32 t) = vo.giaTichLuyHienTai(address(pool));
        console.log("THU_VIEN_ORACLE");
        console.log("price0CumulativeLast_trong_pool_truoc", luuTruoc);
        console.log("price0CumulativeLast_trong_pool_sau_600_giay", pool.price0CumulativeLast());
        console.log("thu_vien_price0", p0);
        console.log("thu_vien_price1", p1);
        console.log("thoi_diem", t);
        pool.sync(); // một giao dịch chạm vào pool: bộ tích lũy được ghi
        console.log("sau_sync_price0", pool.price0CumulativeLast());
        assertEq(pool.price0CumulativeLast(), p0);
        assertEq(pool.price1CumulativeLast(), p1);
        // giá trung bình 600 giây theo token0, đọc ở dạng UQ112x112
        console.log("gia_trung_binh_x1e6", ((p0 - luuTruoc) / 600) * 1e6 >> 112);
        console.log("token0_la_A", pool.token0() == address(tA));
    }

    // UniswapV2LiquidityMathLibrary: lệnh chênh lệch giá tối ưu và giá trị của cổ phần
    function test_ThuVienThanhKhoan() public view {
        // giá ngoài thị trường: 1 A = 3,24 B, trong khi pool đang ở 4 B cho 1 A. Hai tham số giá của thư viện là
        // tỉ lệ dự trữ A : B ở giá đúng, tức 100 : 324.
        (bool aSangB, uint256 vao) = vo.lenhChenhLech(100, 324, 1000 * E18, 4000 * E18);
        (uint256 rA, uint256 rB) = vo.duTruSauChenhLech(address(nhaMay), address(tA), address(tB), 100, 324);
        console.log("THU_VIEN_THANH_KHOAN");
        console.log("ban_A_vao_pool", aSangB);
        console.log("luong_vao_toi_uu", vao);
        console.log("du_tru_A_sau", rA);
        console.log("du_tru_B_sau", rB);
        console.log("gia_pool_sau_x1e6", (rB * 1e6) / rA);
        (uint256 gA, uint256 gB) = vo.giaTriThanhKhoan(address(nhaMay), address(tA), address(tB), pool.balanceOf(alice));
        console.log("co_phan_cua_alice", pool.balanceOf(alice));
        console.log("gia_tri_A", gA);
        console.log("gia_tri_B", gB);
    }
}
