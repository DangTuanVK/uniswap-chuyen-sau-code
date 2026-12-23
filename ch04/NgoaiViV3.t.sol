// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
pragma abicoder v2;

import {console2 as console} from "forge-std/console2.sol";
import {IUniswapV3Pool} from "v3-core/interfaces/IUniswapV3Pool.sol";
import {ISwapRouter} from "v3-periphery/interfaces/ISwapRouter.sol";
import {DungV3} from "../thuvien/v3/DungV3.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

interface IQuoterV3 {
    function quoteExactInputSingle(address tokenIn, address tokenOut, uint24 fee, uint256 amountIn, uint160 sqrtPriceLimitX96) external returns (uint256);
    function quoteExactOutputSingle(address tokenIn, address tokenOut, uint24 fee, uint256 amountOut, uint160 sqrtPriceLimitX96) external returns (uint256);
    function quoteExactInput(bytes memory path, uint256 amountIn) external returns (uint256);
}

interface ITickLens {
    struct PopulatedTick {
        int24 tick;
        int128 liquidityNet;
        uint128 liquidityGross;
    }

    function getPopulatedTicksInWord(address pool, int16 tickBitmapIndex) external view returns (PopulatedTick[] memory);
}

interface IPathTest {
    function hasMultiplePools(bytes memory path) external pure returns (bool);
    function decodeFirstPool(bytes memory path) external pure returns (address tokenA, address tokenB, uint24 fee);
    function skipToken(bytes memory path) external pure returns (bytes memory);
}

interface ILiquidityAmountsTest {
    function getAmountsForLiquidity(uint160 sqrtRatioX96, uint160 sqrtRatioAX96, uint160 sqrtRatioBX96, uint128 liquidity)
        external
        pure
        returns (uint256 amount0, uint256 amount1);
    function getLiquidityForAmounts(uint160 sqrtRatioX96, uint160 sqrtRatioAX96, uint160 sqrtRatioBX96, uint256 amount0, uint256 amount1)
        external
        pure
        returns (uint128 liquidity);
}

interface ITickMathV3 {
    function getSqrtRatioAtTick(int24 tick) external pure returns (uint160);
}

interface IRouterDayDu is ISwapRouter {
    function multicall(bytes[] calldata data) external payable returns (bytes[] memory results);
    function sweepToken(address token, uint256 amountMinimum, address recipient) external payable;
    function sweepTokenWithFee(address token, uint256 amountMinimum, address recipient, uint256 feeBips, address feeRecipient) external payable;
}

