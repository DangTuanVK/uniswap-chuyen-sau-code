// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {console2 as console} from "forge-std/console2.sol";
import {Test} from "forge-std/Test.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";
import {IHooks} from "v4-core/interfaces/IHooks.sol";
import {PoolKey} from "v4-core/types/PoolKey.sol";
import {PoolId} from "v4-core/types/PoolId.sol";
import {Currency} from "v4-core/types/Currency.sol";
import {Position} from "v4-core/libraries/Position.sol";
import {IPositionManager} from "v4-periphery/interfaces/IPositionManager.sol";
import {IV4Quoter} from "v4-periphery/interfaces/IV4Quoter.sol";
import {IStateView} from "v4-periphery/interfaces/IStateView.sol";
import {Actions} from "v4-periphery/libraries/Actions.sol";
import {PathKey} from "v4-periphery/libraries/PathKey.sol";
import {IAllowanceTransfer} from "permit2/src/interfaces/IAllowanceTransfer.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

interface IERC721Doc {
    function getApproved(uint256 id) external view returns (address);
    function ownerOf(uint256 id) external view returns (address);
}

interface IDiemDiaChi {
    function diem(address a) external pure returns (uint256);
}

// Mục 9.3.7: các thành phần còn lại của v4-periphery. Giấy phép ERC-721 bằng chữ ký và nonce không thứ tự,
// multicall với initializePool, các hàm đọc của StateView, báo giá theo đường đi, và thư viện chấm điểm địa chỉ.
// Chạy từ thư mục code: forge test --match-path 'ch09/NgoaiViV4.t.sol' -vv
contract NgoaiViV4Test is Test {
    uint256 constant E18 = 1e18;
    uint160 constant Q96 = 2 ** 96;
    uint128 constant TOI_DA = type(uint128).max;
    uint256 constant KHOA_ALICE = 0xA11CE;
    bytes32 constant PERMIT_TYPEHASH = keccak256("Permit(address spender,uint256 tokenId,uint256 nonce,uint256 deadline)");

    IPoolManager pm;
    IAllowanceTransfer permit2;
    IPositionManager posm;
    IV4Quoter quoter;
    IStateView stateView;
    TokenThu tA;
    TokenThu tB;
    Currency cA;
    Currency cB;
    PoolKey key;
    PoolId id;
    address alice;
    address bob = address(0xB0B);
    address carol = address(0xCA401);

    function setUp() public {
        vm.warp(1_800_000_000);
        alice = vm.addr(KHOA_ALICE);
        pm = IPoolManager(deployCode("PoolManager.sol:PoolManager", abi.encode(address(this))));
        permit2 = IAllowanceTransfer(deployCode("Permit2.sol:Permit2"));
        posm = IPositionManager(
            deployCode("PositionManager.sol:PositionManager", abi.encode(address(pm), address(permit2), uint256(300_000), address(0), address(0)))
        );
        quoter = IV4Quoter(deployCode("V4Quoter.sol:V4Quoter", abi.encode(address(pm))));
        stateView = IStateView(deployCode("StateView.sol:StateView", abi.encode(address(pm))));
        TokenThu x = new TokenThu("x", "x");
        TokenThu y = new TokenThu("y", "y");
        (tA, tB) = address(x) < address(y) ? (x, y) : (y, x);
        (cA, cB) = (Currency.wrap(address(tA)), Currency.wrap(address(tB)));
        address[3] memory ds = [alice, bob, carol];
        for (uint256 i = 0; i < 3; i++) {
            tA.duc(ds[i], 10_000 * E18);
            tB.duc(ds[i], 10_000 * E18);
            vm.startPrank(ds[i]);
            tA.approve(address(permit2), type(uint256).max);
            tB.approve(address(permit2), type(uint256).max);
            permit2.approve(address(tA), address(posm), type(uint160).max, type(uint48).max);
            permit2.approve(address(tB), address(posm), type(uint160).max, type(uint48).max);
            vm.stopPrank();
        }
        key = PoolKey(cA, cB, 3000, 60, IHooks(address(0)));
        id = key.toId();
        pm.initialize(key, 2 * Q96);
        _mint(key, alice, 0, 27720, 2000 * E18); // token 1
        _mint(key, bob, 13800, 13920, 10000 * E18); // token 2
        _mint(key, carol, 13200, 13800, 3000 * E18); // token 3
    }

    function _duLieuMint(PoolKey memory k, int24 duoi, int24 tren, uint256 L, address chu) internal pure returns (bytes memory) {
        bytes memory hd = abi.encodePacked(uint8(Actions.MINT_POSITION), uint8(Actions.SETTLE_PAIR));
        bytes[] memory ts = new bytes[](2);
        ts[0] = abi.encode(k, duoi, tren, L, TOI_DA, TOI_DA, chu, bytes(""));
        ts[1] = abi.encode(k.currency0, k.currency1);
        return abi.encode(hd, ts);
    }

    function _mint(PoolKey memory k, address ai, int24 duoi, int24 tren, uint256 L) internal {
        vm.prank(ai);
        posm.modifyLiquidities(_duLieuMint(k, duoi, tren, L, ai), block.timestamp);
    }

    function _kyGiayPhep(address nguoiDuoc, uint256 tokenId, uint256 nonce, uint256 han) internal view returns (bytes memory) {
        bytes32 cauTruc = keccak256(abi.encode(PERMIT_TYPEHASH, nguoiDuoc, tokenId, nonce, han));
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", posm.DOMAIN_SEPARATOR(), cauTruc));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(KHOA_ALICE, digest);
        return abi.encodePacked(r, s, v);
    }

    // ERC721Permit_v4: Alice ký ngoài chuỗi, bất kỳ ai nộp chữ ký; nonce là một bit trong bitmap
    function test_GiayPhepNFT() public {
        uint256 han = block.timestamp + 600;
        bytes memory ck = _kyGiayPhep(bob, 1, 7, han);
        console.log("GIAY_PHEP_NFT");
        console.log("nguoi_duoc_cap_truoc", IERC721Doc(address(posm)).getApproved(1));
        console.log("bitmap_nonce_tu_0_truoc", posm.nonces(alice, 0));
        vm.prank(carol); // người nộp không phải Alice, cũng không phải Bob
        posm.permit(bob, 1, han, 7, ck);
        console.log("nguoi_duoc_cap_la_bob", IERC721Doc(address(posm)).getApproved(1) == bob);
        console.log("bitmap_nonce_tu_0_sau", posm.nonces(alice, 0));
        vm.expectRevert(bytes4(keccak256("NonceAlreadyUsed()")));
        posm.permit(bob, 1, han, 7, ck);
        console.log("nop_lai NonceAlreadyUsed");
        // Alice hủy trước nonce 9; chữ ký dùng nonce 9 không còn giá trị
        bytes memory ck9 = _kyGiayPhep(carol, 1, 9, han);
        vm.prank(alice);
        posm.revokeNonce(9);
        console.log("bitmap_sau_khi_huy_nonce_9", posm.nonces(alice, 0));
        vm.expectRevert(bytes4(keccak256("NonceAlreadyUsed()")));
        posm.permit(carol, 1, han, 9, ck9);
        console.log("chu_ky_nonce_9 NonceAlreadyUsed");
        // chữ ký quá hạn
        bytes memory ck3 = _kyGiayPhep(carol, 1, 3, han);
        vm.warp(han + 1);
        vm.expectRevert(bytes4(keccak256("SignatureDeadlineExpired()")));
        posm.permit(carol, 1, han, 3, ck3);
        console.log("qua_han SignatureDeadlineExpired");
    }

    // Multicall_v4 + PoolInitializer_v4: tạo pool và tạo vị thế trong một giao dịch
    function test_GopVaKhoiTao() public {
        PoolKey memory k2 = PoolKey(cA, cB, 500, 10, IHooks(address(0)));
        bytes[] memory goi = new bytes[](2);
        goi[0] = abi.encodeWithSelector(posm.initializePool.selector, k2, 2 * Q96);
        goi[1] = abi.encodeWithSelector(posm.modifyLiquidities.selector, _duLieuMint(k2, 13800, 13920, 1000 * E18, bob), block.timestamp);
        uint256 soTruoc = posm.nextTokenId();
        vm.prank(bob);
        bytes[] memory kq = posm.multicall(goi);
        console.log("GOP_VA_KHOI_TAO");
        console.log("tick_tra_ve_cua_initializePool", abi.decode(kq[0], (int24)));
        console.log("token_moi", soTruoc);
        console.log("chu_token_moi_la_bob", IERC721Doc(address(posm)).ownerOf(soTruoc) == bob);
        console.log("thanh_khoan_pool_moi", stateView.getLiquidity(k2.toId()));
        // gọi lại initializePool trên pool đã có: không hủy, trả về giá trị báo hiệu
        int24 lan2 = posm.initializePool(k2, Q96);
        console.log("goi_lai_initializePool_tra_ve", lan2);
        (uint160 gia,,,) = stateView.getSlot0(k2.toId());
        console.log("gia_giu_nguyen", gia == 2 * Q96);
    }

    // StateView: các hàm đọc còn lại, trên pool ba vị thế
    function test_DocTrangThai() public view {
        console.log("DOC_TRANG_THAI");
        (uint128 tong, int128 rong) = stateView.getTickLiquidity(id, 13800);
        console.log("tick_13800_liquidityGross", tong);
        console.log("tick_13800_liquidityNet", rong);
        console.log("bitmap_tu_0");
        console.logBytes32(bytes32(stateView.getTickBitmap(id, 0)));
        console.log("bitmap_tu_1");
        console.logBytes32(bytes32(stateView.getTickBitmap(id, 1)));
        (uint256 g0, uint256 g1) = stateView.getFeeGrowthGlobals(id);
        console.log("feeGrowthGlobal0", g0);
        console.log("feeGrowthGlobal1", g1);
        bytes32 khoa = Position.calculatePositionKey(address(posm), 13800, 13920, bytes32(uint256(2)));
        console.log("thanh_khoan_vi_the_token_2", stateView.getPositionLiquidity(id, khoa));
        console.log("getPositionLiquidity_cua_posm", posm.getPositionLiquidity(2));
        (uint256 o0, uint256 o1) = stateView.getTickFeeGrowthOutside(id, 13800);
        console.log("feeGrowthOutside_13800", o0, o1);
    }

    // V4Quoter: báo giá theo đường đi
    function test_BaoGiaDuongDi() public {
        PathKey[] memory duong = new PathKey[](1);
        duong[0] = PathKey(cB, 3000, 60, IHooks(address(0)), bytes(""));
        (uint256 ra, uint256 gas) = quoter.quoteExactInput(IV4Quoter.QuoteExactParams(cA, duong, uint128(100 * E18)));
        console.log("BAO_GIA_DUONG_DI");
        console.log("bao_gia_100_A_ra_B", ra);
        console.log("gas_uoc_luong", gas);
        duong[0] = PathKey(cA, 3000, 60, IHooks(address(0)), bytes(""));
        (uint256 vao,) = quoter.quoteExactOutput(IV4Quoter.QuoteExactParams(cB, duong, uint128(50 * E18)));
        console.log("bao_gia_can_A_de_nhan_50_B", vao);
    }

    // VanityAddressLib: điểm của một địa chỉ theo quy tắc của cuộc thi tìm địa chỉ PoolManager
    function test_DiemDiaChi() public {
        IDiemDiaChi d = IDiemDiaChi(deployCode("DiemDiaChi.sol:DiemDiaChi"));
        console.log("DIEM_DIA_CHI");
        console.log("PoolManager_mainnet", d.diem(0x000000000004444c5dc75cB358380D2e3dE08A90));
        console.log("Permit2", d.diem(0x000000000022D473030F116dDEE9F6B43aC78BA3));
        console.log("dia_chi_4444_o_dau_va_cuoi", d.diem(0x4444000000000000000000000000000000004444));
    }
}
