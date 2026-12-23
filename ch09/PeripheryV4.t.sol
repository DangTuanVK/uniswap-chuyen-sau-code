// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {console2 as console} from "forge-std/console2.sol";
import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";
import {IHooks} from "v4-core/interfaces/IHooks.sol";
import {PoolKey} from "v4-core/types/PoolKey.sol";
import {PoolId} from "v4-core/types/PoolId.sol";
import {Currency} from "v4-core/types/Currency.sol";
import {BalanceDelta} from "v4-core/types/BalanceDelta.sol";
import {StateLibrary} from "v4-core/libraries/StateLibrary.sol";
import {Position} from "v4-core/libraries/Position.sol";
import {IPositionManager} from "v4-periphery/interfaces/IPositionManager.sol";
import {IV4Router} from "v4-periphery/interfaces/IV4Router.sol";
import {IV4Quoter} from "v4-periphery/interfaces/IV4Quoter.sol";
import {IStateView} from "v4-periphery/interfaces/IStateView.sol";
import {ISubscriber} from "v4-periphery/interfaces/ISubscriber.sol";
import {Actions} from "v4-periphery/libraries/Actions.sol";
import {PathKey} from "v4-periphery/libraries/PathKey.sol";
import {PositionInfo} from "v4-periphery/libraries/PositionInfoLibrary.sol";
import {IAllowanceTransfer} from "permit2/src/interfaces/IAllowanceTransfer.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

interface IRouterToiThieu {
    function thucThi(bytes calldata unlockData) external payable;
}

interface IERC721Toi {
    function ownerOf(uint256 id) external view returns (address);
    function balanceOf(address a) external view returns (uint256);
    function transferFrom(address from, address to, uint256 id) external;
}

// Người đăng ký nhận thông báo của một vị thế: ghi lại từng lời gọi từ PositionManager.
contract NguoiDangKy is ISubscriber {
    event ThongBao(string ten, uint256 tokenId, int256 so);

    function notifySubscribe(uint256 tokenId, bytes memory) external {
        emit ThongBao("notifySubscribe", tokenId, 0);
    }

    function notifyUnsubscribe(uint256 tokenId) external {
        emit ThongBao("notifyUnsubscribe", tokenId, 0);
    }

    function notifyBurn(uint256 tokenId, address, PositionInfo, uint256 liquidity, BalanceDelta) external {
        emit ThongBao("notifyBurn", tokenId, int256(liquidity));
    }

    function notifyModifyLiquidity(uint256 tokenId, int256 liquidityChange, BalanceDelta) external {
        emit ThongBao("notifyModifyLiquidity", tokenId, liquidityChange);
    }
}