// Mục 4.3.7: phần còn lại của bộ định tuyến v3. Quoter, thư viện Path, multicall và các hàm thanh toán của router,
// TickLens và LiquidityAmounts, trên pool ba vị thế của chương.
// Chạy từ thư mục code: forge test --match-path 'ch04/NgoaiViV3.t.sol' -vv
contract NgoaiViV3Test is DungV3 {
    uint256 constant E18 = 1e18;
    uint24 constant PHI = 3000;
    TokenThu t0;
    TokenThu t1;
    IUniswapV3Pool pool;
    IRouterDayDu router;
    IQuoterV3 quoter;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xCA401);
    address dave = address(0xDA7E);
    address erin = address(0xE414);

    function setUp() public {
        _dungV3();
        (t0, t1, pool) = _taoPoolV3(PHI, 2 * Q96);
        router = IRouterDayDu(deployCode("SwapRouter.sol:SwapRouter", abi.encode(address(nhaMayV3), wethV3)));
        quoter = IQuoterV3(deployCode("Quoter.sol:Quoter", abi.encode(address(nhaMayV3), wethV3)));
        _napV3(pool, alice, 0, 27720, uint128(2000 * E18));
        _napV3(pool, bob, 13800, 13920, uint128(10000 * E18));
        _napV3(pool, carol, 13200, 13800, uint128(3000 * E18));
        t0.duc(dave, 1000 * E18);
        vm.prank(dave);
        t0.approve(address(router), type(uint256).max);
    }

    // Quoter: gọi swap thật của pool rồi hủy trong lời gọi ngược; kết quả nằm trong dữ liệu lỗi
    function test_BaoGia() public {
        uint256 g0 = gasleft();
        uint256 ra = quoter.quoteExactInputSingle(address(t0), address(t1), PHI, 100 * E18, 0);
        uint256 gas = g0 - gasleft();
        (uint160 s,,,,,,) = pool.slot0();
        console.log("BAO_GIA");
        console.log("bao_gia_100_A_ra_B", ra);
        console.log("gas_cua_loi_goi_bao_gia", gas);
        console.log("gia_pool_khong_doi", s == 2 * Q96);
        console.log("bao_gia_de_nhan_50_B_can_A", quoter.quoteExactOutputSingle(address(t0), address(t1), PHI, 50 * E18, 0));
        bytes memory duong = abi.encodePacked(address(t0), PHI, address(t1));
        console.log("do_dai_duong_di_mot_pool", duong.length);
        console.log("bao_gia_theo_duong_di", quoter.quoteExactInput(duong, 100 * E18));
        // lệnh thật cho cùng lượng
        vm.prank(dave);
        uint256 that = router.exactInputSingle(ISwapRouter.ExactInputSingleParams(address(t0), address(t1), PHI, dave, block.timestamp, 100 * E18, 0, 0));
        console.log("lenh_that_ra_B", that);
        assertEq(ra, that);
    }

    // Thư viện Path: đường đi là dãy byte ghép sát, 20 byte token + 3 byte phí cho mỗi chặng
    function test_DuongDi() public {
        IPathTest pt = IPathTest(deployCode("PathTest.sol:PathTest"));
        address c = address(0xC0FFEE);
        bytes memory d = abi.encodePacked(address(t0), PHI, address(t1), uint24(500), c);
        console.log("DUONG_DI");
        console.log("do_dai_hai_pool", d.length);
        console.log("con_nhieu_pool", pt.hasMultiplePools(d));
        (address a, address b, uint24 f) = pt.decodeFirstPool(d);
        console.log("pool_dau_dung_token", a == address(t0) && b == address(t1));
        console.log("pool_dau_phi", f);
        bytes memory d2 = pt.skipToken(d);
        console.log("sau_skipToken_do_dai", d2.length);
        console.log("sau_skipToken_con_nhieu_pool", pt.hasMultiplePools(d2));
        (a, b, f) = pt.decodeFirstPool(d2);
        console.log("pool_ke_phi", f);
        assertEq(a, address(t1));
        assertEq(b, c);
    }

    // multicall: đổi về router rồi chia token ra, 25 phần vạn cho Erin, trong một giao dịch
    function test_GopLoiGoi() public {
        bytes[] memory goi = new bytes[](2);
        goi[0] = abi.encodeWithSelector(
            ISwapRouter.exactInputSingle.selector,
            ISwapRouter.ExactInputSingleParams(address(t0), address(t1), PHI, address(0), block.timestamp, 100 * E18, 0, 0)
        );
        goi[1] = abi.encodeWithSelector(IRouterDayDu.sweepTokenWithFee.selector, address(t1), 385 * E18, dave, uint256(25), erin);
        vm.prank(dave);
        bytes[] memory kq = router.multicall(goi);
        console.log("GOP_LOI_GOI");
        console.log("ket_qua_loi_goi_dau", abi.decode(kq[0], (uint256)));
        console.log("erin_nhan_B", t1.balanceOf(erin));
        console.log("dave_nhan_B", t1.balanceOf(dave));
        console.log("router_con_B", t1.balanceOf(address(router)));
        console.log("dave_tra_A", 1000 * E18 - t0.balanceOf(dave));
        assertEq(t1.balanceOf(erin) + t1.balanceOf(dave), abi.decode(kq[0], (uint256)));
    }

    // TickLens: mọi tick đã khởi tạo trong một từ của bitmap, bằng một lời gọi chỉ đọc
    function test_TickLens() public {
        ITickLens lens = ITickLens(deployCode("TickLens.sol:TickLens"));
        console.log("TICK_LENS");
        for (int16 w = 0; w <= 1; w++) {
            ITickLens.PopulatedTick[] memory ds = lens.getPopulatedTicksInWord(address(pool), w);
            console.log("tu", uint256(int256(w)), "so_tick", ds.length);
            for (uint256 i = 0; i < ds.length; i++) {
                console.log(
                    string.concat(
                        "  tick ", vm.toString(ds[i].tick), " liquidityNet ", vm.toString(int256(ds[i].liquidityNet) / 1e18),
                        " liquidityGross ", vm.toString(uint256(ds[i].liquidityGross) / E18)
                    )
                );
            }
        }
    }

    // LiquidityAmounts: từ thanh khoản ra hai lượng token và ngược lại, tại giá hiện tại
    function test_LuongVaThanhKhoan() public {
        ILiquidityAmountsTest la = ILiquidityAmountsTest(deployCode("LiquidityAmountsTest.sol:LiquidityAmountsTest"));
        ITickMathV3 tm = ITickMathV3(deployCode("TickMathTest.sol:TickMathTest"));
        uint160 sa = tm.getSqrtRatioAtTick(13800);
        uint160 sb = tm.getSqrtRatioAtTick(13920);
        (uint256 a0, uint256 a1) = la.getAmountsForLiquidity(2 * Q96, sa, sb, uint128(10000 * E18));
        console.log("LUONG_VA_THANH_KHOAN");
        console.log("vi_the_bob_token0", a0);
        console.log("vi_the_bob_token1", a1);
        console.log("thanh_khoan_tu_hai_luong", la.getLiquidityForAmounts(2 * Q96, sa, sb, a0, a1));
        console.log("thanh_khoan_khi_thua_token1", la.getLiquidityForAmounts(2 * Q96, sa, sb, a0, 2 * a1));
    }
}
