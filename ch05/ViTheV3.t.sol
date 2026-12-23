// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
pragma abicoder v2;

import {console2 as console} from "forge-std/console2.sol";
import {IUniswapV3Pool} from "v3-core/interfaces/IUniswapV3Pool.sol";
import {DungV3} from "../thuvien/v3/DungV3.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

// Phần của NonfungiblePositionManager mà ví dụ dùng. Giao diện gốc kéo theo thư viện OpenZeppelin
// viết cho Solidity 0.7, không biên dịch được cùng tệp thử 0.8.
interface IQuanLyViThe {
    struct MintParams {
        address token0;
        address token1;
        uint24 fee;
        int24 tickLower;
        int24 tickUpper;
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        address recipient;
        uint256 deadline;
    }

    struct DecreaseLiquidityParams {
        uint256 tokenId;
        uint128 liquidity;
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 deadline;
    }

    struct CollectParams {
        uint256 tokenId;
        address recipient;
        uint128 amount0Max;
        uint128 amount1Max;
    }

    function mint(MintParams calldata p) external payable returns (uint256 tokenId, uint128 liquidity, uint256 amount0, uint256 amount1);
    function decreaseLiquidity(DecreaseLiquidityParams calldata p) external payable returns (uint256 amount0, uint256 amount1);
    function collect(CollectParams calldata p) external payable returns (uint256 amount0, uint256 amount1);
    function burn(uint256 tokenId) external payable;
    function ownerOf(uint256 tokenId) external view returns (address);
    function balanceOf(address owner) external view returns (uint256);
    function positions(uint256 tokenId)
        external
        view
        returns (
            uint96 nonce,
            address operator,
            address token0,
            address token1,
            uint24 fee,
            int24 tickLower,
            int24 tickUpper,
            uint128 liquidity,
            uint256 feeGrowthInside0LastX128,
            uint256 feeGrowthInside1LastX128,
            uint128 tokensOwed0,
            uint128 tokensOwed1
        );
}