// Ví dụ của chương 9: PositionManager, V4Quoter, StateView của v4-periphery và một router tối thiểu kế
// thừa V4Router, trên PoolManager thật. Pool là pool ba vị thế của chương 4, 5 và 7.
// Chạy: ./tao-remapping.sh && forge test --match-path 'ch09/PeripheryV4.t.sol' -vv
contract PeripheryV4Test is Test {
    using StateLibrary for IPoolManager;

    uint256 constant E18 = 1e18;
    uint160 constant Q96 = 2 ** 96;
    uint128 constant TOI_DA = type(uint128).max;

    IPoolManager pm;
    IAllowanceTransfer permit2;
    IPositionManager posm;
    IRouterToiThieu router;
    IV4Quoter quoter;
    IStateView stateView;
    TokenThu tA;
    TokenThu tB;
    Currency cA;
    Currency cB;
    PoolKey key;
    PoolId id;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xCA401);
    address dave = address(0xDA7E);
    address erin = address(0xE414);

    function setUp() public {
        pm = IPoolManager(deployCode("PoolManager.sol:PoolManager", abi.encode(address(this))));
        permit2 = IAllowanceTransfer(deployCode("Permit2.sol:Permit2"));
        posm = IPositionManager(
            deployCode("PositionManager.sol:PositionManager", abi.encode(address(pm), address(permit2), uint256(300_000), address(0), address(0)))
        );
        router = IRouterToiThieu(deployCode("RouterToiThieu.sol:RouterToiThieu", abi.encode(address(pm))));
        quoter = IV4Quoter(deployCode("V4Quoter.sol:V4Quoter", abi.encode(address(pm))));
        stateView = IStateView(deployCode("StateView.sol:StateView", abi.encode(address(pm))));
        TokenThu x = new TokenThu("x", "x");
        TokenThu y = new TokenThu("y", "y");
        (tA, tB) = address(x) < address(y) ? (x, y) : (y, x);
        (cA, cB) = (Currency.wrap(address(tA)), Currency.wrap(address(tB)));
        vm.label(address(tA), "TokenA");
        vm.label(address(tB), "TokenB");
        vm.label(address(pm), "PoolManager");
        vm.label(address(posm), "PositionManager");
        vm.label(address(permit2), "Permit2");
        vm.label(address(router), "RouterToiThieu");
        vm.label(alice, "Alice");
        vm.label(bob, "Bob");
        vm.label(dave, "Dave");
        address[5] memory ds = [alice, bob, carol, dave, erin];
        for (uint256 i = 0; i < 5; i++) {
            tA.duc(ds[i], 10_000 * E18);
            tB.duc(ds[i], 10_000 * E18);
            vm.startPrank(ds[i]);
            // PositionManager thu token qua Permit2: hai lớp cấp quyền
            tA.approve(address(permit2), type(uint256).max);
            tB.approve(address(permit2), type(uint256).max);
            permit2.approve(address(tA), address(posm), type(uint160).max, type(uint48).max);
            permit2.approve(address(tB), address(posm), type(uint160).max, type(uint48).max);
            // router tối thiểu thu token bằng transferFrom
            tA.approve(address(router), type(uint256).max);
            tB.approve(address(router), type(uint256).max);
            vm.stopPrank();
        }
        key = PoolKey(cA, cB, 3000, 60, IHooks(address(0)));
        id = key.toId();
        pm.initialize(key, 2 * Q96);
    }

    // ---------------------------------------------------------------- mã hóa chuỗi hành động bằng tay

    function _dongGoi(bytes memory hanhDong, bytes[] memory thamSo) internal pure returns (bytes memory) {
        return abi.encode(hanhDong, thamSo);
    }

    // MINT_POSITION + SETTLE_PAIR
    function _duLieuMint(int24 duoi, int24 tren, uint256 L, address chu) internal view returns (bytes memory) {
        bytes memory hd = abi.encodePacked(uint8(Actions.MINT_POSITION), uint8(Actions.SETTLE_PAIR));
        bytes[] memory ts = new bytes[](2);
        ts[0] = abi.encode(key, duoi, tren, L, TOI_DA, TOI_DA, chu, bytes(""));
        ts[1] = abi.encode(cA, cB);
        return _dongGoi(hd, ts);
    }

    function _mint(address ai, int24 duoi, int24 tren, uint256 L) internal returns (uint256 tokenId) {
        tokenId = posm.nextTokenId();
        vm.prank(ai);
        posm.modifyLiquidities(_duLieuMint(duoi, tren, L, ai), block.timestamp);
    }

    function _baViThe() internal {
        _mint(alice, 0, 27720, 2000 * E18);
        _mint(bob, 13800, 13920, 10000 * E18);
        _mint(carol, 13200, 13800, 3000 * E18);
    }

    // SWAP_EXACT_IN_SINGLE + SETTLE_ALL + TAKE_ALL
    function _duLieuDoi(uint128 vao, uint128 raToiThieu) internal view returns (bytes memory) {
        bytes memory hd = abi.encodePacked(uint8(Actions.SWAP_EXACT_IN_SINGLE), uint8(Actions.SETTLE_ALL), uint8(Actions.TAKE_ALL));
        bytes[] memory ts = new bytes[](3);
        ts[0] = abi.encode(IV4Router.ExactInputSingleParams(key, true, vao, raToiThieu, bytes("")));
        ts[1] = abi.encode(cA, uint256(vao));
        ts[2] = abi.encode(cB, uint256(raToiThieu));
        return _dongGoi(hd, ts);
    }

    function _doi(address ai, uint128 vao) internal {
        vm.prank(ai);
        router.thucThi(_duLieuDoi(vao, 0));
    }

    // DECREASE_LIQUIDITY (hoặc INCREASE_LIQUIDITY) + CLOSE_CURRENCY cho hai loại tiền
    function _duLieuSua(uint256 hanhDong, uint256 tokenId, uint256 L) internal view returns (bytes memory) {
        bytes memory hd = abi.encodePacked(uint8(hanhDong), uint8(Actions.CLOSE_CURRENCY), uint8(Actions.CLOSE_CURRENCY));
        bytes[] memory ts = new bytes[](3);
        ts[0] = hanhDong == Actions.INCREASE_LIQUIDITY
            ? abi.encode(tokenId, L, TOI_DA, TOI_DA, bytes(""))
            : abi.encode(tokenId, L, uint128(0), uint128(0), bytes(""));
        ts[1] = abi.encode(cA);
        ts[2] = abi.encode(cB);
        return _dongGoi(hd, ts);
    }

    function _viThe(string memory ten, uint256 tokenId) internal view {
        (PoolKey memory k, PositionInfo info) = posm.getPoolAndPositionInfo(tokenId);
        console.log(string.concat(ten, "_token ", vm.toString(tokenId), " chu ", vm.toString(IERC721Toi(address(posm)).ownerOf(tokenId))));
        console.log(string.concat(ten, "_positionInfo ", vm.toString(bytes32(PositionInfo.unwrap(info)))));
        console.log(string.concat(ten, "_khoang ", vm.toString(info.tickLower()), " ", vm.toString(info.tickUpper()), " phi ", vm.toString(uint256(k.fee))));
        console.log(string.concat(ten, "_thanh_khoan ", vm.toString(uint256(posm.getPositionLiquidity(tokenId)))));
    }

    // ---------------------------------------------------------------- các phép thử

    // 1. tạo vị thế: chuỗi hành động, NFT, salt
    function test_Mint() public {
        console.log("MINT");
        bytes memory dl = _duLieuMint(13800, 13920, 10000 * E18, bob);
        console.log("do_dai_unlockData", dl.length);
        console.log("unlockData", vm.toString(dl));
        uint256 a0 = tA.balanceOf(bob);
        uint256 b0 = tB.balanceOf(bob);
        vm.prank(bob);
        posm.modifyLiquidities(dl, block.timestamp);
        console.log("bob_tra_A", a0 - tA.balanceOf(bob));
        console.log("bob_tra_B", b0 - tB.balanceOf(bob));
        _viThe("bob", 1);
        console.log("poolId", vm.toString(PoolId.unwrap(id)));
        console.log("nextTokenId", posm.nextTokenId());
        // vị thế trong PoolManager: chủ là PositionManager, salt là tokenId
        bytes32 khoa = Position.calculatePositionKey(address(posm), 13800, 13920, bytes32(uint256(1)));
        (uint128 L,,) = pm.getPositionInfo(id, khoa);
        console.log("vi_the_trong_PoolManager_L", uint256(L));
        (L,,) = pm.getPositionInfo(id, bob, 13800, 13920, bytes32(0));
        console.log("vi_the_dung_ten_bob_L", uint256(L));
        // hai vị thế cùng chủ, cùng khoảng: hai token, hai salt, hai vị thế riêng
        uint256 t2 = _mint(bob, 13800, 13920, 500 * E18);
        (L,,) = pm.getPositionInfo(id, Position.calculatePositionKey(address(posm), 13800, 13920, bytes32(t2)));
        console.log("token_thu_hai", t2);
        console.log("vi_the_thu_hai_L", uint256(L));
        console.log("bob_so_nft", IERC721Toi(address(posm)).balanceOf(bob));
        console.log("pool_liquidity", uint256(pm.getLiquidity(id)));
    }

    // 2. đổi qua router tối thiểu
    function test_Doi() public {
        _baViThe();
        console.log("DOI");
        uint256 a0 = tA.balanceOf(dave);
        uint256 b0 = tB.balanceOf(dave);
        bytes memory dl = _duLieuDoi(uint128(100 * E18), 0);
        console.log("do_dai_unlockData", dl.length);
        vm.prank(dave);
        router.thucThi(dl);
        console.log("dave_tra_A", a0 - tA.balanceOf(dave));
        console.log("dave_nhan_B", tB.balanceOf(dave) - b0);
        (, int24 tick,,) = pm.getSlot0(id);
        console.log("tick", vm.toString(tick));
        // lượng nhận tối thiểu cao hơn kết quả: bị từ chối
        vm.prank(dave);
        vm.expectRevert(abi.encodeWithSignature("V4TooLittleReceived(uint256,uint256)", 400 * E18, 337735776854531370508));
        router.thucThi(_duLieuDoi(uint128(100 * E18), uint128(400 * E18)));
        console.log("ra_toi_thieu_400_bi_tu_choi V4TooLittleReceived");
        // cùng lệnh, viết bằng đường đi (SWAP_EXACT_IN) một chặng, đổi ngược 400 B lấy A
        bytes memory hd = abi.encodePacked(uint8(Actions.SWAP_EXACT_IN), uint8(Actions.SETTLE_ALL), uint8(Actions.TAKE_ALL));
        bytes[] memory ts = new bytes[](3);
        PathKey[] memory duong = new PathKey[](1);
        duong[0] = PathKey(cA, 3000, 60, IHooks(address(0)), bytes(""));
        ts[0] = abi.encode(IV4Router.ExactInputParams(cB, duong, uint128(400 * E18), 0));
        ts[1] = abi.encode(cB, uint256(400 * E18));
        ts[2] = abi.encode(cA, uint256(0));
        a0 = tA.balanceOf(dave);
        vm.prank(dave);
        router.thucThi(_dongGoi(hd, ts));
        console.log("doi_nguoc_400_B_nhan_A", tA.balanceOf(dave) - a0);
    }

    // 3. thu phí, tăng, giảm, hủy
    function test_VongDoiViThe() public {
        _baViThe();
        _doi(dave, uint128(100 * E18));
        console.log("VONG_DOI");
        // Alice thu phí: DECREASE_LIQUIDITY với lượng 0
        uint256 a0 = tA.balanceOf(alice);
        vm.prank(alice);
        posm.modifyLiquidities(_duLieuSua(Actions.DECREASE_LIQUIDITY, 1, 0), block.timestamp);
        console.log("alice_thu_phi_A", tA.balanceOf(alice) - a0);
        // Carol tăng thanh khoản 300: phí đang chờ được trừ vào lượng phải nạp
        a0 = tA.balanceOf(carol);
        uint256 b0 = tB.balanceOf(carol);
        vm.prank(carol);
        posm.modifyLiquidities(_duLieuSua(Actions.INCREASE_LIQUIDITY, 3, 300 * E18), block.timestamp);
        console.log("carol_tang_300_tra_A", a0 - tA.balanceOf(carol));
        console.log("carol_tang_300_tra_B", b0 - tB.balanceOf(carol));
        console.log("carol_thanh_khoan", uint256(posm.getPositionLiquidity(3)));
        // người khác không sửa được vị thế của Bob
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("NotApproved(address)", alice));
        posm.modifyLiquidities(_duLieuSua(Actions.DECREASE_LIQUIDITY, 2, 1), block.timestamp);
        console.log("alice_sua_vi_the_cua_bob_bi_tu_choi NotApproved");
        // Bob hủy vị thế: BURN_POSITION + TAKE_PAIR
        bytes memory hd = abi.encodePacked(uint8(Actions.BURN_POSITION), uint8(Actions.TAKE_PAIR));
        bytes[] memory ts = new bytes[](2);
        ts[0] = abi.encode(uint256(2), uint128(0), uint128(0), bytes(""));
        ts[1] = abi.encode(cA, cB, bob);
        a0 = tA.balanceOf(bob);
        b0 = tB.balanceOf(bob);
        vm.prank(bob);
        posm.modifyLiquidities(_dongGoi(hd, ts), block.timestamp);
        console.log("bob_huy_nhan_A", tA.balanceOf(bob) - a0);
        console.log("bob_huy_nhan_B", tB.balanceOf(bob) - b0);
        console.log("bob_so_nft", IERC721Toi(address(posm)).balanceOf(bob));
        vm.expectRevert();
        IERC721Toi(address(posm)).ownerOf(2);
        console.log("token_2_khong_con", true);
    }

    // 4. chuyển NFT là chuyển quyền trên vị thế
    function test_ChuyenNFT() public {
        _baViThe();
        _doi(dave, uint128(100 * E18));
        console.log("CHUYEN_NFT");
        vm.prank(alice);
        IERC721Toi(address(posm)).transferFrom(alice, erin, 1);
        console.log("chu_moi_la_erin", IERC721Toi(address(posm)).ownerOf(1) == erin);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("NotApproved(address)", alice));
        posm.modifyLiquidities(_duLieuSua(Actions.DECREASE_LIQUIDITY, 1, 0), block.timestamp);
        console.log("alice_khong_con_thu_duoc_phi NotApproved");
        uint256 a0 = tA.balanceOf(erin);
        vm.prank(erin);
        posm.modifyLiquidities(_duLieuSua(Actions.DECREASE_LIQUIDITY, 1, 0), block.timestamp);
        console.log("erin_thu_phi_A", tA.balanceOf(erin) - a0);
    }

    // 5. báo giá
    function test_Quoter() public {
        _baViThe();
        console.log("QUOTER");
        (uint160 s0,,,) = pm.getSlot0(id);
        (uint256 ra, uint256 gas) = quoter.quoteExactInputSingle(IV4Quoter.QuoteExactSingleParams(key, true, uint128(100 * E18), bytes("")));
        console.log("bao_gia_100_A_ra_B", ra);
        console.log("gas_uoc_luong", gas);
        (uint256 vao,) = quoter.quoteExactOutputSingle(IV4Quoter.QuoteExactSingleParams(key, true, uint128(50 * E18), bytes("")));
        console.log("bao_gia_can_A_de_nhan_50_B", vao);
        (uint160 s1,,,) = pm.getSlot0(id);
        console.log("gia_pool_khong_doi", s0 == s1);
        IV4Quoter.QuoteExactSingleParams memory lon = IV4Quoter.QuoteExactSingleParams(key, true, uint128(5000 * E18), bytes(""));
        vm.expectRevert(
            abi.encodeWithSignature("UnexpectedRevertBytes(bytes)", abi.encodeWithSignature("NotEnoughLiquidity(bytes32)", PoolId.unwrap(id)))
        );
        quoter.quoteExactInputSingle(lon);
        console.log("bao_gia_5000_A_bi_tu_choi UnexpectedRevertBytes(NotEnoughLiquidity)");
        // StateView: hợp đồng đọc trạng thái, gọi được từ ngoài chuỗi
        (uint160 s, int24 tick,, uint24 phi) = stateView.getSlot0(id);
        console.log("stateView_sqrtPriceX96", uint256(s));
        console.log("stateView_tick", vm.toString(tick));
        console.log("stateView_lpFee", uint256(phi));
        console.log("stateView_liquidity", uint256(stateView.getLiquidity(id)));
    }

    // 6. người đăng ký
    function test_DangKy() public {
        _baViThe();
        NguoiDangKy dk = new NguoiDangKy();
        vm.recordLogs();
        vm.prank(carol);
        posm.subscribe(3, address(dk), "");
        vm.prank(carol);
        posm.modifyLiquidities(_duLieuSua(Actions.INCREASE_LIQUIDITY, 3, 300 * E18), block.timestamp);
        vm.prank(carol);
        posm.modifyLiquidities(_duLieuSua(Actions.DECREASE_LIQUIDITY, 3, 100 * E18), block.timestamp);
        vm.prank(carol);
        IERC721Toi(address(posm)).transferFrom(carol, erin, 3); // chuyển token: tự hủy đăng ký
        Vm.Log[] memory nk = vm.getRecordedLogs();
        console.log("DANG_KY");
        bytes32 chuKy = keccak256("ThongBao(string,uint256,int256)");
        for (uint256 i = 0; i < nk.length; i++) {
            if (nk[i].emitter == address(dk) && nk[i].topics[0] == chuKy) {
                (string memory ten, uint256 tokenId, int256 so) = abi.decode(nk[i].data, (string, uint256, int256));
                console.log(string.concat(ten, " token ", vm.toString(tokenId), " so ", vm.toString(so)));
            }
        }
        (, PositionInfo info) = posm.getPoolAndPositionInfo(3);
        console.log("con_dang_ky_sau_khi_chuyen", info.hasSubscriber());
    }

    // 7. các chuỗi hành động sai
    function test_Sai() public {
        _baViThe();
        console.log("SAI");
        bytes[] memory ts = new bytes[](1);
        ts[0] = abi.encode(key, int24(13800), int24(13920), uint256(E18), TOI_DA, TOI_DA, bob, bytes(""));
        // thiếu hành động thanh toán: sổ nợ của PositionManager khác 0 khi phiên kết thúc
        vm.prank(bob);
        vm.expectRevert(IPoolManager.CurrencyNotSettled.selector);
        posm.modifyLiquidities(_dongGoi(abi.encodePacked(uint8(Actions.MINT_POSITION)), ts), block.timestamp);
        // số hành động khác số tham số
        vm.prank(bob);
        vm.expectRevert(bytes4(keccak256("InputLengthMismatch()")));
        posm.modifyLiquidities(_dongGoi(abi.encodePacked(uint8(Actions.MINT_POSITION), uint8(Actions.SETTLE_PAIR)), ts), block.timestamp);
        // hành động của router gửi tới PositionManager
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSignature("UnsupportedAction(uint256)", uint256(6)));
        posm.modifyLiquidities(_dongGoi(abi.encodePacked(uint8(Actions.SWAP_EXACT_IN_SINGLE)), ts), block.timestamp);
        // quá hạn chót
        vm.warp(1000);
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSignature("DeadlinePassed(uint256)", uint256(999)));
        posm.modifyLiquidities(_duLieuMint(13800, 13920, E18, bob), 999);
        // lượng tối đa quá thấp
        bytes[] memory t2 = new bytes[](2);
        t2[0] = abi.encode(key, int24(13800), int24(13920), uint256(10000 * E18), uint128(E18), uint128(E18), bob, bytes(""));
        t2[1] = abi.encode(cA, cB);
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSignature("MaximumAmountExceeded(uint128,uint128)", uint128(E18), uint128(14070274318513004417)));
        posm.modifyLiquidities(_dongGoi(abi.encodePacked(uint8(Actions.MINT_POSITION), uint8(Actions.SETTLE_PAIR)), t2), block.timestamp);
        console.log("thieu_thanh_toan CurrencyNotSettled");
        console.log("lech_so_tham_so InputLengthMismatch");
        console.log("hanh_dong_cua_router UnsupportedAction(6)");
        console.log("qua_han DeadlinePassed(999)");
        console.log("vuot_luong_toi_da MaximumAmountExceeded(1e18, 14070274318513004417)");
    }

    // 8. gas của ba thao tác, mỗi phép đo một phép thử
    function test_GasMint() public {
        bytes memory dl = _duLieuMint(13800, 13920, 10000 * E18, bob);
        vm.prank(bob);
        uint256 g = gasleft();
        posm.modifyLiquidities(dl, block.timestamp);
        g -= gasleft();
        console.log("GAS_MINT");
        console.log("gas_mint", g);
    }

    function test_GasDoi() public {
        _baViThe();
        bytes memory dl = _duLieuDoi(uint128(100 * E18), 0);
        vm.prank(dave);
        uint256 g = gasleft();
        router.thucThi(dl);
        g -= gasleft();
        console.log("GAS_DOI");
        console.log("gas_doi", g);
    }

    // Dùng cho vết lời gọi của mục "Thực hành: lần theo".
    function test_LanTheo() public {
        vm.prank(bob);
        posm.modifyLiquidities(_duLieuMint(13800, 13920, 10000 * E18, bob), block.timestamp);
    }

    // 9. TAKE_PORTION: trích 25 phần vạn lượng ra cho một địa chỉ thứ ba, trước khi người đổi rút phần còn lại
    function test_TrichPhan() public {
        _baViThe();
        bytes memory hd = abi.encodePacked(
            uint8(Actions.SWAP_EXACT_IN_SINGLE), uint8(Actions.TAKE_PORTION), uint8(Actions.SETTLE_ALL), uint8(Actions.TAKE_ALL)
        );
        bytes[] memory ts = new bytes[](4);
        ts[0] = abi.encode(IV4Router.ExactInputSingleParams(key, true, uint128(100 * E18), 0, bytes("")));
        ts[1] = abi.encode(cB, erin, uint256(25));
        ts[2] = abi.encode(cA, uint256(100 * E18));
        ts[3] = abi.encode(cB, uint256(385 * E18));
        uint256 b0 = tB.balanceOf(dave);
        uint256 e0 = tB.balanceOf(erin);
        vm.prank(dave);
        router.thucThi(_dongGoi(hd, ts));
        console.log("TRICH_PHAN");
        console.log("erin_nhan_B", tB.balanceOf(erin) - e0);
        console.log("dave_nhan_B", tB.balanceOf(dave) - b0);
    }
}
