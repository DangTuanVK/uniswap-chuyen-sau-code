// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
pragma abicoder v2;

import {console2 as console} from "forge-std/console2.sol";
import {Vm} from "forge-std/Vm.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";
import {IUnlockCallback} from "v4-core/interfaces/callback/IUnlockCallback.sol";
import {IHooks} from "v4-core/interfaces/IHooks.sol";
import {PoolKey} from "v4-core/types/PoolKey.sol";
import {PoolId} from "v4-core/types/PoolId.sol";
import {Currency} from "v4-core/types/Currency.sol";
import {BalanceDelta} from "v4-core/types/BalanceDelta.sol";
import {TransientStateLibrary} from "v4-core/libraries/TransientStateLibrary.sol";
import {StateLibrary} from "v4-core/libraries/StateLibrary.sol";
import {IUniswapV3Pool} from "v3-core/interfaces/IUniswapV3Pool.sol";
import {ISwapRouter} from "v3-periphery/interfaces/ISwapRouter.sol";
import {Test} from "forge-std/Test.sol";
import {IUniswapV3Factory} from "v3-core/interfaces/IUniswapV3Factory.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

// Ví dụ của chương 6: PoolManager của v4-core, một hợp đồng tự viết làm bên mở khóa, và sổ nợ tạm.
// Hợp đồng thử vừa là người dùng vừa là bên nhận lời gọi ngược unlockCallback.
// Chạy: forge test --match-path 'ch06/KeToanV4.t.sol' -vv
// Phần dựng v3 chép từ thuvien/v3/DungV3.sol: thư mục đó bị ghim ở EVM istanbul, còn tệp này cần cancun.
contract KeToanV4Test is Test, IUnlockCallback {
    using TransientStateLibrary for IPoolManager;
    using StateLibrary for IPoolManager;

    uint256 constant E18 = 1e18;
    uint160 constant Q96 = 2 ** 96;
    uint160 constant MIN_SQRT = 4295128739;
    uint160 constant MAX_SQRT = 1461446703485210103287273052203988822378723970342;
    int24 constant TICK_DUOI = -887220;
    int24 constant TICK_TREN = 887220;
    bytes32 constant CHU_KY_TRANSFER = keccak256("Transfer(address,address,uint256)");
    Currency constant ETH = Currency.wrap(address(0));

    // các kịch bản mà unlockCallback chạy
    uint8 constant KB_RONG = 0;
    uint8 constant KB_NAP = 1;
    uint8 constant KB_DOI_KHONG_TRA = 2;
    uint8 constant KB_HAI_CHANG = 3;
    uint8 constant KB_VAY = 4;
    uint8 constant KB_VAY_KHONG_TRA = 5;
    uint8 constant KB_ETH = 6;
    uint8 constant KB_NHAN_6909 = 7;
    uint8 constant KB_TRA_6909 = 8;
    uint8 constant KB_TRA_DU = 9;
    uint8 constant KB_CLEAR_SAI = 10;
    uint8 constant KB_QUEN_SYNC = 11;
    uint8 constant KB_TAI_NHAP = 12;
    uint8 constant KB_DOI_THUONG = 13;
    uint8 constant KB_ETH_SAI = 14;
    uint8 constant KB_DU_KHONG_XOA = 15;
    uint8 constant KB_HAI_CHANG_GON = 16;

    IPoolManager pm;
    IUniswapV3Factory nhaMayV3;
    address wethV3;
    ISwapRouter router3;
    TokenThu tA;
    TokenThu tB;
    TokenThu tC;
    Currency cA;
    Currency cB;
    Currency cC;
    PoolKey kAB;
    PoolKey kBC;
    PoolKey kEA; // ETH và token A

    receive() external payable {}

    function setUp() public {
        nhaMayV3 = IUniswapV3Factory(deployCode("UniswapV3Factory.sol:UniswapV3Factory"));
        wethV3 = deployCode("WETH9.sol:WETH9");
        pm = IPoolManager(deployCode("PoolManager.sol:PoolManager", abi.encode(address(this))));
        router3 = ISwapRouter(deployCode("SwapRouter.sol:SwapRouter", abi.encode(address(nhaMayV3), wethV3)));
        // ba token, đặt tên theo thứ tự địa chỉ tăng dần để A < B < C
        address[3] memory ds = [address(new TokenThu("x", "x")), address(new TokenThu("y", "y")), address(new TokenThu("z", "z"))];
        for (uint256 i = 0; i < 3; i++) {
            for (uint256 j = i + 1; j < 3; j++) {
                if (ds[j] < ds[i]) (ds[i], ds[j]) = (ds[j], ds[i]);
            }
        }
        (tA, tB, tC) = (TokenThu(ds[0]), TokenThu(ds[1]), TokenThu(ds[2]));
        (cA, cB, cC) = (Currency.wrap(ds[0]), Currency.wrap(ds[1]), Currency.wrap(ds[2]));
        vm.label(ds[0], "TokenA");
        vm.label(ds[1], "TokenB");
        vm.label(ds[2], "TokenC");
        vm.label(address(pm), "PoolManager");
        vm.label(address(router3), "SwapRouterV3");
        for (uint256 i = 0; i < 3; i++) {
            TokenThu(ds[i]).duc(address(this), 1_000_000 * E18);
            TokenThu(ds[i]).approve(address(router3), type(uint256).max);
        }
        vm.deal(address(this), 1000 ether);

        // ba pool v4, mức phí 0,3%, khoảng cách tick 60, không hook, giá 1; mỗi pool một vị thế phủ gần hết miền giá
        kAB = PoolKey(cA, cB, 3000, 60, IHooks(address(0)));
        kBC = PoolKey(cB, cC, 3000, 60, IHooks(address(0)));
        kEA = PoolKey(ETH, cA, 3000, 60, IHooks(address(0)));
        pm.initialize(kAB, Q96);
        pm.initialize(kBC, Q96);
        pm.initialize(kEA, Q96);
        pm.unlock(abi.encode(KB_NAP, abi.encode(kAB, int256(1000 * E18))));
        pm.unlock(abi.encode(KB_NAP, abi.encode(kBC, int256(1000 * E18))));
        pm.unlock(abi.encode(KB_NAP, abi.encode(kEA, int256(100 * E18))));

        // hai pool v3 cùng tham số, để so sánh
        _poolV3(ds[0], ds[1]);
        _poolV3(ds[1], ds[2]);
    }

    function _poolV3(address x, address y) internal returns (IUniswapV3Pool p) {
        p = IUniswapV3Pool(nhaMayV3.createPool(x, y, 3000));
        p.initialize(Q96);
        p.mint(address(this), TICK_DUOI, TICK_TREN, uint128(1000 * E18), abi.encode(x, y));
    }

    function uniswapV3MintCallback(uint256 no0, uint256 no1, bytes calldata data) external {
        (address x, address y) = abi.decode(data, (address, address));
        if (no0 > 0) TokenThu(x).duc(msg.sender, no0);
        if (no1 > 0) TokenThu(y).duc(msg.sender, no1);
    }

    // ---------------------------------------------------------------- lời gọi ngược

    function unlockCallback(bytes calldata data) external returns (bytes memory) {
        require(msg.sender == address(pm), "chi PoolManager");
        (uint8 kb, bytes memory ts) = abi.decode(data, (uint8, bytes));
        if (kb == KB_RONG) return _kbRong();
        if (kb == KB_NAP) return _kbNap(ts);
        if (kb == KB_DOI_KHONG_TRA) return _kbDoiKhongTra();
        if (kb == KB_HAI_CHANG) return _kbHaiChang();
        if (kb == KB_HAI_CHANG_GON) return _kbHaiChangGon();
        if (kb == KB_VAY) return _kbVay(true);
        if (kb == KB_VAY_KHONG_TRA) return _kbVay(false);
        if (kb == KB_ETH) return _kbEth();
        if (kb == KB_NHAN_6909) return _kbNhan6909();
        if (kb == KB_TRA_6909) return _kbTra6909(ts);
        if (kb == KB_TRA_DU) return _kbTraDu(5, 5);
        if (kb == KB_CLEAR_SAI) return _kbTraDu(5, 4);
        if (kb == KB_DU_KHONG_XOA) return _kbTraDu(5, 0);
        if (kb == KB_QUEN_SYNC) return _kbQuenSync();
        if (kb == KB_TAI_NHAP) return pm.unlock(abi.encode(KB_RONG, ""));
        if (kb == KB_DOI_THUONG) return _kbDoiThuong();
        if (kb == KB_ETH_SAI) return _kbEthSai();
        revert("kich ban la");
    }

    // ----- công cụ dùng trong lời gọi ngược -----

    function _doi(PoolKey memory k, bool zeroForOne, int256 luong) internal returns (BalanceDelta d) {
        d = pm.swap(k, IPoolManager.SwapParams(zeroForOne, luong, zeroForOne ? MIN_SQRT + 1 : MAX_SQRT - 1), "");
    }

    // Trả một khoản nợ: sync, chuyển token (hoặc gửi ETH kèm lời gọi), settle.
    function _tra(Currency c, uint256 luong) internal returns (uint256 daGhi) {
        pm.sync(c);
        if (Currency.unwrap(c) == address(0)) {
            daGhi = pm.settle{value: luong}();
        } else {
            TokenThu(Currency.unwrap(c)).transfer(address(pm), luong);
            daGhi = pm.settle();
        }
    }

    function _inSo(string memory nhan) internal view {
        console.log(
            string.concat(
                nhan,
                ": A ", vm.toString(pm.currencyDelta(address(this), cA)),
                " B ", vm.toString(pm.currencyDelta(address(this), cB)),
                " C ", vm.toString(pm.currencyDelta(address(this), cC))
            )
        );
        console.log(
            string.concat(
                "   ETH ", vm.toString(pm.currencyDelta(address(this), ETH)),
                " so_khoan_khac_0 ", vm.toString(pm.getNonzeroDeltaCount())
            )
        );
    }

    // ----- các kịch bản -----

    function _kbRong() internal view returns (bytes memory) {
        console.log("trong_callback_isUnlocked", pm.isUnlocked());
        console.log("trong_callback_o_khoa_tho", vm.toString(pm.exttload(0xc090fc4683624cfc3884e9d8de5eca132f2d0ec062aff75d43c0465d5ceeab23)));
        return abi.encode("xin chao");
    }

    function _kbNap(bytes memory ts) internal returns (bytes memory) {
        (PoolKey memory k, int256 L) = abi.decode(ts, (PoolKey, int256));
        (BalanceDelta d,) = pm.modifyLiquidity(k, IPoolManager.ModifyLiquidityParams(TICK_DUOI, TICK_TREN, L, bytes32(0)), "");
        _tra(k.currency0, uint256(uint128(-d.amount0())));
        _tra(k.currency1, uint256(uint128(-d.amount1())));
        return abi.encode(d.amount0(), d.amount1());
    }

    function _kbDoiKhongTra() internal returns (bytes memory) {
        _doi(kAB, true, -int256(10 * E18));
        _inSo("khong_tra");
        return "";
    }

    function _kbDoiThuong() internal returns (bytes memory) {
        BalanceDelta d = _doi(kAB, true, -int256(10 * E18));
        _tra(cA, 10 * E18);
        pm.take(cB, address(this), uint256(uint128(d.amount1())));
        return abi.encode(d.amount1());
    }

    function _kbHaiChang() internal returns (bytes memory) {
        _inSo("0_ban_dau");
        BalanceDelta d1 = _doi(kAB, true, -int256(10 * E18)); // A -> B
        console.log("chang_1_delta0", vm.toString(int256(d1.amount0())));
        console.log("chang_1_delta1", vm.toString(int256(d1.amount1())));
        _inSo("1_sau_chang_1");
        BalanceDelta d2 = _doi(kBC, true, -int256(d1.amount1())); // B -> C, dùng hết số B vừa được ghi có
        console.log("chang_2_delta0", vm.toString(int256(d2.amount0())));
        console.log("chang_2_delta1", vm.toString(int256(d2.amount1())));
        _inSo("2_sau_chang_2");
        uint256 daGhi = _tra(cA, 10 * E18);
        console.log("settle_tra_ve", daGhi);
        _inSo("3_sau_khi_tra_A");
        pm.take(cC, address(this), uint256(uint128(d2.amount1())));
        _inSo("4_sau_khi_nhan_C");
        return abi.encode(d2.amount1());
    }

    // Như _kbHaiChang nhưng không in gì, dùng để đo gas.
    function _kbHaiChangGon() internal returns (bytes memory) {
        BalanceDelta d1 = _doi(kAB, true, -int256(10 * E18));
        BalanceDelta d2 = _doi(kBC, true, -int256(d1.amount1()));
        _tra(cA, 10 * E18);
        pm.take(cC, address(this), uint256(uint128(d2.amount1())));
        return abi.encode(d2.amount1());
    }

    function _kbVay(bool tra) internal returns (bytes memory) {
        uint256 truoc = tA.balanceOf(address(this));
        pm.take(cA, address(this), 500 * E18);
        console.log("vay_so_du_A_tang", tA.balanceOf(address(this)) - truoc);
        _inSo("vay_sau_take");
        if (tra) {
            _tra(cA, 500 * E18);
            _inSo("vay_sau_khi_tra");
        }
        return "";
    }

    function _kbEth() internal returns (bytes memory) {
        BalanceDelta d = _doi(kEA, true, -int256(1 ether)); // ETH -> A
        _inSo("eth_sau_doi");
        uint256 daGhi = _tra(ETH, 1 ether);
        console.log("eth_settle_tra_ve", daGhi);
        pm.take(cA, address(this), uint256(uint128(d.amount1())));
        // chiều ngược: A -> ETH, nhận ETH bằng take
        BalanceDelta e = _doi(kEA, false, -int256(1 * E18));
        _tra(cA, 1 * E18);
        pm.take(ETH, address(this), uint256(uint128(e.amount0())));
        _inSo("eth_cuoi");
        return abi.encode(d.amount1(), e.amount0());
    }

    function _kbEthSai() internal returns (bytes memory) {
        _doi(kAB, true, -int256(1 * E18));
        pm.sync(cA);
        pm.settle{value: 1}(); // gửi ETH trong khi loại tiền đang được sync là token A
        return "";
    }

    function _kbNhan6909() internal returns (bytes memory) {
        BalanceDelta d = _doi(kAB, true, -int256(10 * E18));
        _tra(cA, 10 * E18);
        uint256 nhan = uint256(uint128(d.amount1()));
        pm.mint(address(this), uint256(uint160(Currency.unwrap(cB))), nhan); // nhận B dưới dạng số dư ERC-6909
        return abi.encode(nhan);
    }

    function _kbTra6909(bytes memory ts) internal returns (bytes memory) {
        uint256 coB = abi.decode(ts, (uint256));
        BalanceDelta d = _doi(kAB, false, -int256(coB)); // B -> A
        pm.burn(address(this), uint256(uint160(Currency.unwrap(cB))), coB); // trả B bằng số dư ERC-6909
        uint256 nhan = uint256(uint128(d.amount0()));
        pm.mint(address(this), uint256(uint160(Currency.unwrap(cA))), nhan); // nhận A cũng dưới dạng số dư
        return abi.encode(nhan);
    }

    // Trả dư `du` đơn vị nhỏ nhất, sau đó gọi clear với `xoa` đơn vị (0: không gọi).
    function _kbTraDu(uint256 du, uint256 xoa) internal returns (bytes memory) {
        BalanceDelta d = _doi(kAB, true, -int256(10 * E18));
        _tra(cA, 10 * E18 + du);
        pm.take(cB, address(this), uint256(uint128(d.amount1())));
        _inSo("tra_du_truoc_clear");
        if (xoa > 0) {
            pm.clear(cA, xoa);
            _inSo("tra_du_sau_clear");
        }
        return "";
    }

    function _kbQuenSync() internal returns (bytes memory) {
        BalanceDelta d = _doi(kAB, true, -int256(10 * E18));
        uint256 soDuTruoc = tA.balanceOf(address(pm));
        tA.transfer(address(pm), 10 * E18); // chuyển mà không gọi sync trước
        uint256 daGhi = pm.settle();
        console.log("quen_sync_settle_tra_ve", daGhi);
        _inSo("quen_sync_sau_settle");
        daGhi = _tra(cA, 10 * E18); // trả lại cho đúng cách
        console.log("quen_sync_lan_hai_settle_tra_ve", daGhi);
        pm.take(cB, address(this), uint256(uint128(d.amount1())));
        console.log("quen_sync_PoolManager_nhan_A", tA.balanceOf(address(pm)) - soDuTruoc);
        return "";
    }

    // ---------------------------------------------------------------- các phép thử

    function _demChuyen(Vm.Log[] memory nk) internal pure returns (uint256 n) {
        for (uint256 i = 0; i < nk.length; i++) {
            if (nk[i].topics.length == 3 && nk[i].topics[0] == CHU_KY_TRANSFER) n++;
        }
    }

    // 1. khóa và mở khóa
    function test_Khoa() public {
        console.log("KHOA");
        console.log("ngoai_callback_isUnlocked", pm.isUnlocked());
        IPoolManager.SwapParams memory sp = IPoolManager.SwapParams(true, -int256(E18), MIN_SQRT + 1);
        vm.expectRevert(IPoolManager.ManagerLocked.selector);
        pm.swap(kAB, sp, "");
        vm.expectRevert(IPoolManager.ManagerLocked.selector);
        pm.take(cA, address(this), 1);
        vm.expectRevert(IPoolManager.ManagerLocked.selector);
        pm.settle();
        vm.expectRevert(IPoolManager.ManagerLocked.selector);
        pm.mint(address(this), 1, 1);
        vm.expectRevert(IPoolManager.ManagerLocked.selector);
        pm.clear(cA, 1);
        pm.sync(cA); // sync không cần mở khóa
        console.log("sync_ngoai_callback_loai_tien_la_A", Currency.unwrap(pm.getSyncedCurrency()) == address(tA));
        console.log("sync_ngoai_callback_du_tru", pm.getSyncedReserves());
        bytes memory kq = pm.unlock(abi.encode(KB_RONG, ""));
        console.log("unlock_tra_ve", abi.decode(kq, (string)));
        console.log("sau_unlock_isUnlocked", pm.isUnlocked());
        vm.expectRevert(IPoolManager.AlreadyUnlocked.selector);
        pm.unlock(abi.encode(KB_TAI_NHAP, ""));
        vm.prank(address(0xBEEF)); // một tài khoản thường không có hàm unlockCallback
        vm.expectRevert();
        pm.unlock("");
        console.log("o_Unlocked_dung_cong_thuc", bytes32(uint256(keccak256("Unlocked")) - 1) == 0xc090fc4683624cfc3884e9d8de5eca132f2d0ec062aff75d43c0465d5ceeab23);
        console.log("o_NonzeroDeltaCount_dung_cong_thuc", bytes32(uint256(keccak256("NonzeroDeltaCount")) - 1) == 0x7d4b3164c6e45b97e7d87b7125a44c5828d005af88f9d751cfd78729c5d99a0b);
    }

    // 2. kết thúc khi sổ chưa về 0
    function test_ConNo() public {
        console.log("CON_NO");
        vm.expectRevert(IPoolManager.CurrencyNotSettled.selector);
        pm.unlock(abi.encode(KB_DOI_KHONG_TRA, ""));
        vm.expectRevert(IPoolManager.CurrencyNotSettled.selector);
        pm.unlock(abi.encode(KB_VAY_KHONG_TRA, ""));
        vm.expectRevert(IPoolManager.CurrencyNotSettled.selector);
        pm.unlock(abi.encode(KB_DU_KHONG_XOA, ""));
        vm.expectRevert(IPoolManager.MustClearExactPositiveDelta.selector);
        pm.unlock(abi.encode(KB_CLEAR_SAI, ""));
        vm.expectRevert(IPoolManager.NonzeroNativeValue.selector);
        pm.unlock(abi.encode(KB_ETH_SAI, ""));
        console.log("nam_giao_dich_bi_huy_dung_ma_loi", true);
    }

    // 3. đổi qua hai pool: sổ nợ từng bước, số lần chuyển token, so với v3
    function test_HaiChang() public {
        console.log("HAI_CHANG");
        uint256 a0 = tA.balanceOf(address(this));
        uint256 c0 = tC.balanceOf(address(this));
        uint256 b0 = tB.balanceOf(address(pm));
        vm.recordLogs();
        uint256 g = gasleft();
        bytes memory kq = pm.unlock(abi.encode(KB_HAI_CHANG, ""));
        g -= gasleft();
        uint256 n4 = _demChuyen(vm.getRecordedLogs());
        console.log("v4_C_nhan", uint256(uint128(abi.decode(kq, (int128)))));
        console.log("v4_A_tra", a0 - tA.balanceOf(address(this)));
        console.log("v4_C_tang", tC.balanceOf(address(this)) - c0);
        console.log("v4_so_du_B_cua_PoolManager_doi", tB.balanceOf(address(pm)) == b0 ? "khong" : "co");
        console.log("v4_so_lan_chuyen_ERC20", n4);

        c0 = tC.balanceOf(address(this));
        vm.recordLogs();
        g = gasleft();
        uint256 ra = router3.exactInput(
            ISwapRouter.ExactInputParams(
                abi.encodePacked(address(tA), uint24(3000), address(tB), uint24(3000), address(tC)), address(this), block.timestamp, 10 * E18, 0
            )
        );
        g -= gasleft();
        uint256 n3 = _demChuyen(vm.getRecordedLogs());
        console.log("v3_C_nhan", ra);
        console.log("v3_so_lan_chuyen_ERC20", n3);
    }

    // 3b. đo gas, không in gì trong lời gọi ngược. Mỗi phép đo chạy trong một phép thử riêng,
    // từ cùng trạng thái sau setUp.
    function test_GasHaiChangV4() public {
        uint256 g = gasleft();
        pm.unlock(abi.encode(KB_HAI_CHANG_GON, ""));
        g -= gasleft();
        console.log("GAS_HAI_CHANG_V4");
        console.log("v4_gas_hai_chang", g);
    }

    function test_GasHaiChangV3() public {
        bytes memory duong = abi.encodePacked(address(tA), uint24(3000), address(tB), uint24(3000), address(tC));
        uint256 g = gasleft();
        router3.exactInput(ISwapRouter.ExactInputParams(duong, address(this), block.timestamp, 10 * E18, 0));
        g -= gasleft();
        console.log("GAS_HAI_CHANG_V3");
        console.log("v3_gas_hai_chang", g);
    }

    function test_GasMotChangV4() public {
        vm.recordLogs();
        uint256 g = gasleft();
        pm.unlock(abi.encode(KB_DOI_THUONG, ""));
        g -= gasleft();
        console.log("GAS_MOT_CHANG_V4");
        console.log("v4_so_lan_chuyen_ERC20", _demChuyen(vm.getRecordedLogs()));
        console.log("v4_gas_mot_chang", g);
    }

    function test_GasMotChangV3() public {
        vm.recordLogs();
        uint256 g = gasleft();
        router3.exactInputSingle(ISwapRouter.ExactInputSingleParams(address(tA), address(tB), 3000, address(this), block.timestamp, 10 * E18, 0, 0));
        g -= gasleft();
        console.log("GAS_MOT_CHANG_V3");
        console.log("v3_so_lan_chuyen_ERC20", _demChuyen(vm.getRecordedLogs()));
        console.log("v3_gas_mot_chang", g);
    }

    // 4. vay và trả trong một lần mở khóa
    function test_Vay() public {
        console.log("VAY");
        uint256 a0 = tA.balanceOf(address(this));
        uint256 p0 = tA.balanceOf(address(pm));
        pm.unlock(abi.encode(KB_VAY, ""));
        console.log("nguoi_vay_mat_A", a0 - tA.balanceOf(address(this)));
        console.log("PoolManager_them_A", tA.balanceOf(address(pm)) - p0);
        console.log("PoolManager_giu_A", p0);
    }

    // 5. ETH gốc
    function test_ETH() public {
        console.log("ETH");
        uint256 e0 = address(this).balance;
        uint256 pe0 = address(pm).balance;
        console.log("PoolManager_giu_ETH", pe0);
        bytes memory kq = pm.unlock(abi.encode(KB_ETH, ""));
        (int128 nhanA, int128 nhanETH) = abi.decode(kq, (int128, int128));
        console.log("doi_1_ETH_nhan_A", uint256(uint128(nhanA)));
        console.log("doi_1_A_nhan_ETH", uint256(uint128(nhanETH)));
        console.log("ETH_cua_nguoi_dung_doi", vm.toString(int256(address(this).balance) - int256(e0)));
        console.log("ETH_cua_PoolManager_doi", vm.toString(int256(address(pm).balance) - int256(pe0)));
    }

    // 6. số dư ERC-6909 thay cho việc rút và nạp token
    function test_Claims6909() public {
        console.log("CLAIMS_6909");
        uint256 idA = uint256(uint160(address(tA)));
        uint256 idB = uint256(uint160(address(tB)));
        uint256 pB = tB.balanceOf(address(pm));
        vm.recordLogs();
        uint256 g = gasleft();
        bytes memory kq = pm.unlock(abi.encode(KB_NHAN_6909, ""));
        g -= gasleft();
        uint256 coB = abi.decode(kq, (uint256));
        console.log("lan_1_so_lan_chuyen_ERC20", _demChuyen(vm.getRecordedLogs()));
        console.log("lan_1_gas", g);
        console.log("so_du_6909_B", pm.balanceOf(address(this), idB));
        console.log("B_cua_PoolManager_doi", tB.balanceOf(address(pm)) == pB ? "khong" : "co");
        vm.recordLogs();
        g = gasleft();
        kq = pm.unlock(abi.encode(KB_TRA_6909, abi.encode(coB)));
        g -= gasleft();
        console.log("lan_2_so_lan_chuyen_ERC20", _demChuyen(vm.getRecordedLogs()));
        console.log("lan_2_gas", g);
        console.log("so_du_6909_B_sau", pm.balanceOf(address(this), idB));
        console.log("so_du_6909_A_sau", pm.balanceOf(address(this), idA));
        // số dư ERC-6909 chuyển được như một token
        pm.transfer(address(0xBEEF), idA, 1 * E18);
        console.log("so_du_6909_A_cua_nguoi_nhan", pm.balanceOf(address(0xBEEF), idA));
    }

    // 7. trả dư và clear; chuyển token mà quên sync
    function test_TraDuVaQuenSync() public {
        console.log("TRA_DU");
        pm.unlock(abi.encode(KB_TRA_DU, ""));
        console.log("QUEN_SYNC");
        pm.unlock(abi.encode(KB_QUEN_SYNC, ""));
    }

    // 8. đọc trạng thái từ ngoài
    function test_DocTrangThai() public view {
        console.log("DOC_TRANG_THAI");
        PoolId id = kAB.toId();
        console.log("poolId", vm.toString(PoolId.unwrap(id)));
        console.log("poolId_la_keccak_cua_khoa", PoolId.unwrap(id) == keccak256(abi.encode(kAB)));
        bytes32 o = keccak256(abi.encode(id, uint256(6)));
        console.log("o_trang_thai_pool", vm.toString(o));
        console.log("slot0_tho", vm.toString(pm.extsload(o)));
        (uint160 s, int24 tick, uint24 phiGT, uint24 phiLP) = pm.getSlot0(id);
        console.log("slot0_sqrtPriceX96", uint256(s));
        console.log("slot0_tick", vm.toString(tick));
        console.log("slot0_protocolFee", uint256(phiGT));
        console.log("slot0_lpFee", uint256(phiLP));
        console.log("liquidity_tho", vm.toString(pm.extsload(bytes32(uint256(o) + 3))));
        console.log("liquidity", uint256(pm.getLiquidity(id)));
        console.log("so_du_A_cua_PoolManager", tA.balanceOf(address(pm)));
        console.log("so_du_B_cua_PoolManager", tB.balanceOf(address(pm)));
        console.log("so_du_C_cua_PoolManager", tC.balanceOf(address(pm)));
        console.log("so_du_ETH_cua_PoolManager", address(pm).balance);
        console.log("kich_thuoc_ma_PoolManager", address(pm).code.length);
    }

    // 9. chi phí tạo pool: v3 triển khai một hợp đồng, v4 ghi một mục trong ánh xạ
    function test_TaoPool() public {
        console.log("TAO_POOL");
        uint256 g = gasleft();
        IUniswapV3Pool p3 = IUniswapV3Pool(nhaMayV3.createPool(address(tA), address(tC), 3000));
        p3.initialize(Q96);
        g -= gasleft();
        console.log("v3_gas_tao_va_khoi_tao", g);
        console.log("v3_kich_thuoc_ma_pool", address(p3).code.length);
        PoolKey memory k = PoolKey(cA, cC, 3000, 60, IHooks(address(0)));
        g = gasleft();
        pm.initialize(k, Q96);
        g -= gasleft();
        console.log("v4_gas_khoi_tao", g);
        vm.expectRevert();
        pm.initialize(k, Q96); // đã có
        // khác v3: bất kỳ cặp (phí, khoảng cách tick) nào cũng tạo được
        pm.initialize(PoolKey(cA, cC, 1234, 7, IHooks(address(0))), Q96);
        console.log("v4_pool_phi_1234_khoang_cach_7", true);
    }

    // Dùng cho vết lời gọi của mục "Thực hành: lần theo".
    function test_LanTheo() public {
        pm.unlock(abi.encode(KB_DOI_THUONG, ""));
    }
}