// Ví dụ của chương 5: pool của chương 4 (phí 0,3%, ba vị thế), xét từ phía người cung cấp thanh khoản.
// Chạy: forge test --match-path 'ch05/ViTheV3.t.sol' -vv
contract ViTheV3Test is DungV3 {
    uint256 constant E18 = 1e18;
    uint24 constant PHI = 3000;
    uint256 constant T0 = 1_700_000_000; // thời điểm khởi tạo pool
    uint160 constant MIN_SQRT = 4295128739;
    uint160 constant MAX_SQRT = 1461446703485210103287273052203988822378723970342;
    TokenThu t0;
    TokenThu t1;
    IUniswapV3Pool pool;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xCA401);
    address erin = address(0xE414);
    address frank = address(0xF4A4C);
    bool khongTra; // dùng cho test_Flash

    function setUp() public {
        vm.warp(T0);
        _dungV3();
        (t0, t1, pool) = _taoPoolV3(PHI, 2 * Q96); // giá 4 token B cho 1 token A
        _napV3(pool, alice, 0, 27720, uint128(2000 * E18));
        _napV3(pool, bob, 13800, 13920, uint128(10000 * E18));
        _napV3(pool, carol, 13200, 13800, uint128(3000 * E18));
        vm.label(address(pool), "PoolV3");
        vm.label(address(t0), "TokenA");
        vm.label(address(t1), "TokenB");
        vm.label(erin, "Erin");
    }

    // ----- công cụ chung -----

    // Đổi thẳng với pool. luong > 0: lượng vào cho trước. Hợp đồng thử trả token trong lời gọi ngược.
    function _doi(bool zeroForOne, int256 luong) internal returns (int256 a0, int256 a1) {
        (a0, a1) = pool.swap(address(this), zeroForOne, luong, zeroForOne ? MIN_SQRT + 1 : MAX_SQRT - 1, "");
    }

    function uniswapV3SwapCallback(int256 d0, int256 d1, bytes calldata) external {
        if (d0 > 0) t0.duc(msg.sender, uint256(d0));
        if (d1 > 0) t1.duc(msg.sender, uint256(d1));
    }

    function uniswapV3FlashCallback(uint256 phi0, uint256 phi1, bytes calldata data) external {
        (uint256 vay0, uint256 vay1) = abi.decode(data, (uint256, uint256));
        console.log("flash_callback_phi0", phi0);
        console.log("flash_callback_so_du_A_dang_giu", t0.balanceOf(address(this)));
        if (khongTra) return;
        if (vay0 > 0) t0.transfer(msg.sender, vay0);
        if (vay1 > 0) t1.transfer(msg.sender, vay1);
        if (phi0 > 0) t0.duc(msg.sender, phi0);
        if (phi1 > 0) t1.duc(msg.sender, phi1);
    }

    function _khoa(address chu, int24 duoi, int24 tren) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(chu, duoi, tren));
    }

    // Gọi burn với lượng 0 để pool tính phí của vị thế tới hiện tại, và in vị thế.
    function _capNhatVaIn(string memory ten, address chu, int24 duoi, int24 tren) internal {
        vm.prank(chu);
        pool.burn(duoi, tren, 0);
        _inViThe(ten, chu, duoi, tren);
    }

    function _inViThe(string memory ten, address chu, int24 duoi, int24 tren) internal view {
        (uint128 L, uint256 fi0, uint256 fi1, uint128 no0, uint128 no1) = pool.positions(_khoa(chu, duoi, tren));
        console.log(string.concat("vi_the ", ten, " L ", vm.toString(uint256(L))));
        console.log(string.concat("  ", ten, "_feeGrowthInside0Last ", vm.toString(fi0)));
        console.log(string.concat("  ", ten, "_feeGrowthInside1Last ", vm.toString(fi1)));
        console.log(string.concat("  ", ten, "_tokensOwed0 ", vm.toString(uint256(no0))));
        console.log(string.concat("  ", ten, "_tokensOwed1 ", vm.toString(uint256(no1))));
    }

    function _inTick(int24 tick) internal view {
        (uint128 gross, int128 net, uint256 fo0, uint256 fo1,,,, bool init) = pool.ticks(tick);
        console.log(string.concat("tick ", vm.toString(tick), " gross ", vm.toString(uint256(gross)), " net ", vm.toString(int256(net))));
        console.log(string.concat("  fo0_", vm.toString(tick), " ", vm.toString(fo0)));
        console.log(string.concat("  fo1_", vm.toString(tick), " ", vm.toString(fo1)));
        console.log(string.concat("  init_", vm.toString(tick), " ", init ? "1" : "0"));
    }

    function _inChung(string memory nhan) internal view {
        (uint160 s, int24 tick,,,,,) = pool.slot0();
        console.log(string.concat(nhan, "_sqrtPriceX96 ", vm.toString(uint256(s))));
        console.log(string.concat(nhan, "_tick ", vm.toString(tick)));
        console.log(string.concat(nhan, "_liquidity ", vm.toString(uint256(pool.liquidity()))));
        console.log(string.concat(nhan, "_fg0 ", vm.toString(pool.feeGrowthGlobal0X128())));
        console.log(string.concat(nhan, "_fg1 ", vm.toString(pool.feeGrowthGlobal1X128())));
    }

    function _inBaViThe() internal {
        _capNhatVaIn("alice", alice, 0, 27720);
        _capNhatVaIn("bob", bob, 13800, 13920);
        _capNhatVaIn("carol", carol, 13200, 13800);
    }

    // ----- 1. phí của từng vị thế sau lệnh đổi 100 A của chương 4 -----
    function test_PhiSauMotLenh() public {
        (int256 a0, int256 a1) = _doi(true, int256(100 * E18));
        console.log("PHI_SAU_MOT_LENH");
        console.log("amount0", vm.toString(a0));
        console.log("amount1", vm.toString(a1));
        _inChung("sau1");
        _inTick(13200);
        _inTick(13800);
        _inTick(13920);
        _inBaViThe();
    }

    // ----- 2. đổi ngược 400 B: giá quay lên, phí bằng token B -----
    function test_HaiLenh() public {
        _doi(true, int256(100 * E18));
        (int256 a0, int256 a1) = _doi(false, int256(400 * E18));
        console.log("HAI_LENH");
        console.log("amount0", vm.toString(a0));
        console.log("amount1", vm.toString(a1));
        _inChung("sau2");
        _inTick(13200);
        _inTick(13800);
        _inBaViThe();
        // Alice thu phí: token rời pool ở bước này
        uint256 truoc0 = t0.balanceOf(address(pool));
        vm.prank(alice);
        (uint128 thu0, uint128 thu1) = pool.collect(alice, 0, 27720, type(uint128).max, type(uint128).max);
        console.log("alice_thu0", uint256(thu0));
        console.log("alice_thu1", uint256(thu1));
        console.log("pool_giam_A", truoc0 - t0.balanceOf(address(pool)));
        _inViThe("alice_sau_thu", alice, 0, 27720);
    }

    // ----- 3. vị thế mở sau: giá trị "phí bên trong" tràn số có chủ ý -----
    function test_ViTheMoSau() public {
        _doi(true, int256(100 * E18));
        _doi(false, int256(400 * E18));
        _napV3(pool, erin, 13500, 13800, uint128(1000 * E18));
        console.log("VI_THE_MO_SAU");
        _inChung("truoc3");
        _inTick(13500);
        _inTick(13800);
        _inViThe("erin", erin, 13500, 13800);
        (int256 a0, int256 a1) = _doi(true, int256(50 * E18));
        console.log("amount0", vm.toString(a0));
        console.log("amount1", vm.toString(a1));
        _inChung("sau3");
        _inTick(13500);
        _inTick(13800);
        _capNhatVaIn("erin", erin, 13500, 13800);
        _inBaViThe();
    }

    // ----- 4. rút thanh khoản: burn ghi nợ, collect mới chuyển token; tick không còn ai dùng bị xóa -----
    function test_RutVaThu() public {
        _doi(true, int256(100 * E18));
        console.log("RUT_VA_THU");
        console.log("bitmap_tu_0_truoc", vm.toString(bytes32(pool.tickBitmap(0))));
        uint256 poolA = t0.balanceOf(address(pool));
        vm.prank(bob);
        (uint256 r0, uint256 r1) = pool.burn(13800, 13920, uint128(10000 * E18));
        console.log("burn_amount0", r0);
        console.log("burn_amount1", r1);
        console.log("pool_A_doi_sau_burn", poolA - t0.balanceOf(address(pool)));
        _inViThe("bob", bob, 13800, 13920);
        _inTick(13800);
        _inTick(13920);
        console.log("bitmap_tu_0_sau", vm.toString(bytes32(pool.tickBitmap(0))));
        vm.prank(bob);
        (uint128 thu0, uint128 thu1) = pool.collect(bob, 13800, 13920, type(uint128).max, type(uint128).max);
        console.log("bob_thu0", uint256(thu0));
        console.log("bob_thu1", uint256(thu1));
        console.log("bob_so_du_A", t0.balanceOf(bob));
        // vị thế đã rỗng: gọi burn(0) bị từ chối với mã NP
        vm.prank(bob);
        vm.expectRevert(bytes("NP"));
        pool.burn(13800, 13920, 0);
        // người khác không rút được vị thế của Alice: khóa vị thế chứa msg.sender
        vm.prank(bob);
        vm.expectRevert(bytes("LS"));
        pool.burn(0, 27720, uint128(1 * E18));
    }

    // ----- 5. phí giao thức: tham số là mẫu số -----
    function test_PhiGiaoThuc() public {
        pool.setFeeProtocol(6, 6); // hợp đồng thử là chủ nhà máy
        (,,,,, uint8 fp,) = pool.slot0();
        _doi(true, int256(100 * E18));
        (uint128 p0, uint128 p1) = pool.protocolFees();
        console.log("PHI_GIAO_THUC");
        console.log("slot0_feeProtocol", uint256(fp));
        console.log("protocolFees0", uint256(p0));
        console.log("protocolFees1", uint256(p1));
        _inChung("gt");
        _inBaViThe();
        (uint128 c0,) = pool.collectProtocol(address(0xFEE), type(uint128).max, type(uint128).max);
        (uint128 q0,) = pool.protocolFees();
        console.log("collectProtocol0", uint256(c0));
        console.log("protocolFees0_con_lai", uint256(q0));
        vm.expectRevert();
        pool.setFeeProtocol(3, 3);
        vm.prank(alice);
        vm.expectRevert();
        pool.setFeeProtocol(4, 4);
    }

    // ----- 6. oracle: mảng quan sát, nội suy, giá trung bình -----
    function _inQuanSat(uint256 n) internal view {
        for (uint256 i = 0; i < n; i++) {
            (uint32 ts, int56 tc, uint160 spl, bool init) = pool.observations(i);
            console.log(
                string.concat(
                    "quan_sat ", vm.toString(i), " t ", vm.toString(uint256(ts) == 1 ? 1 : (init ? uint256(ts) - T0 : uint256(ts))),
                    " tickCum ", vm.toString(int256(tc)), " spl ", vm.toString(uint256(spl)), init ? " init 1" : " init 0"
                )
            );
        }
    }

    function _inSlotOracle(string memory nhan) internal view {
        (,, uint16 idx, uint16 card, uint16 cardNext,,) = pool.slot0();
        console.log(string.concat(nhan, " index ", vm.toString(uint256(idx)), " cardinality ", vm.toString(uint256(card)), " next ", vm.toString(uint256(cardNext))));
    }

    function _quanSat(uint32 truoc) internal view returns (int56 tc, uint160 spl) {
        uint32[] memory ago = new uint32[](1);
        ago[0] = truoc;
        (int56[] memory a, uint160[] memory b) = pool.observe(ago);
        return (a[0], b[0]);
    }

    function test_Oracle() public {
        console.log("ORACLE");
        _inSlotOracle("ban_dau");
        pool.increaseObservationCardinalityNext(4);
        _inSlotOracle("sau_grow");
        vm.warp(T0 + 600);
        _doi(true, int256(100 * E18)); // tick 13863 -> 13118
        _inSlotOracle("sau_lenh_1");
        vm.warp(T0 + 1200);
        _doi(false, int256(400 * E18)); // tick quay lên
        _inSlotOracle("sau_lenh_2");
        vm.warp(T0 + 1800);
        (, int24 tick,,,,,) = pool.slot0();
        console.log("tick_hien_tai", vm.toString(tick));
        _inQuanSat(4);
        uint32[4] memory ds = [uint32(0), 300, 900, 1800];
        for (uint256 i = 0; i < 4; i++) {
            (int56 tc, uint160 spl) = _quanSat(ds[i]);
            console.log(string.concat("observe ", vm.toString(uint256(ds[i])), " tickCum ", vm.toString(int256(tc)), " spl ", vm.toString(uint256(spl))));
        }
        vm.expectRevert(bytes("OLD"));
        this.goiObserve(1801);
        // thêm ba lần ghi: mảng 4 phần tử quay vòng, quan sát cũ nhất bị ghi đè
        vm.warp(T0 + 2400);
        _doi(true, int256(10 * E18));
        vm.warp(T0 + 3000);
        _doi(false, int256(40 * E18));
        vm.warp(T0 + 3600);
        _doi(true, int256(10 * E18));
        _inSlotOracle("sau_5_lan_ghi");
        _inQuanSat(4);
        vm.expectRevert(bytes("OLD"));
        this.goiObserve(3000); // thời điểm T0 + 600 đã bị ghi đè
        (int56 tcx,) = _quanSat(2400); // T0 + 1200: quan sát cũ nhất còn lại
        console.log("observe_2400_tickCum", vm.toString(int256(tcx)));
        (tcx,) = _quanSat(2100); // T0 + 1500: nằm giữa hai quan sát, phải tìm nhị phân và nội suy
        console.log("observe_2100_tickCum", vm.toString(int256(tcx)));
        (tcx,) = _quanSat(0);
        console.log("observe_0_tickCum_cuoi", vm.toString(int256(tcx)));
        (, int24 tickCuoi,,,,,) = pool.slot0();
        console.log("tick_cuoi", vm.toString(tickCuoi));
    }

    function goiObserve(uint32 truoc) external view returns (int56 tc) {
        (tc,) = _quanSat(truoc);
    }

    // Mặc định pool chỉ giữ một quan sát: sau một lệnh đổi có đổi tick, không tính được trung bình nào dài hơn.
    function test_OracleMotPhanTu() public {
        console.log("ORACLE_MOT_PHAN_TU");
        vm.warp(T0 + 1800);
        (int56 tc,) = _quanSat(1800);
        (int56 tc0,) = _quanSat(0);
        console.log("truoc_lenh_doi_tick_tb_30_phut", vm.toString((int256(tc0) - int256(tc)) / 1800));
        _doi(true, int256(1 * E18));
        _inSlotOracle("sau_lenh");
        _inQuanSat(1);
        vm.expectRevert(bytes("OLD"));
        this.goiObserve(1800);
        vm.expectRevert(bytes("OLD"));
        this.goiObserve(1);
    }

    // ----- 7. thao túng giá và giá trung bình 30 phút -----
    function _tickTB(uint32 cuaSo) internal view returns (int256) {
        (int56 c1,) = _quanSat(0);
        (int56 c0,) = _quanSat(cuaSo);
        return (int256(c1) - int256(c0)) / int256(uint256(cuaSo)); // làm tròn về 0 (tick dương trong ví dụ)
    }

    function test_ThaoTungGia() public {
        console.log("THAO_TUNG_GIA");
        pool.increaseObservationCardinalityNext(10);
        // (a) đẩy giá và kéo lại trong cùng một khối, tại T0 + 1800
        vm.warp(T0 + 1800);
        (int256 x0, int256 x1) = _doi(true, int256(300 * E18));
        (, int24 tickDay,,,,,) = pool.slot0();
        console.log("a_tick_sau_khi_day", vm.toString(tickDay));
        console.log("a_tick_tb_30_phut_khi_gia_dang_bi_day", vm.toString(_tickTB(1800)));
        (int256 y0, int256 y1) = _doi(false, -x1); // trả lại đúng số B đã nhận
        (, int24 tickVe,,,,,) = pool.slot0();
        console.log("a_tick_sau_khi_keo_lai", vm.toString(tickVe));
        console.log("a_tick_tb_30_phut", vm.toString(_tickTB(1800)));
        console.log("a_A_bo_ra", vm.toString(x0));
        console.log("a_A_thu_ve", vm.toString(-y0));
        console.log("a_B_nhan_va_tra", vm.toString(y1));
        // (b) giữ giá lệch qua một khối 12 giây
        vm.warp(T0 + 3588);
        (x0, x1) = _doi(true, int256(300 * E18));
        (, tickDay,,,,,) = pool.slot0();
        console.log("b_tick_sau_khi_day", vm.toString(tickDay));
        vm.warp(T0 + 3600);
        console.log("b_tick_tb_30_phut_dau_khoi_sau", vm.toString(_tickTB(1800)));
        (y0, y1) = _doi(false, -x1);
        (, tickVe,,,,,) = pool.slot0();
        console.log("b_tick_sau_khi_keo_lai", vm.toString(tickVe));
        console.log("b_tick_tb_30_phut_sau_khi_keo_lai", vm.toString(_tickTB(1800)));
        console.log("b_tick_tb_5_phut", vm.toString(_tickTB(300)));
        console.log("b_A_bo_ra", vm.toString(x0));
        console.log("b_A_thu_ve", vm.toString(-y0));
        _inSlotOracle("cuoi");
    }

    // ----- 8. flash -----
    function test_Flash() public {
        console.log("FLASH");
        _inChung("truoc");
        uint256 poolA = t0.balanceOf(address(pool));
        pool.flash(address(this), 100 * E18, 0, abi.encode(100 * E18, 0));
        _inChung("sau");
        console.log("pool_A_tang", t0.balanceOf(address(pool)) - poolA);
        _inBaViThe();
        khongTra = true;
        vm.expectRevert(bytes("F0"));
        pool.flash(address(this), 100 * E18, 0, abi.encode(100 * E18, 0));
    }

    // ----- 9. nhà máy và mức phí -----
    function test_NhaMay() public {
        console.log("NHA_MAY");
        console.log("spacing_500", vm.toString(nhaMayV3.feeAmountTickSpacing(500)));
        console.log("spacing_3000", vm.toString(nhaMayV3.feeAmountTickSpacing(3000)));
        console.log("spacing_10000", vm.toString(nhaMayV3.feeAmountTickSpacing(10000)));
        console.log("spacing_100", vm.toString(nhaMayV3.feeAmountTickSpacing(100)));
        address p500 = nhaMayV3.createPool(address(t1), address(t0), 500); // thứ tự token đảo: nhà máy tự sắp
        bytes32 maBam = 0xe34f199b19b2b4f47f68442619d555527d244f78a3297ea89325f843f87b8b54;
        address tinh = address(
            uint160(uint256(keccak256(abi.encodePacked(hex"ff", address(nhaMayV3), keccak256(abi.encode(address(t0), address(t1), uint24(500))), maBam))))
        );
        console.log("pool_500_khop_dia_chi_tinh_truoc", p500 == tinh);
        console.log("pool_500_khac_pool_3000", p500 != address(pool));
        console.log("getPool_hai_chieu", nhaMayV3.getPool(address(t0), address(t1), 500) == nhaMayV3.getPool(address(t1), address(t0), 500));
        console.log("maxLiquidityPerTick_60", uint256(pool.maxLiquidityPerTick()));
        console.log("maxLiquidityPerTick_10", uint256(IUniswapV3Pool(p500).maxLiquidityPerTick()));
        vm.expectRevert();
        nhaMayV3.createPool(address(t0), address(t1), 500); // đã có
        vm.expectRevert();
        nhaMayV3.createPool(address(t0), address(t1), 100); // mức phí chưa bật
        nhaMayV3.enableFeeAmount(100, 1);
        address p100 = nhaMayV3.createPool(address(t0), address(t1), 100);
        console.log("pool_100_tickSpacing", vm.toString(IUniswapV3Pool(p100).tickSpacing()));
        // pool chưa khởi tạo giá: mọi hàm có khóa đều từ chối
        vm.expectRevert(bytes("LOK"));
        IUniswapV3Pool(p100).mint(alice, 0, 60, 1, "");
        uint128 qua = pool.maxLiquidityPerTick() + 1;
        bytes memory dl = abi.encode(address(t0), address(t1));
        vm.expectRevert(bytes("LO"));
        pool.mint(erin, 60, 120, qua, dl);
    }

    // ----- 10. vị thế dạng NFT -----
    function _napNFT(IQuanLyViThe ql, address ai, uint256 muon0, uint256 muon1) internal returns (uint256 id, uint128 L, uint256 a0, uint256 a1) {
        t0.duc(ai, muon0);
        t1.duc(ai, muon1);
        vm.startPrank(ai);
        t0.approve(address(ql), type(uint256).max);
        t1.approve(address(ql), type(uint256).max);
        (id, L, a0, a1) = ql.mint(
            IQuanLyViThe.MintParams(address(t0), address(t1), PHI, 13800, 13920, muon0, muon1, 0, 0, ai, block.timestamp)
        );
        vm.stopPrank();
    }

    function _inNFT(IQuanLyViThe ql, uint256 id) internal view {
        (,,,,,,, uint128 L, uint256 fi0,, uint128 no0, uint128 no1) = ql.positions(id);
        console.log(string.concat("nft ", vm.toString(id), " L ", vm.toString(uint256(L)), " fi0 ", vm.toString(fi0)));
        console.log(string.concat("  nft", vm.toString(id), "_tokensOwed0 ", vm.toString(uint256(no0)), " tokensOwed1 ", vm.toString(uint256(no1))));
    }

    function test_NFT() public {
        IQuanLyViThe ql = IQuanLyViThe(
            deployCode("NonfungiblePositionManager.sol:NonfungiblePositionManager", abi.encode(address(nhaMayV3), wethV3, address(0)))
        );
        vm.label(address(ql), "NPM");
        console.log("NFT");
        console.log("kich_thuoc_ma_NPM", address(ql).code.length);
        (uint256 id1, uint128 L1, uint256 a0, uint256 a1) = _napNFT(ql, erin, 10 * E18, 100 * E18);
        console.log("erin_id", id1);
        console.log("erin_L", uint256(L1));
        console.log("erin_dung_A", a0);
        console.log("erin_dung_B", a1);
        (uint256 id2, uint128 L2, uint256 b0, uint256 b1) = _napNFT(ql, frank, 30 * E18, 100 * E18);
        console.log("frank_id", id2);
        console.log("frank_L", uint256(L2));
        console.log("frank_dung_A", b0);
        console.log("frank_dung_B", b1);
        _inViTheNPM(ql, "vi_the_cua_NPM_trong_pool");
        console.log("chu_nft_1_la_erin", ql.ownerOf(id1) == erin);
        _nftThuVaRut(ql, id1, L1, id2);
    }

    function _inViTheNPM(IQuanLyViThe ql, string memory nhan) internal view {
        (uint128 Lp, uint256 fiP,, uint128 noP0,) = pool.positions(_khoa(address(ql), 13800, 13920));
        console.log(string.concat(nhan, "_L ", vm.toString(uint256(Lp))));
        console.log(string.concat(nhan, "_fi0 ", vm.toString(fiP)));
        console.log(string.concat(nhan, "_tokensOwed0 ", vm.toString(uint256(noP0))));
    }

    function _nftThuVaRut(IQuanLyViThe ql, uint256 id1, uint128 L1, uint256 id2) internal {
        console.log("pool_liquidity", uint256(pool.liquidity()));
        // một lệnh đổi nhỏ nằm trọn trong khoảng [13800, 13920]
        (int256 s0,) = _doi(true, int256(10 * E18));
        console.log("doi_amount0", vm.toString(s0));
        _inChung("sau_doi");
        // Erin thu phí
        vm.prank(erin);
        (uint256 c0, uint256 c1) = ql.collect(IQuanLyViThe.CollectParams(id1, erin, type(uint128).max, type(uint128).max));
        console.log("erin_thu0", c0);
        console.log("erin_thu1", c1);
        _inNFT(ql, id1);
        _inNFT(ql, id2);
        _inViTheNPM(ql, "sau_khi_erin_thu");
        // Frank không thu được phần của Erin; Erin rút hết và hủy NFT
        vm.prank(frank);
        vm.expectRevert(bytes("Not approved"));
        ql.collect(IQuanLyViThe.CollectParams(id1, frank, type(uint128).max, type(uint128).max));
        vm.startPrank(erin);
        vm.expectRevert(bytes("Not cleared"));
        ql.burn(id1);
        uint256 truocA = t0.balanceOf(erin);
        (uint256 d0, uint256 d1) = ql.decreaseLiquidity(IQuanLyViThe.DecreaseLiquidityParams(id1, L1, 0, 0, block.timestamp));
        console.log("erin_rut0", d0);
        console.log("erin_rut1", d1);
        console.log("erin_A_nhan_ngay_sau_decrease", t0.balanceOf(erin) - truocA);
        (c0, c1) = ql.collect(IQuanLyViThe.CollectParams(id1, erin, type(uint128).max, type(uint128).max));
        console.log("erin_thu0_lan_2", c0);
        console.log("erin_thu1_lan_2", c1);
        ql.burn(id1);
        vm.stopPrank();
        console.log("erin_so_nft", ql.balanceOf(erin));
        _inViTheNPM(ql, "cuoi");
    }

    // Dùng cho vết lời gọi của mục "Thực hành: lần theo".
    function test_LanTheoMint() public {
        IQuanLyViThe ql = IQuanLyViThe(
            deployCode("NonfungiblePositionManager.sol:NonfungiblePositionManager", abi.encode(address(nhaMayV3), wethV3, address(0)))
        );
        vm.label(address(ql), "NPM");
        _napNFT(ql, erin, 10 * E18, 100 * E18);
    }
}
