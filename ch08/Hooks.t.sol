// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {console2 as console} from "forge-std/console2.sol";
import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";
import {IUnlockCallback} from "v4-core/interfaces/callback/IUnlockCallback.sol";
import {IHooks} from "v4-core/interfaces/IHooks.sol";
import {Hooks} from "v4-core/libraries/Hooks.sol";
import {CustomRevert} from "v4-core/libraries/CustomRevert.sol";
import {PoolKey} from "v4-core/types/PoolKey.sol";
import {PoolId} from "v4-core/types/PoolId.sol";
import {Currency} from "v4-core/types/Currency.sol";
import {BalanceDelta} from "v4-core/types/BalanceDelta.sol";
import {TransientStateLibrary} from "v4-core/libraries/TransientStateLibrary.sol";
import {StateLibrary} from "v4-core/libraries/StateLibrary.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";
import {HookGhi, HookPhiTheoCo, HookHoaHong, HookLenhGioiHan, HookHong, HookTiGiaCoDinh, HookPhiRut} from "./HookCuaSach.sol";

// Ví dụ của chương 8: năm hook của sách trên PoolManager thật. Hợp đồng thử là người gọi (vai router).
// Chạy: forge test --match-path 'ch08/Hooks.t.sol' -vv
contract HooksTest is Test, IUnlockCallback {
    using TransientStateLibrary for IPoolManager;
    using StateLibrary for IPoolManager;

    uint256 constant E18 = 1e18;
    uint160 constant Q96 = 2 ** 96;
    uint160 constant MIN_SQRT = 4295128739;
    uint160 constant MAX_SQRT = 1461446703485210103287273052203988822378723970342;
    int24 constant TICK_DUOI = -887220;
    int24 constant TICK_TREN = 887220;
    uint24 constant PHI_DONG = 0x800000;
    uint8 constant L_SUA = 1;
    uint8 constant L_DOI = 2;
    uint8 constant L_TANG = 3;

    IPoolManager pm;
    TokenThu tA;
    TokenThu tB;
    Currency cA;
    Currency cB;
    address alice = address(0xA11CE);

    function setUp() public {
        pm = IPoolManager(deployCode("PoolManager.sol:PoolManager", abi.encode(address(this))));
        TokenThu x = new TokenThu("x", "x");
        TokenThu y = new TokenThu("y", "y");
        (tA, tB) = address(x) < address(y) ? (x, y) : (y, x);
        (cA, cB) = (Currency.wrap(address(tA)), Currency.wrap(address(tB)));
        vm.label(address(tA), "TokenA");
        vm.label(address(tB), "TokenB");
        vm.label(address(pm), "PoolManager");
        vm.label(alice, "Alice");
        tA.duc(address(this), 1_000_000 * E18);
        tB.duc(address(this), 1_000_000 * E18);
        tA.duc(alice, 1000 * E18);
    }

    // ---------------------------------------------------------------- triển khai hook tại địa chỉ có cờ

    // Tìm salt để CREATE2 từ hợp đồng này cho ra địa chỉ có 14 bit thấp bằng `co`, và triển khai.
    function _trienKhai(bytes memory maKhoiTao, uint160 co) internal returns (address hook, uint256 salt) {
        bytes32 bam = keccak256(maKhoiTao);
        for (salt = 0;; salt++) {
            hook = address(uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), address(this), bytes32(salt), bam)))));
            if (uint160(hook) & Hooks.ALL_HOOK_MASK == co) break;
        }
        address that;
        assembly {
            that := create2(0, add(maKhoiTao, 0x20), mload(maKhoiTao), salt)
        }
        require(that == hook, "dia chi khac du tinh");
    }

    function _ma(bytes memory maTao) internal view returns (bytes memory) {
        return abi.encodePacked(maTao, abi.encode(address(pm)));
    }

    // Pool giá 1, khoảng cách tick 60, một vị thế L = 1000 trên gần hết miền giá.
    function _taoPool(uint24 phi, address hook) internal returns (PoolKey memory k) {
        k = PoolKey(cA, cB, phi, 60, IHooks(hook));
        pm.initialize(k, Q96);
        _sua(k, TICK_DUOI, TICK_TREN, int256(1000 * E18), bytes32(0));
    }

    // ---------------------------------------------------------------- lời gọi ngược (như chương 7)

    function unlockCallback(bytes calldata data) external returns (bytes memory kq) {
        require(msg.sender == address(pm), "chi PoolManager");
        (uint8 loai, bytes memory ts) = abi.decode(data, (uint8, bytes));
        PoolKey memory k;
        if (loai == L_SUA) {
            int24 duoi;
            int24 tren;
            int256 dL;
            bytes32 salt;
            (k, duoi, tren, dL, salt) = abi.decode(ts, (PoolKey, int24, int24, int256, bytes32));
            (BalanceDelta d, BalanceDelta phi) = pm.modifyLiquidity(k, IPoolManager.ModifyLiquidityParams(duoi, tren, dL, salt), "");
            kq = abi.encode(d.amount0(), d.amount1(), phi.amount0(), phi.amount1());
        } else if (loai == L_DOI) {
            bool zfo;
            int256 luong;
            (k, zfo, luong) = abi.decode(ts, (PoolKey, bool, int256));
            BalanceDelta d = pm.swap(k, IPoolManager.SwapParams(zfo, luong, zfo ? MIN_SQRT + 1 : MAX_SQRT - 1), "");
            kq = abi.encode(d.amount0(), d.amount1());
        } else {
            uint256 a0;
            uint256 a1;
            (k, a0, a1) = abi.decode(ts, (PoolKey, uint256, uint256));
            pm.donate(k, a0, a1, "");
        }
        _tatToan(k.currency0);
        _tatToan(k.currency1);
    }

    function _tatToan(Currency c) internal {
        int256 d = pm.currencyDelta(address(this), c);
        if (d < 0) {
            pm.sync(c);
            TokenThu(Currency.unwrap(c)).transfer(address(pm), uint256(-d));
            pm.settle();
        } else if (d > 0) {
            pm.take(c, address(this), uint256(d));
        }
    }

    function _sua(PoolKey memory k, int24 duoi, int24 tren, int256 dL, bytes32 salt) internal returns (int128 d0, int128 d1) {
        bytes memory kq = pm.unlock(abi.encode(L_SUA, abi.encode(k, duoi, tren, dL, salt)));
        (d0, d1,,) = abi.decode(kq, (int128, int128, int128, int128));
    }

    function _doi(PoolKey memory k, bool zfo, int256 luong) internal returns (int128 d0, int128 d1) {
        bytes memory kq = pm.unlock(abi.encode(L_DOI, abi.encode(k, zfo, luong)));
        (d0, d1) = abi.decode(kq, (int128, int128));
    }

    function goiDoi(PoolKey memory k, bool zfo, int256 luong) external returns (int128, int128) {
        return _doi(k, zfo, luong);
    }

    function goiSua(PoolKey memory k, int256 dL) external {
        _sua(k, TICK_DUOI, TICK_TREN, dL, bytes32(0));
    }

    // ---------------------------------------------------------------- các phép thử

    function _inDiaChi(string memory ten, address hook, uint256 salt) internal pure {
        console.log(string.concat(ten, "_dia_chi"), hook);
        console.log(string.concat(ten, "_salt"), salt);
        console.log(string.concat(ten, "_14_bit_thap"), uint256(uint160(hook) & Hooks.ALL_HOOK_MASK));
    }

    function _trienKhaiVaIn(string memory ten, bytes memory maTao, uint160 co) internal returns (address h) {
        uint256 salt;
        (h, salt) = _trienKhai(_ma(maTao), co);
        _inDiaChi(ten, h, salt);
        console.log(string.concat(ten, "_bam_ma_khoi_tao"), vm.toString(keccak256(_ma(maTao))));
    }

    // 1. quyền nằm trong địa chỉ
    function test_DiaChi() public {
        console.log("DIA_CHI");
        console.log("nguoi_trien_khai", address(this));
        address h1 = _trienKhaiVaIn("ghi", type(HookGhi).creationCode, uint160(0x3ff0)); // mười cờ hành động
        _trienKhaiVaIn("phi", type(HookPhiTheoCo).creationCode, Hooks.AFTER_INITIALIZE_FLAG | Hooks.BEFORE_SWAP_FLAG);
        _trienKhaiVaIn("hoa_hong", type(HookHoaHong).creationCode, Hooks.AFTER_SWAP_FLAG | Hooks.AFTER_SWAP_RETURNS_DELTA_FLAG);
        _trienKhaiVaIn("lenh", type(HookLenhGioiHan).creationCode, Hooks.AFTER_SWAP_FLAG);
        // cùng hai token, cùng phí, khác hook: hai pool khác nhau
        console.log("poolId_khong_hook", vm.toString(PoolId.unwrap(PoolKey(cA, cB, 3000, 60, IHooks(address(0))).toId())));
        console.log("poolId_hook_ghi", vm.toString(PoolId.unwrap(PoolKey(cA, cB, 3000, 60, IHooks(h1)).toId())));
    }

    // 1b. địa chỉ sai
    function test_DiaChiSai() public {
        console.log("DIA_CHI_SAI");
        // triển khai ở một địa chỉ bất kỳ: hàm khởi tạo từ chối
        vm.expectRevert();
        new HookPhiTheoCo(pm);
        console.log("trien_khai_bang_new_bi_tu_choi", true);
        // cùng mã, tìm salt cho một bộ cờ thiếu AFTER_INITIALIZE: create2 trả về địa chỉ 0
        bytes memory ma = _ma(type(HookPhiTheoCo).creationCode);
        bytes32 bam = keccak256(ma);
        uint256 salt;
        for (salt = 0;; salt++) {
            address a = address(uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), address(this), bytes32(salt), bam)))));
            if (uint160(a) & Hooks.ALL_HOOK_MASK == Hooks.BEFORE_SWAP_FLAG) break;
        }
        address that;
        assembly {
            that := create2(0, add(ma, 0x20), mload(ma), salt)
        }
        console.log("trien_khai_sai_co_tra_ve_dia_chi_0", that == address(0));
        // khóa của pool bị từ chối khi địa chỉ hook không hợp lệ
        vm.expectRevert();
        pm.initialize(PoolKey(cA, cB, 3000, 60, IHooks(address(uint160(0x10000)))), Q96); // không cờ nào, phí tĩnh
        vm.expectRevert();
        pm.initialize(PoolKey(cA, cB, 3000, 60, IHooks(address(uint160(0x10000 | 4)))), Q96); // có cờ trả delta, thiếu AFTER_SWAP
        vm.expectRevert();
        pm.initialize(PoolKey(cA, cB, PHI_DONG, 60, IHooks(address(0))), Q96); // phí động, không hook
        console.log("ba_khoa_khong_hop_le_bi_tu_choi", true);
    }

    // 2. thứ tự và người gửi của mười lời gọi
    function test_ThuTuGoi() public {
        (address h,) = _trienKhai(_ma(type(HookGhi).creationCode), uint160(0x3ff0));
        vm.label(h, "HookGhi");
        PoolKey memory k = PoolKey(cA, cB, 3000, 60, IHooks(h));
        vm.recordLogs();
        pm.initialize(k, Q96);
        _sua(k, TICK_DUOI, TICK_TREN, int256(1000 * E18), bytes32(0));
        _doi(k, true, -int256(10 * E18));
        pm.unlock(abi.encode(L_TANG, abi.encode(k, uint256(E18), uint256(0))));
        _sua(k, TICK_DUOI, TICK_TREN, 0, bytes32(0)); // chỉ thu phí
        _sua(k, TICK_DUOI, TICK_TREN, -int256(1000 * E18), bytes32(0));
        Vm.Log[] memory nk = vm.getRecordedLogs();
        console.log("THU_TU_GOI");
        bytes32 chuKy = keccak256("Goi(string,address)");
        uint256 n;
        for (uint256 i = 0; i < nk.length; i++) {
            if (nk[i].emitter == h && nk[i].topics[0] == chuKy) {
                (string memory ten, address s) = abi.decode(nk[i].data, (string, address));
                n++;
                console.log(string.concat(vm.toString(n), " ", ten, s == address(this) ? " sender=hop_dong_thu" : " sender=khac"));
            }
        }
        console.log("so_lan_goi", HookGhi(h).soLanGoi());
    }

    // 3. phí theo cỡ lệnh, qua giá trị ghi đè của beforeSwap
    function test_PhiTheoCo() public {
        (address h,) = _trienKhai(_ma(type(HookPhiTheoCo).creationCode), Hooks.AFTER_INITIALIZE_FLAG | Hooks.BEFORE_SWAP_FLAG);
        PoolKey memory k = _taoPool(PHI_DONG, h);
        console.log("PHI_THEO_CO");
        (,,, uint24 phiLuu) = pm.getSlot0(k.toId());
        console.log("lpFee_trong_slot0", uint256(phiLuu));
        int256[3] memory ds = [int256(1 * E18), int256(50 * E18), int256(200 * E18)];
        for (uint256 i = 0; i < 3; i++) {
            uint256 trang = vm.snapshotState();
            vm.recordLogs();
            (, int128 d1) = _doi(k, true, -ds[i]);
            Vm.Log[] memory nk = vm.getRecordedLogs();
            uint24 phiSuKien;
            for (uint256 j = 0; j < nk.length; j++) {
                if (nk[j].emitter == address(pm) && nk[j].topics[0] == keccak256("Swap(bytes32,address,int128,int128,uint160,uint128,int24,uint24)")) {
                    (,,,,, phiSuKien) = abi.decode(nk[j].data, (int128, int128, uint160, uint128, int24, uint24));
                }
            }
            console.log(string.concat("doi_", vm.toString(uint256(ds[i]) / E18), "_A_nhan_B ", vm.toString(int256(d1)), " phi_trong_su_kien ", vm.toString(uint256(phiSuKien))));
            vm.revertToState(trang);
        }
        (,,, phiLuu) = pm.getSlot0(k.toId());
        console.log("lpFee_trong_slot0_sau", uint256(phiLuu));
        // một hook khác pool không đặt được phí của pool này
        vm.prank(address(0xBAD));
        vm.expectRevert(IPoolManager.UnauthorizedDynamicLPFeeUpdate.selector);
        pm.updateDynamicLPFee(k, 1);
    }

    // 4. hoa hồng: hook đổi lượng mà người gọi nhận hoặc trả
    function test_HoaHong() public {
        (address h,) = _trienKhai(_ma(type(HookHoaHong).creationCode), Hooks.AFTER_SWAP_FLAG | Hooks.AFTER_SWAP_RETURNS_DELTA_FLAG);
        PoolKey memory k = _taoPool(3000, h);
        PoolKey memory k0 = _taoPool(3000, address(0));
        console.log("HOA_HONG");
        (int128 a0, int128 a1) = _doi(k0, true, -int256(10 * E18));
        console.log(string.concat("khong_hook_vao_co_dinh: ", vm.toString(int256(a0)), " ", vm.toString(int256(a1))));
        (int128 d0, int128 d1) = _doi(k, true, -int256(10 * E18));
        console.log(string.concat("co_hook_vao_co_dinh: ", vm.toString(int256(d0)), " ", vm.toString(int256(d1))));
        console.log("hook_giu_B", tB.balanceOf(h));
        console.log("hook_giu_A", tA.balanceOf(h));
        uint256 trang = vm.snapshotState();
        (a0, a1) = _doi(k0, true, int256(5 * E18));
        console.log(string.concat("khong_hook_ra_co_dinh: ", vm.toString(int256(a0)), " ", vm.toString(int256(a1))));
        vm.revertToState(trang);
        uint256 truocA = tA.balanceOf(h);
        (d0, d1) = _doi(k, true, int256(5 * E18));
        console.log(string.concat("co_hook_ra_co_dinh: ", vm.toString(int256(d0)), " ", vm.toString(int256(d1))));
        console.log("hook_them_A", tA.balanceOf(h) - truocA);
    }

    // 5. lệnh giới hạn
    function test_LenhGioiHan() public {
        (address h,) = _trienKhai(_ma(type(HookLenhGioiHan).creationCode), Hooks.AFTER_SWAP_FLAG);
        vm.label(h, "HookLenhGioiHan");
        HookLenhGioiHan lg = HookLenhGioiHan(h);
        PoolKey memory k = _taoPool(3000, h);
        console.log("LENH_GIOI_HAN");
        vm.startPrank(alice);
        tA.approve(h, type(uint256).max);
        uint256 id = lg.dat(k, 60, uint128(1000 * E18)); // bán A trong khoảng tick [60, 120)
        uint256 id2 = lg.dat(k, 600, uint128(1000 * E18)); // lệnh thứ hai, xa hơn
        vm.stopPrank();
        console.log("alice_gui_A_hai_lenh", 1000 * E18 - tA.balanceOf(alice));
        console.log("pool_liquidity", uint256(pm.getLiquidity(k.toId())));
        // lệnh đổi nhỏ: giá chưa qua hết khoảng của lệnh một
        _doi(k, false, -int256(4 * E18));
        (, int24 tick,,) = pm.getSlot0(k.toId());
        (,,,, bool khop,,) = lg.cacLenh(id);
        console.log(string.concat("sau_doi_4_B: tick ", vm.toString(tick), khop ? " da_khop" : " chua_khop"));
        // lệnh đổi lớn hơn: giá qua tick 120
        vm.recordLogs();
        _doi(k, false, -int256(8 * E18));
        (, tick,,) = pm.getSlot0(k.toId());
        uint256 nhan1;
        (,,,, khop,, nhan1) = lg.cacLenh(id);
        console.log(string.concat("sau_doi_them_8_B: tick ", vm.toString(tick), khop ? " da_khop" : " chua_khop"));
        console.log("lenh_1_nhan_B", nhan1);
        console.log("hook_so_du_6909_B", pm.balanceOf(h, uint256(uint160(address(tB)))));
        console.log("pool_liquidity_sau_khop", uint256(pm.getLiquidity(k.toId())));
        (,,,, khop,,) = lg.cacLenh(id2);
        console.log("lenh_2_da_khop", khop);
        // Alice rút lệnh một (đã khớp) và hủy lệnh hai (chưa khớp)
        uint256 a0 = tA.balanceOf(alice);
        vm.startPrank(alice);
        lg.rut(id);
        console.log("alice_nhan_B_tu_lenh_1", tB.balanceOf(alice));
        lg.rut(id2);
        vm.stopPrank();
        console.log("alice_nhan_lai_A_tu_lenh_2", tA.balanceOf(alice) - a0);
        vm.expectRevert(HookLenhGioiHan.KhongPhaiChu.selector);
        lg.rut(id);
    }

    // 6. hook hỏng: từ chối, trả sai bộ chọn, khóa thanh khoản
    function test_HookHong() public {
        (address h,) = _trienKhai(_ma(type(HookHong).creationCode), Hooks.BEFORE_SWAP_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG);
        vm.label(h, "HookHong");
        PoolKey memory k = _taoPool(3000, h);
        console.log("HOOK_HONG");
        _doi(k, true, -int256(E18));
        console.log("che_do_0_doi_duoc", true);
        HookHong(h).datCheDo(1);
        try this.goiDoi(k, true, -int256(E18)) {
            console.log("khong_mong_doi");
        } catch (bytes memory loi) {
            console.log("che_do_1_bon_byte_dau", vm.toString(bytes4(loi)));
            console.log("la_WrappedError", bytes4(loi) == CustomRevert.WrappedError.selector);
            console.log("do_dai_du_lieu_loi", loi.length);
            console.log("du_lieu_loi", vm.toString(loi));
        }
        try this.goiSua(k, -int256(1000 * E18)) {
            console.log("khong_mong_doi");
        } catch (bytes memory loi) {
            console.log("che_do_1_rut_thanh_khoan_bi_chan", bytes4(loi) == CustomRevert.WrappedError.selector);
        }
        HookHong(h).datCheDo(2);
        vm.expectRevert(Hooks.InvalidHookResponse.selector);
        this.goiDoi(k, true, -int256(E18));
        console.log("che_do_2_InvalidHookResponse", true);
        HookHong(h).datCheDo(0);
        _sua(k, TICK_DUOI, TICK_TREN, -int256(1000 * E18), bytes32(0));
        console.log("che_do_0_rut_duoc", true);
    }

    // 6b. hook thay đường cong: tỉ giá cố định 1 đổi 1 bằng BeforeSwapDelta
    function test_TiGiaCoDinh() public {
        (address h,) = _trienKhai(_ma(type(HookTiGiaCoDinh).creationCode), Hooks.BEFORE_SWAP_FLAG | Hooks.BEFORE_SWAP_RETURNS_DELTA_FLAG);
        vm.label(h, "HookTiGiaCoDinh");
        PoolKey memory k = PoolKey(cA, cB, 0, 60, IHooks(h));
        pm.initialize(k, Q96); // pool không có vị thế nào
        tA.approve(h, type(uint256).max);
        tB.approve(h, type(uint256).max);
        HookTiGiaCoDinh(h).nap(cA, 1000 * E18);
        HookTiGiaCoDinh(h).nap(cB, 1000 * E18);
        console.log("TI_GIA_CO_DINH");
        console.log("pool_liquidity", uint256(pm.getLiquidity(k.toId())));
        (int128 d0, int128 d1) = _doi(k, true, -int256(10 * E18));
        console.log(string.concat("vao_co_dinh_10_A: ", vm.toString(int256(d0)), " ", vm.toString(int256(d1))));
        (d0, d1) = _doi(k, false, int256(3 * E18)); // muốn nhận đúng 3 A, trả bằng B
        console.log(string.concat("ra_co_dinh_3_A: ", vm.toString(int256(d0)), " ", vm.toString(int256(d1))));
        (uint160 s, int24 tick,,) = pm.getSlot0(k.toId());
        console.log("gia_pool_khong_doi", s == Q96 && tick == 0);
        console.log("kho_A_cua_hook", pm.balanceOf(h, uint256(uint160(address(tA)))));
        console.log("kho_B_cua_hook", pm.balanceOf(h, uint256(uint160(address(tB)))));
        // lệnh vượt quá kho của hook: burn thiếu số dư, giao dịch bị hủy với lỗi bọc
        vm.expectRevert();
        this.goiDoi(k, true, -int256(5000 * E18));
        console.log("lenh_vuot_kho_bi_tu_choi", true);
    }

    // 6c. hook thu phí khi rút thanh khoản, bằng delta trả về ở afterRemoveLiquidity
    function test_PhiRut() public {
        (address h,) = _trienKhai(
            _ma(type(HookPhiRut).creationCode), Hooks.AFTER_REMOVE_LIQUIDITY_FLAG | Hooks.AFTER_REMOVE_LIQUIDITY_RETURNS_DELTA_FLAG
        );
        PoolKey memory k = _taoPool(3000, h);
        console.log("PHI_RUT");
        _doi(k, true, -int256(10 * E18));
        (int128 d0, int128 d1) = _sua(k, TICK_DUOI, TICK_TREN, 0, bytes32(0)); // chỉ thu phí
        console.log(string.concat("thu_phi: ", vm.toString(int256(d0)), " ", vm.toString(int256(d1))));
        console.log("hook_giu_A_sau_thu_phi", tA.balanceOf(h));
        (d0, d1) = _sua(k, TICK_DUOI, TICK_TREN, -int256(1000 * E18), bytes32(0));
        console.log(string.concat("rut_het: ", vm.toString(int256(d0)), " ", vm.toString(int256(d1))));
        console.log("hook_giu_A", tA.balanceOf(h));
        console.log("hook_giu_B", tB.balanceOf(h));
    }

    // 7. chi phí của hook: mỗi phép đo một phép thử
    function test_GasKhongHook() public {
        PoolKey memory k = _taoPool(3000, address(0));
        uint256 g = gasleft();
        _doi(k, true, -int256(10 * E18));
        g -= gasleft();
        console.log("GAS_KHONG_HOOK");
        console.log("gas_khong_hook", g);
    }

    function test_GasPhiTheoCo() public {
        (address h,) = _trienKhai(_ma(type(HookPhiTheoCo).creationCode), Hooks.AFTER_INITIALIZE_FLAG | Hooks.BEFORE_SWAP_FLAG);
        PoolKey memory k = _taoPool(PHI_DONG, h);
        uint256 g = gasleft();
        _doi(k, true, -int256(10 * E18));
        g -= gasleft();
        console.log("GAS_PHI_THEO_CO");
        console.log("gas_phi_theo_co", g);
    }

    function test_GasHoaHong() public {
        (address h,) = _trienKhai(_ma(type(HookHoaHong).creationCode), Hooks.AFTER_SWAP_FLAG | Hooks.AFTER_SWAP_RETURNS_DELTA_FLAG);
        PoolKey memory k = _taoPool(3000, h);
        uint256 g = gasleft();
        _doi(k, true, -int256(10 * E18));
        g -= gasleft();
        console.log("GAS_HOA_HONG");
        console.log("gas_hoa_hong", g);
    }

    // Dùng cho vết lời gọi của mục "Thực hành: lần theo".
    function test_LanTheo() public {
        (address h,) = _trienKhai(_ma(type(HookHoaHong).creationCode), Hooks.AFTER_SWAP_FLAG | Hooks.AFTER_SWAP_RETURNS_DELTA_FLAG);
        vm.label(h, "HookHoaHong");
        PoolKey memory k = _taoPool(3000, h);
        _doi(k, true, -int256(10 * E18));
    }
}
