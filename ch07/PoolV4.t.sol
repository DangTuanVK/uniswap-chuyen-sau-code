// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
pragma abicoder v2;

import {console2 as console} from "forge-std/console2.sol";
import {Test} from "forge-std/Test.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";
import {IProtocolFees} from "v4-core/interfaces/IProtocolFees.sol";
import {IUnlockCallback} from "v4-core/interfaces/callback/IUnlockCallback.sol";
import {IHooks} from "v4-core/interfaces/IHooks.sol";
import {PoolKey} from "v4-core/types/PoolKey.sol";
import {PoolId} from "v4-core/types/PoolId.sol";
import {Currency} from "v4-core/types/Currency.sol";
import {BalanceDelta} from "v4-core/types/BalanceDelta.sol";
import {TransientStateLibrary} from "v4-core/libraries/TransientStateLibrary.sol";
import {StateLibrary} from "v4-core/libraries/StateLibrary.sol";
import {TickMath} from "v4-core/libraries/TickMath.sol";
import {IUniswapV3Factory} from "v3-core/interfaces/IUniswapV3Factory.sol";
import {IUniswapV3Pool} from "v3-core/interfaces/IUniswapV3Pool.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

// Ví dụ của chương 7: pool ba vị thế của chương 4 và 5, dựng lại trong PoolManager của v4 và, để so
// sánh, trong một pool v3. Hợp đồng thử là người gọi của v4; ba vị thế phân biệt bằng salt.
// Chạy: forge test --match-path 'ch07/PoolV4.t.sol' -vv
contract PoolV4Test is Test, IUnlockCallback {
    using TransientStateLibrary for IPoolManager;
    using StateLibrary for IPoolManager;

    uint256 constant E18 = 1e18;
    uint160 constant Q96 = 2 ** 96;
    uint160 constant MIN_SQRT = 4295128739;
    uint160 constant MAX_SQRT = 1461446703485210103287273052203988822378723970342;
    uint24 constant PHI_DONG = 0x800000;
    bytes32 constant ALICE = bytes32("alice");
    bytes32 constant BOB = bytes32("bob");
    bytes32 constant CAROL = bytes32("carol");
    bytes32 constant ERIN = bytes32("erin");

    uint8 constant L_SUA = 1; // modifyLiquidity
    uint8 constant L_DOI = 2; // swap
    uint8 constant L_TANG = 3; // donate

    IPoolManager pm;
    IUniswapV3Factory nhaMayV3;
    IUniswapV3Pool pool3;
    TokenThu tA;
    TokenThu tB;
    Currency cA;
    Currency cB;
    PoolKey key;
    PoolId id;
    address alice3 = address(0xA11CE);
    address bob3 = address(0xB0B);
    address carol3 = address(0xCA401);

    function setUp() public {
        pm = IPoolManager(deployCode("PoolManager.sol:PoolManager", abi.encode(address(this))));
        nhaMayV3 = IUniswapV3Factory(deployCode("UniswapV3Factory.sol:UniswapV3Factory"));
        TokenThu x = new TokenThu("x", "x");
        TokenThu y = new TokenThu("y", "y");
        (tA, tB) = address(x) < address(y) ? (x, y) : (y, x);
        (cA, cB) = (Currency.wrap(address(tA)), Currency.wrap(address(tB)));
        vm.label(address(tA), "TokenA");
        vm.label(address(tB), "TokenB");
        vm.label(address(pm), "PoolManager");
        tA.duc(address(this), 1_000_000 * E18);
        tB.duc(address(this), 1_000_000 * E18);

        // pool v4: phí 0,3%, khoảng cách tick 60, không hook, căn giá 2 (giá 4 B cho 1 A)
        key = PoolKey(cA, cB, 3000, 60, IHooks(address(0)));
        id = key.toId();
        pm.initialize(key, 2 * Q96);
        _sua(key, 0, 27720, int256(2000 * E18), ALICE);
        _sua(key, 13800, 13920, int256(10000 * E18), BOB);
        _sua(key, 13200, 13800, int256(3000 * E18), CAROL);

        // pool v3 cùng tham số
        pool3 = IUniswapV3Pool(nhaMayV3.createPool(address(tA), address(tB), 3000));
        pool3.initialize(2 * Q96);
        pool3.mint(alice3, 0, 27720, uint128(2000 * E18), "");
        pool3.mint(bob3, 13800, 13920, uint128(10000 * E18), "");
        pool3.mint(carol3, 13200, 13800, uint128(3000 * E18), "");
        vm.label(address(pool3), "PoolV3");
    }

    // ---------------------------------------------------------------- phía v3

    function uniswapV3MintCallback(uint256 no0, uint256 no1, bytes calldata) external {
        if (no0 > 0) tA.transfer(msg.sender, no0);
        if (no1 > 0) tB.transfer(msg.sender, no1);
    }

    function uniswapV3SwapCallback(int256 d0, int256 d1, bytes calldata) external {
        if (d0 > 0) tA.transfer(msg.sender, uint256(d0));
        if (d1 > 0) tB.transfer(msg.sender, uint256(d1));
    }

    // ---------------------------------------------------------------- phía v4: lời gọi ngược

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
            uint160 gioiHan;
            (k, zfo, luong, gioiHan) = abi.decode(ts, (PoolKey, bool, int256, uint160));
            BalanceDelta d = pm.swap(k, IPoolManager.SwapParams(zfo, luong, gioiHan), "");
            kq = abi.encode(d.amount0(), d.amount1());
        } else {
            uint256 a0;
            uint256 a1;
            (k, a0, a1) = abi.decode(ts, (PoolKey, uint256, uint256));
            BalanceDelta d = pm.donate(k, a0, a1, "");
            kq = abi.encode(d.amount0(), d.amount1());
        }
        _tatToan(k.currency0);
        _tatToan(k.currency1);
    }

    // Đưa số dư tạm của một loại tiền về 0: trả nếu âm, rút nếu dương.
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

    // ----- ba thao tác, gọi từ phép thử -----

    function _sua(PoolKey memory k, int24 duoi, int24 tren, int256 dL, bytes32 salt)
        internal
        returns (int128 d0, int128 d1, int128 phi0, int128 phi1)
    {
        bytes memory kq = pm.unlock(abi.encode(L_SUA, abi.encode(k, duoi, tren, dL, salt)));
        (d0, d1, phi0, phi1) = abi.decode(kq, (int128, int128, int128, int128));
    }

    function _doi(PoolKey memory k, bool zfo, int256 luong, uint160 gioiHan) internal returns (int128 d0, int128 d1) {
        if (gioiHan == 0) gioiHan = zfo ? MIN_SQRT + 1 : MAX_SQRT - 1;
        bytes memory kq = pm.unlock(abi.encode(L_DOI, abi.encode(k, zfo, luong, gioiHan)));
        (d0, d1) = abi.decode(kq, (int128, int128));
    }

    function _tang(PoolKey memory k, uint256 a0, uint256 a1) internal {
        pm.unlock(abi.encode(L_TANG, abi.encode(k, a0, a1)));
    }

    function _inPool(string memory nhan, PoolId i) internal view {
        (uint160 s, int24 tick, uint24 phiGT, uint24 phiLP) = pm.getSlot0(i);
        (uint256 fg0, uint256 fg1) = pm.getFeeGrowthGlobals(i);
        console.log(string.concat(nhan, "_sqrtPriceX96 ", vm.toString(uint256(s))));
        console.log(string.concat(nhan, "_tick ", vm.toString(tick)));
        console.log(string.concat(nhan, "_liquidity ", vm.toString(uint256(pm.getLiquidity(i)))));
        console.log(string.concat(nhan, "_fg0 ", vm.toString(fg0)));
        console.log(string.concat(nhan, "_fg1 ", vm.toString(fg1)));
        console.log(string.concat(nhan, "_protocolFee ", vm.toString(uint256(phiGT)), " lpFee ", vm.toString(uint256(phiLP))));
    }

    function _inV3(string memory nhan) internal view {
        (uint160 s, int24 tick,,,,,) = pool3.slot0();
        console.log(string.concat(nhan, "_sqrtPriceX96 ", vm.toString(uint256(s))));
        console.log(string.concat(nhan, "_tick ", vm.toString(tick)));
        console.log(string.concat(nhan, "_liquidity ", vm.toString(uint256(pool3.liquidity()))));
        console.log(string.concat(nhan, "_fg0 ", vm.toString(pool3.feeGrowthGlobal0X128())));
        console.log(string.concat(nhan, "_fg1 ", vm.toString(pool3.feeGrowthGlobal1X128())));
    }

    // Cập nhật phí của một vị thế v4 (thay đổi thanh khoản bằng 0) và in phí nhận được.
    function _thuPhi(string memory ten, int24 duoi, int24 tren, bytes32 salt) internal {
        (int128 d0, int128 d1, int128 p0, int128 p1) = _sua(key, duoi, tren, 0, salt);
        console.log(string.concat("v4_", ten, "_phi0 ", vm.toString(int256(p0)), " phi1 ", vm.toString(int256(p1))));
        require(d0 == p0 && d1 == p1, "delta khac phi");
    }

    function _thuBaViThe() internal {
        _thuPhi("alice", 0, 27720, ALICE);
        _thuPhi("bob", 13800, 13920, BOB);
        _thuPhi("carol", 13200, 13800, CAROL);
    }

    // ---------------------------------------------------------------- các phép thử

    // 1. trạng thái sau khi dựng
    function test_TrangThai() public view {
        console.log("TRANG_THAI");
        _inPool("v4", id);
        _inV3("v3");
        console.log("v4_PoolManager_giu_A", tA.balanceOf(address(pm)));
        console.log("v3_pool_giu_A", tA.balanceOf(address(pool3)));
        console.log("v4_PoolManager_giu_B", tB.balanceOf(address(pm)));
        console.log("v3_pool_giu_B", tB.balanceOf(address(pool3)));
        console.log("v4_bitmap_tu_0", vm.toString(bytes32(pm.getTickBitmap(id, 0))));
        console.log("v3_bitmap_tu_0", vm.toString(bytes32(pool3.tickBitmap(0))));
        (uint128 gross, int128 net) = pm.getTickLiquidity(id, 13800);
        console.log(string.concat("v4_tick_13800 gross ", vm.toString(uint256(gross)), " net ", vm.toString(int256(net))));
        // khóa vị thế: keccak256(abi.encodePacked(chủ, tick dưới, tick trên, salt))
        bytes32 khoa = keccak256(abi.encodePacked(address(this), int24(13800), int24(13920), BOB));
        (uint128 L,,) = pm.getPositionInfo(id, khoa);
        console.log("v4_vi_the_bob_L", uint256(L));
        (L,,) = pm.getPositionInfo(id, address(this), 13800, 13920, bytes32(0));
        console.log("v4_cung_khoang_salt_0_L", uint256(L));
    }

    // 2. cùng một lệnh đổi trên v3 và v4
    function test_Doi100() public {
        console.log("DOI_100");
        (int128 d0, int128 d1) = _doi(key, true, -int256(100 * E18), 0);
        console.log("v4_delta0", vm.toString(int256(d0)));
        console.log("v4_delta1", vm.toString(int256(d1)));
        _inPool("v4", id);
        (int256 a0, int256 a1) = pool3.swap(address(this), true, int256(100 * E18), MIN_SQRT + 1, "");
        console.log("v3_amount0", vm.toString(a0));
        console.log("v3_amount1", vm.toString(a1));
        _inV3("v3");
        _thuBaViThe();
    }

    // 3. lượng ra cho trước, giới hạn giá, vượt thanh khoản
    function test_BaKieuLenh() public {
        console.log("BA_KIEU_LENH");
        uint256 trang = vm.snapshotState();
        (int128 d0, int128 d1) = _doi(key, true, int256(50 * E18), 0); // muốn nhận đúng 50 B
        console.log("v4_ra_co_dinh_delta0", vm.toString(int256(d0)));
        console.log("v4_ra_co_dinh_delta1", vm.toString(int256(d1)));
        (int256 a0, int256 a1) = pool3.swap(address(this), true, -int256(50 * E18), MIN_SQRT + 1, "");
        console.log("v3_ra_co_dinh_amount0", vm.toString(a0));
        console.log("v3_ra_co_dinh_amount1", vm.toString(a1));
        vm.revertToState(trang);

        uint160 gia13800 = TickMath.getSqrtPriceAtTick(13800);
        console.log("sqrt_gia_tick_13800", uint256(gia13800));
        (, int24 tickTruoc,,) = pm.getSlot0(id);
        (d0, d1) = _doi(key, true, -int256(100 * E18), gia13800);
        (uint160 s, int24 tick,,) = pm.getSlot0(id);
        console.log("v4_gioi_han_delta0", vm.toString(int256(d0)));
        console.log("v4_gioi_han_delta1", vm.toString(int256(d1)));
        console.log(string.concat("v4_gioi_han_tick ", vm.toString(tickTruoc), " -> ", vm.toString(tick)));
        console.log("v4_gioi_han_sqrt_bang_gioi_han", s == gia13800);
        console.log("v4_gioi_han_liquidity", uint256(pm.getLiquidity(id)));
        vm.revertToState(trang);

        (d0, d1) = _doi(key, true, -int256(5000 * E18), 0);
        (s, tick,,) = pm.getSlot0(id);
        console.log("v4_vuot_delta0", vm.toString(int256(d0)));
        console.log("v4_vuot_delta1", vm.toString(int256(d1)));
        console.log("v4_vuot_tick", vm.toString(tick));
        console.log("v4_vuot_liquidity", uint256(pm.getLiquidity(id)));
    }

    // 4. gas của cùng lệnh đổi, mỗi phiên bản một phép thử
    function test_GasV4() public {
        uint256 g = gasleft();
        _doi(key, true, -int256(100 * E18), 0);
        g -= gasleft();
        console.log("GAS_V4");
        console.log("v4_gas_doi_100", g);
    }

    function test_GasV3() public {
        uint256 g = gasleft();
        pool3.swap(address(this), true, int256(100 * E18), MIN_SQRT + 1, "");
        g -= gasleft();
        console.log("GAS_V3");
        console.log("v3_gas_doi_100", g);
    }

    // 5. rút thanh khoản: gốc và phí về cùng một lúc, không có collect
    function test_Rut() public {
        _doi(key, true, -int256(100 * E18), 0);
        console.log("RUT");
        uint256 truoc = tA.balanceOf(address(this));
        (int128 d0, int128 d1, int128 p0, int128 p1) = _sua(key, 13800, 13920, -int256(10000 * E18), BOB);
        console.log("bob_delta0", vm.toString(int256(d0)));
        console.log("bob_delta1", vm.toString(int256(d1)));
        console.log("bob_phi0", vm.toString(int256(p0)));
        console.log("bob_phi1", vm.toString(int256(p1)));
        console.log("bob_A_nhan_ngay", tA.balanceOf(address(this)) - truoc);
        (uint128 gross, int128 net) = pm.getTickLiquidity(id, 13920);
        console.log(string.concat("tick_13920 gross ", vm.toString(uint256(gross)), " net ", vm.toString(int256(net))));
        console.log("bitmap_tu_0", vm.toString(bytes32(pm.getTickBitmap(id, 0))));
        // vị thế đã rỗng: cập nhật phí bị từ chối
        vm.expectRevert();
        this.goiSua(13800, 13920, 0, BOB);
        // rút từ một vị thế không có: salt khác là vị thế khác
        vm.expectRevert();
        this.goiSua(0, 27720, -int256(1 * E18), bytes32("khong co"));
    }

    function goiSua(int24 duoi, int24 tren, int256 dL, bytes32 salt) external {
        _sua(key, duoi, tren, dL, salt);
    }

    // 6. vị thế mở sau và giá trị phí trong khoảng âm (so với Mục 5.4.1)
    function test_ViTheMoSau() public {
        _doi(key, true, -int256(100 * E18), 0);
        _doi(key, false, -int256(400 * E18), 0);
        _sua(key, 13500, 13800, int256(1000 * E18), ERIN);
        console.log("VI_THE_MO_SAU");
        (, uint256 fi0,) = pm.getPositionInfo(id, address(this), 13500, 13800, ERIN);
        console.log("erin_feeGrowthInside0Last", fi0);
        (int128 d0, int128 d1) = _doi(key, true, -int256(50 * E18), 0);
        console.log("lenh_3_delta1", vm.toString(int256(d1)));
        d0;
        _thuPhi("erin", 13500, 13800, ERIN);
        _thuBaViThe();
    }

    // 7. phí giao thức: cộng thêm vào phí của pool, lấy từ lượng vào
    function test_PhiGiaoThuc() public {
        console.log("PHI_GIAO_THUC");
        IProtocolFees pf = IProtocolFees(address(pm));
        vm.expectRevert(IProtocolFees.InvalidCaller.selector);
        pf.setProtocolFee(key, 500);
        pf.setProtocolFeeController(address(this)); // hợp đồng thử là chủ của PoolManager
        vm.expectRevert();
        pf.setProtocolFee(key, 1001);
        pf.setProtocolFee(key, 500 | (uint24(500) << 12)); // 0,05% cho mỗi chiều
        _inPool("gt", id);
        (int128 d0, int128 d1) = _doi(key, true, -int256(100 * E18), 0);
        console.log("delta0", vm.toString(int256(d0)));
        console.log("delta1", vm.toString(int256(d1)));
        _inPool("sau", id);
        console.log("protocolFeesAccrued_A", pf.protocolFeesAccrued(cA));
        _thuBaViThe();
        uint256 thu = pf.collectProtocolFees(address(0xFEE), cA, 0);
        console.log("collectProtocolFees", thu);
        console.log("protocolFeesAccrued_A_sau", pf.protocolFeesAccrued(cA));
    }

    // 8. phí động: mức phí của pool do địa chỉ hook đặt lại
    function test_PhiDong() public {
        console.log("PHI_DONG");
        address hook = address(uint160(0xD00D) << 16); // 14 bit thấp bằng 0: không đăng ký hàm hook nào
        PoolKey memory kd = PoolKey(cA, cB, PHI_DONG, 60, IHooks(hook));
        PoolId idd = kd.toId();
        vm.expectRevert();
        pm.initialize(PoolKey(cA, cB, PHI_DONG, 60, IHooks(address(0))), 2 * Q96); // phí động cần địa chỉ hook
        pm.initialize(kd, 2 * Q96);
        _sua(kd, 0, 27720, int256(2000 * E18), ALICE);
        _inPool("dong_ban_dau", idd);
        uint256 trang = vm.snapshotState();
        (, int128 d1) = _doi(kd, true, -int256(100 * E18), 0);
        console.log("phi_0_delta1", vm.toString(int256(d1)));
        vm.revertToState(trang);
        vm.expectRevert(IPoolManager.UnauthorizedDynamicLPFeeUpdate.selector);
        pm.updateDynamicLPFee(kd, 3000);
        vm.prank(hook);
        pm.updateDynamicLPFee(kd, 3000);
        (, d1) = _doi(kd, true, -int256(100 * E18), 0);
        console.log("phi_3000_delta1", vm.toString(int256(d1)));
        vm.revertToState(trang);
        vm.prank(hook);
        pm.updateDynamicLPFee(kd, 10000);
        _inPool("dong_sau_cap_nhat", idd);
        (, d1) = _doi(kd, true, -int256(100 * E18), 0);
        console.log("phi_10000_delta1", vm.toString(int256(d1)));
        vm.prank(hook);
        vm.expectRevert();
        pm.updateDynamicLPFee(kd, 1000001);
        // pool phí cố định không đổi phí được
        vm.expectRevert(IPoolManager.UnauthorizedDynamicLPFeeUpdate.selector);
        pm.updateDynamicLPFee(key, 500);
    }

    // 9. quyên góp
    function test_Donate() public {
        console.log("DONATE");
        _tang(key, 1 * E18, 2 * E18);
        _inPool("sau_tang", id);
        _thuBaViThe();
        // đưa giá về đúng mép tick 13800 bằng giới hạn giá: tick là 13799
        _doi(key, true, -int256(100 * E18), TickMath.getSqrtPriceAtTick(13800));
        (, int24 tick,,) = pm.getSlot0(id);
        console.log("tick_sau_lenh_gioi_han", vm.toString(tick));
        console.log("liquidity_sau_lenh_gioi_han", uint256(pm.getLiquidity(id)));
        _thuBaViThe();
        _tang(key, 0, 5 * E18);
        console.log("sau_khi_tang_5_B_tai_mep");
        _thuBaViThe();
        // pool không có thanh khoản đang hoạt động: từ chối
        PoolKey memory k2 = PoolKey(cA, cB, 500, 10, IHooks(address(0)));
        pm.initialize(k2, 2 * Q96);
        vm.expectRevert();
        this.goiTang(k2);
    }

    function goiTang(PoolKey memory k) external {
        _tang(k, 1, 0);
    }

    // 10. các phép kiểm của pool
    function test_KiemTra() public {
        console.log("KIEM_TRA");
        vm.expectRevert();
        this.goiSua(13801, 13920, int256(E18), BOB); // tick không chia hết cho 60
        vm.expectRevert();
        this.goiSua(13920, 13800, int256(E18), BOB); // sai thứ tự
        PoolKey memory k2 = PoolKey(cA, cB, 500, 10, IHooks(address(0)));
        vm.expectRevert();
        this.goiDoi(k2, -int256(E18), 0); // pool chưa khởi tạo
        vm.expectRevert();
        this.goiDoi(key, 0, 0); // lượng bằng 0
        vm.expectRevert();
        this.goiDoi(key, -int256(E18), 3 * Q96); // giới hạn giá sai phía
        // giới hạn thanh khoản mỗi tick: v4 đếm 29576 tick dùng được với khoảng cách 60, v3 đếm 29575
        uint128 toiDa4 = type(uint128).max / 29576;
        uint128 toiDa3 = pool3.maxLiquidityPerTick();
        console.log("v4_toi_da_moi_tick", uint256(toiDa4));
        console.log("v3_toi_da_moi_tick", uint256(toiDa3));
        console.log("v3_bang_2_128_chia_29575", toiDa3 == type(uint128).max / 29575);
        tA.duc(address(this), 1e34);
        tB.duc(address(this), 1e34);
        uint256 trang = vm.snapshotState();
        _sua(key, 600, 660, int256(uint256(toiDa4)), ERIN);
        console.log("v4_nap_dung_toi_da", true);
        vm.revertToState(trang);
        vm.expectRevert();
        this.goiSua(600, 660, int256(uint256(toiDa4)) + 1, ERIN);
        console.log("v4_nap_toi_da_cong_1_bi_tu_choi", true);
    }

    function goiDoi(PoolKey memory k, int256 luong, uint160 gioiHan) external {
        _doi(k, true, luong, gioiHan);
    }

    // 11. lần theo: các ô lưu trữ mà một lệnh đổi đọc và ghi
    function test_LanTheoO() public {
        bytes32 o = keccak256(abi.encodePacked(PoolId.unwrap(id), uint256(6)));
        vm.record();
        _doi(key, true, -int256(100 * E18), 0);
        (bytes32[] memory doc, bytes32[] memory ghi) = vm.accesses(address(pm));
        console.log("LAN_THEO_O");
        console.log("so_lan_doc", doc.length);
        console.log("so_lan_ghi", ghi.length);
        for (uint256 i = 0; i < ghi.length; i++) {
            console.log(string.concat("ghi ", _tenO(o, ghi[i])));
        }
        uint256 khac;
        for (uint256 i = 0; i < doc.length; i++) {
            bool moi = true;
            for (uint256 j = 0; j < i; j++) {
                if (doc[j] == doc[i]) moi = false;
            }
            if (moi) {
                khac++;
                console.log(string.concat("doc ", _tenO(o, doc[i])));
            }
        }
        console.log("so_o_khac_nhau_da_doc", khac);
    }

    // Cùng lệnh đổi trên pool v3: đếm số ô khác nhau được ghi, để so với v4.
    function test_LanTheoOV3() public {
        vm.record();
        pool3.swap(address(this), true, int256(100 * E18), MIN_SQRT + 1, "");
        (, bytes32[] memory ghi) = vm.accesses(address(pool3));
        uint256 khac;
        for (uint256 i = 0; i < ghi.length; i++) {
            bool moi = true;
            for (uint256 j = 0; j < i; j++) {
                if (ghi[j] == ghi[i]) moi = false;
            }
            if (moi) khac++;
        }
        console.log("LAN_THEO_O_V3");
        console.log("v3_so_lan_ghi", ghi.length);
        console.log("v3_so_o_khac_nhau_da_ghi", khac);
    }

    function _oTick(bytes32 o, int24 tick) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(int256(tick), bytes32(uint256(o) + 4)));
    }

    function _tenO(bytes32 o, bytes32 x) internal pure returns (string memory) {
        if (x == o) return "slot0";
        if (x == bytes32(uint256(o) + 1)) return "feeGrowthGlobal0X128";
        if (x == bytes32(uint256(o) + 2)) return "feeGrowthGlobal1X128";
        if (x == bytes32(uint256(o) + 3)) return "liquidity";
        int24[5] memory ts = [int24(0), 13200, 13800, 13920, 27720];
        for (uint256 i = 0; i < 5; i++) {
            bytes32 t = _oTick(o, ts[i]);
            for (uint256 k = 0; k < 3; k++) {
                if (x == bytes32(uint256(t) + k)) {
                    return string.concat("ticks[", vm.toString(ts[i]), "] o ", vm.toString(k));
                }
            }
        }
        for (int16 w = -58; w <= 1; w++) {
            if (x == keccak256(abi.encodePacked(int256(w), bytes32(uint256(o) + 5)))) {
                return string.concat("tickBitmap[", vm.toString(int256(w)), "]");
            }
        }
        return "o khac";
    }
}
